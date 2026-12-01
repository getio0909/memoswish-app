import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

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

// 公开政策不共用带凭据的会话 API，不将上次成功值作为离线授权。
final publicPrivacyPolicyProvider = FutureProvider.autoDispose.family<PrivacyPolicy, String>((ref, url) async {
  final api = ref.read(apiFactoryProvider)(url);
  ref.onDispose(api.close);
  return api.privacyPolicy();
}, retry: (count, error) => null);

class PrivacyView {
  const PrivacyView(this.policy, this.records);
  final PrivacyPolicy policy;
  final PrivacyState records;
  PrivacyRecord? record(String kind) {
    final source = {'notice', 'terms', 'age'}.contains(kind) ? records.accountRecords : records.purposeRecords;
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
    final policy = await ref.watch(publicPrivacyPolicyProvider(session.baseUrl).future);
    final records = await _command(session, (api) => api.privacyState());
    return PrivacyView(policy, records);
  }

  Future<T> _command<T>(Session captured, Future<T> Function(MemoswishApi api) operation) {
    final sessions = ref.read(sessionProvider.notifier);
    return sessions.runAccountCommand(captured, () async {
      // 队列等待期间可能已 refresh、切服或注销，禁止复用捕获的旧凭据。
      if (!ref.mounted || !identical(captured, ref.read(sessionProvider))) throw StateError('Privacy session retired');
      // 沿用 API provider 的凭据截止、401 通知及资源退役控制。
      final api = ref.read(apiProvider)!;
      final result = await operation(api);
      if (!ref.mounted || !identical(captured, ref.read(sessionProvider))) {
        throw StateError('Privacy session retired');
      }
      return result;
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
        (api) => api.updatePrivacy(
          PrivacyUpdate(
            expectedRevision: current.records.revision,
            kind: kind,
            version: version,
            decision: decision,
            value: value,
          ),
        ),
      );
      if (ref.mounted && identical(session, _session)) {
        state = AsyncData(PrivacyView(current.policy, result));
        ref.invalidate(diagnosticControllerProvider);
      }
    } catch (error, stack) {
      if (ref.mounted && identical(session, _session)) state = AsyncError(error, stack);
    } finally {
      _saving = false;
    }
  }
}
