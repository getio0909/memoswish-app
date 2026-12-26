// 服务器证据是唯一授权来源，刷新会话也重新获取，旧 reporter 不迁移。
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors.dart';
import '../../data/api/memoswish_api.dart';
import '../../data/diagnostics/dio_diagnostic_transport.dart';
import '../../domain/domain.dart';
import '../../engine/diagnostics/diagnostic_reporter.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';

class DiagnosticStatus {
  const DiagnosticStatus({this.policy, this.authority, this.loading = false, this.failed = false});
  final PrivacyPolicy? policy;
  final PrivacyState? authority;
  final bool loading, failed;
  bool get allowed => policy != null && authority != null && diagnosticCollectionAllowed(policy!, authority!);
  bool get granted => policy != null && authority != null && diagnosticGranted(policy!, authority!);
}

final diagnosticControllerProvider = NotifierProvider<DiagnosticController, DiagnosticStatus>(DiagnosticController.new);

class DiagnosticController extends Notifier<DiagnosticStatus> {
  DiagnosticReporter? _reporter;
  MemoswishApi? _api;
  Object _epoch = Object();
  final Set<String> _pendingWithdrawals = {};
  @override
  DiagnosticStatus build() {
    final session = ref.watch(sessionProvider);
    final epoch = _epoch = Object();
    _api = null;
    _reporter = null;
    if (session == null ||
        session.isAccountOnly ||
        session.mode == ConnectionMode.demo ||
        session.serverInfo.protocolMajor != 2 ||
        (int.tryParse(session.serverInfo.protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? 0) < 16) {
      _reporter = null;
      return const DiagnosticStatus();
    }
    final api = ref.watch(apiProvider);
    _api = api;
    if (api == null) return const DiagnosticStatus();
    final policy = ref.watch(publicPrivacyPolicyProvider(api.baseUrl).future);
    final reporter = DiagnosticReporter(
      transport: DioDiagnosticTransport(api),
      clock: ref.read(clockProvider),
      newId: () => const Uuid().v4(),
      platform: defaultTargetPlatform.name.toLowerCase(),
    );
    _reporter = reporter;
    final resources = ref.read(sessionResourcesProvider);
    Future<void> retire() {
      if (identical(epoch, _epoch)) _epoch = Object();
      return reporter.retire();
    }

    resources.register(retire);
    ref.onDispose(() {
      resources.unregister(retire);
      unawaited(retire());
    });
    ref.listen(sessionRenewalsProvider, (_, _) => unawaited(_recheck(epoch, api)));
    Future<void>.microtask(() => _load(epoch, api, reporter, policy));
    return const DiagnosticStatus(loading: true);
  }

  bool _current(Object epoch) => ref.mounted && identical(epoch, _epoch);

  /// 凭据就地换新后核对政策和本人证据；有变化或读不到结论时从头授权，没有变化时采集照旧。
  Future<void> _recheck(Object epoch, MemoswishApi api) async {
    final before = state;
    if (!_current(epoch) || before.loading) return;
    try {
      final known = before.policy;
      if (!before.failed && known != null) {
        // 自建服务器不经过隐私控制器，用途版本的变化要在这里发现。
        if (await publicPolicyChanged(ref, api.baseUrl, known)) {
          if (_current(epoch)) ref.invalidate(publicPrivacyPolicyProvider(api.baseUrl));
          return;
        }
        if ((await api.privacyState()).revision == before.authority?.revision) return;
      }
    } on NetworkException {
      return;
    } catch (_) {}
    if (_current(epoch) && identical(state, before)) ref.invalidateSelf();
  }

  Future<void> _load(
    Object epoch,
    MemoswishApi api,
    DiagnosticReporter reporter,
    Future<PrivacyPolicy> currentPolicy,
  ) async {
    if (!_current(epoch)) return;
    try {
      final policy = await currentPolicy;
      if (!_current(epoch)) return;
      final authority = await api.privacyState();
      if (!_current(epoch)) return;
      if (_pendingWithdrawals.contains(ref.read(accountScopeProvider)?.encoding)) {
        final version = policy.purposeVersions['diagnostics'];
        if (version == null) {
          await reporter.retire();
          state = DiagnosticStatus(policy: policy, authority: authority, failed: true);
          return;
        }
        if (authority.purposeRecords.any((r) => r.kind == 'diagnostics' && r.decision)) {
          await api.updatePrivacy(
            PrivacyUpdate(expectedRevision: authority.revision, kind: 'diagnostics', version: version, decision: false),
          );
          if (!_current(epoch)) return;
          _pendingWithdrawals.remove(ref.read(accountScopeProvider)?.encoding);
          ref.invalidate(privacyControllerProvider);
          ref.invalidateSelf();
          return;
        }
        _pendingWithdrawals.remove(ref.read(accountScopeProvider)?.encoding);
      }
      reporter.authorize(policy, authority);
      state = DiagnosticStatus(policy: policy, authority: authority);
    } catch (_) {
      if (_current(epoch)) {
        await reporter.retire();
        state = const DiagnosticStatus(failed: true);
      }
    }
  }

  void retry() => ref.invalidateSelf();
  void capture(String category, Object error, StackTrace? stack) => _reporter?.capture(category, error, stack);

  // 通用隐私页与诊断开关共用本地撤回意图；先使晚到授权失效，再等待取消完成。
  Future<void> privacyChanging(String kind, bool decision) async {
    final scope = ref.read(accountScopeProvider)?.encoding;
    if (!decision && {'diagnostics', 'notice', 'terms', 'age'}.contains(kind) && scope != null) {
      _pendingWithdrawals.add(scope);
    }
    _epoch = Object();
    final closing = _reporter?.retire();
    state = DiagnosticStatus(policy: state.policy, authority: state.authority, failed: true);
    await closing;
  }

  Future<void> setGranted(bool granted) async {
    final api = _api, policy = state.policy, authority = state.authority;
    if (api == null || policy == null || authority == null || state.loading) return;
    final previous = authority.purposeRecords.where((r) => r.kind == 'diagnostics' && r.decision).firstOrNull;
    final version = granted
        ? policy.purposeVersions['diagnostics']
        : previous?.version ?? policy.purposeVersions['diagnostics'];
    if (version == null) return;
    final epoch = _epoch;
    final scope = ref.read(accountScopeProvider)?.encoding;
    if (!granted && scope != null) _pendingWithdrawals.add(scope);
    // 点击撤回在第一个 await 前关闭采集和取消传输，即使服务端不可达也保持本地关闭。
    final closing = _reporter?.retire();
    state = DiagnosticStatus(policy: policy, authority: authority, loading: true);
    await closing;
    if (!_current(epoch)) return;
    try {
      await api.updatePrivacy(
        PrivacyUpdate(expectedRevision: authority.revision, kind: 'diagnostics', version: version, decision: granted),
      );
      if (!_current(epoch)) return;
      if (!granted) _pendingWithdrawals.remove(scope);
      ref.invalidate(privacyControllerProvider);
      ref.invalidateSelf();
      // 下一构建重新核验政策和本人证据，不在失效后覆盖新状态。
    } catch (_) {
      if (_current(epoch)) state = DiagnosticStatus(policy: policy, authority: authority, failed: true);
    }
  }
}
