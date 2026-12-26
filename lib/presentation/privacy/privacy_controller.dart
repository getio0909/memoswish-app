import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/errors.dart';
import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../diagnostics/diagnostic_controller.dart';
import '../providers.dart';

// 政策浏览器不接收访问令牌；无效链接不能进入系统 URL handler。
final policyLauncherProvider = Provider<Future<bool> Function(Uri)>((ref) => launchUrl);
Uri? policyDestination(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      raw.contains('\\') ||
      raw.trim() != raw) {
    return null;
  }
  return uri;
}

bool supportsPrivacy(ServerInfo info) =>
    info.protocolMajor == 2 && (int.tryParse(info.protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 12;

enum StudyAccess { checking, offline, unavailable, decision, confirmed }

final cachedStudyDeniedProvider = Provider.autoDispose<bool>((ref) {
  final scope = ref.watch(accountScopeProvider);
  return scope != null && ref.watch(sessionStoreProvider).cachedStudyDenied(scope);
});

final studyAccessProvider = Provider<StudyAccess>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null || session.isAccountOnly || session.mode == ConnectionMode.demo) {
    return StudyAccess.confirmed;
  }
  if (!supportsPrivacy(session.serverInfo)) {
    return ref.watch(cachedStudyDeniedProvider) ? StudyAccess.unavailable : StudyAccess.confirmed;
  }
  final policy = ref.watch(publicPrivacyPolicyProvider(session.baseUrl));
  // 政策没读到时，换新成功说明服务器又通了，再读一次。
  ref.listen(sessionRenewalsProvider, (_, _) {
    if (policy.hasError && !policy.isLoading) ref.invalidate(publicPrivacyPolicyProvider(session.baseUrl));
  });
  if (policy.isLoading) return StudyAccess.checking;
  if (policy.hasError) {
    return policy.error is NetworkException ? StudyAccess.offline : StudyAccess.unavailable;
  }
  final current = policy.requireValue;
  if (!current.hosted) {
    return ref.watch(cachedStudyDeniedProvider) ? StudyAccess.unavailable : StudyAccess.confirmed;
  }
  if (current.noticeVersion.isEmpty || current.termsVersion.isEmpty || current.allowedRegions.isEmpty) {
    return StudyAccess.unavailable;
  }
  final records = ref.watch(privacyControllerProvider);
  if (records.isLoading) return StudyAccess.checking;
  if (records.hasError) {
    return records.error is NetworkException ? StudyAccess.offline : StudyAccess.unavailable;
  }
  if (!identical(records.requireValue.policy, current)) return StudyAccess.checking;
  return records.requireValue.eligible && !ref.watch(cachedStudyDeniedProvider)
      ? StudyAccess.confirmed
      : StudyAccess.decision;
});

void refreshStudyPolicy(WidgetRef ref, Session session) {
  if (session.mode == ConnectionMode.demo || !supportsPrivacy(session.serverInfo)) return;
  ref.invalidate(publicPrivacyPolicyProvider(session.baseUrl));
}

// 公开政策不共用带凭据的会话 API，不将上次成功值作为离线授权。
final publicPrivacyPolicyProvider = FutureProvider.autoDispose.family<PrivacyPolicy, String>((ref, url) async {
  final api = ref.read(apiFactoryProvider)(url);
  ref.onDispose(api.close);
  return api.privacyPolicy();
}, retry: (count, error) => null);

/// 登录期间服务器可能更新条款、可用地区或用途版本。内容没变时沿用手上那一份，页面不动。
Future<bool> publicPolicyChanged(Ref ref, String url, PrivacyPolicy known) async {
  final api = ref.read(apiFactoryProvider)(url);
  try {
    return jsonEncode((await api.privacyPolicy()).toJson()) != jsonEncode(known.toJson());
  } finally {
    api.close();
  }
}

const _eligibilityKinds = {'notice', 'terms', 'age'};

class PrivacyView {
  const PrivacyView(this.policy, this.records);
  final PrivacyPolicy policy;
  final PrivacyState records;
  PrivacyRecord? record(String kind) {
    final source = _eligibilityKinds.contains(kind) ? records.accountRecords : records.purposeRecords;
    return source.where((r) => r.kind == kind).firstOrNull;
  }

  bool granted(String kind, String version) {
    final r = record(kind);
    return version.isNotEmpty && r != null && r.version == version && r.decision;
  }

  bool get eligible =>
      granted('notice', policy.noticeVersion) &&
      granted('terms', policy.termsVersion) &&
      granted('age', policy.noticeVersion) &&
      policy.allowedRegions.contains(record('age')?.value);
}

final privacyControllerProvider = AsyncNotifierProvider.autoDispose<PrivacyController, PrivacyView>(
  PrivacyController.new,
  retry: (_, _) => null,
);

class PrivacyController extends AsyncNotifier<PrivacyView> {
  Session? _session;
  bool _saving = false;
  @override
  Future<PrivacyView> build() async {
    final session = ref.watch(sessionProvider);
    _session = session;
    if (session == null || session.isAccountOnly || session.mode == ConnectionMode.demo) {
      throw StateError('Workspace session required');
    }
    ref.listen(sessionRenewalsProvider, (_, _) => unawaited(_recheck()));
    final policy = await ref.watch(publicPrivacyPolicyProvider(session.baseUrl).future);
    return _command(session, policy, (api) => api.privacyState());
  }

  /// 凭据就地换新后重读服务器证据，别的设备上的撤回才能及时生效。读到之前沿用现有结论，页面不闪动。
  Future<void> _recheck() async {
    final current = state;
    final session = _session;
    final view = current.asData?.value;
    if (_saving || current.isLoading || session == null) return;
    // 上次没读到时没有结论可沿用，从头再读。
    if (view == null) return ref.invalidateSelf();
    AsyncValue<PrivacyView>? next;
    try {
      final changed = await publicPolicyChanged(ref, session.baseUrl, view.policy);
      if (!ref.mounted || !identical(session, _session) || !identical(state, current)) return;
      if (changed) return ref.invalidate(publicPrivacyPolicyProvider(session.baseUrl));
      next = AsyncData(await _command(session, view.policy, (api) => api.privacyState()));
    } on NetworkException {
      // 断网不改变结论，下次换新时再读。
    } catch (error, stack) {
      next = AsyncError(error, stack);
    }
    if (next != null && ref.mounted && !_saving && identical(session, _session) && identical(state, current)) {
      state = next;
    }
  }

  Future<PrivacyView> _command(
    Session captured,
    PrivacyPolicy policy,
    Future<PrivacyState> Function(MemoswishApi api) operation, {
    bool withdrawingEligibility = false,
  }) {
    final sessions = ref.read(sessionProvider.notifier);
    return sessions.runAccountCommand(captured, () async {
      // 队列等待期间可能已 refresh、切服或注销，禁止复用捕获的旧凭据。
      if (!ref.mounted || !identical(captured, ref.read(sessionProvider))) throw StateError('Privacy session retired');
      final store = ref.read(sessionStoreProvider);
      Future<void> saveDecision({required bool denied}) async {
        final scope = AccountScope.fromSession(captured);
        try {
          await store.saveCachedStudyDecision(scope, denied: denied);
        } finally {
          if (ref.mounted) ref.invalidate(cachedStudyDeniedProvider);
        }
      }

      // 撤回先落盘，再发送请求。响应丢失时保留禁读标记。
      if (withdrawingEligibility) await saveDecision(denied: true);
      if (!ref.mounted || !identical(captured, ref.read(sessionProvider))) throw StateError('Privacy session retired');
      // 沿用 API provider 的凭据截止、401 通知及资源退役控制。
      final view = PrivacyView(policy, await operation(ref.read(apiProvider)!));
      // 只有当前政策的接受证据才能解除禁读。
      final currentPolicy = ref.mounted ? ref.read(publicPrivacyPolicyProvider(captured.baseUrl)) : null;
      if (policy.hosted && !withdrawingEligibility) {
        if (!view.eligible) {
          await saveDecision(denied: true);
        } else if (currentPolicy?.isLoading == false && identical(policy, currentPolicy?.asData?.value)) {
          await saveDecision(denied: false);
        }
      }
      if (!ref.mounted || !identical(captured, ref.read(sessionProvider))) {
        throw StateError('Privacy session retired');
      }
      return view;
    });
  }

  Future<void> submit(String kind, String version, bool decision, {String value = ''}) async {
    final current = state.asData?.value;
    final session = _session;
    if (_saving || current == null || session == null) return;
    _saving = true;
    // 不乐观更新，不自动重试 CAS；失败后必须重新读取服务器证据。
    state = const AsyncLoading();
    try {
      if (ref.read(diagnosticControllerProvider.exists)) {
        await ref.read(diagnosticControllerProvider.notifier).privacyChanging(kind, decision);
      }
      final result = await _command(
        session,
        current.policy,
        (api) => api.updatePrivacy(
          PrivacyUpdate(
            expectedRevision: current.records.revision,
            kind: kind,
            version: version,
            decision: decision,
            value: value,
          ),
        ),
        withdrawingEligibility: current.policy.hosted && !decision && _eligibilityKinds.contains(kind),
      );
      if (ref.mounted &&
          identical(session, _session) &&
          identical(current.policy, ref.read(publicPrivacyPolicyProvider(session.baseUrl)).asData?.value)) {
        state = AsyncData(result);
        ref.invalidate(diagnosticControllerProvider);
      }
    } catch (error, stack) {
      if (ref.mounted && identical(session, _session)) state = AsyncError(error, stack);
    } finally {
      _saving = false;
    }
  }
}
