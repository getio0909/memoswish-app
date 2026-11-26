import '../../domain/entities/account_lifecycle.dart';
import '../../domain/ports/account.dart';

class AccountErasureResult {
  const AccountErasureResult(this.status, {this.localCleanupFailed = false});
  final int status;
  final bool localCleanupFailed;
}

/// 服务端确认撤销后清理本地副本；202 不能显示为外部清理已完成。
class AccountActions {
  AccountActions({
    required this.repository,
    required this.clearLocal,
    required this.destination,
    this.supportsLifecycle = false,
    this.clearAccountLocal,
    this.clearWorkspaceLocal,
    this.command,
  });
  final Future<T> Function<T>(Future<T> Function() operation, {bool accountWide})? command;
  Future<T> _run<T>(Future<T> Function() operation, {bool accountWide = false}) =>
      command == null ? operation() : command!(operation, accountWide: accountWide);
  final bool supportsLifecycle;
  final Future<void> Function()? clearAccountLocal;
  final Future<void> Function()? clearWorkspaceLocal;
  final AccountRepository repository;
  final Future<void> Function() clearLocal;
  final AccountExportDestination destination;
  LifecycleAccountRepository get _lifecycle {
    final repo = repository;
    if (!supportsLifecycle || repo is! LifecycleAccountRepository) throw StateError('Explicit lifecycle unavailable');
    return repo;
  }

  Future<PersonalAccountExport> closurePreview() => _run(_lifecycle.exportPersonal);
  Future<void> export() =>
      _run(() async => destination.save(supportsLifecycle ? await _lifecycle.exportData() : await repository.export()));
  Future<void> exportWorkspace() => _run(() async => destination.save(await _lifecycle.exportData(workspace: true)));
  Future<AccountErasureResult> leave(WorkspaceConfirmation request) =>
      _run(() => _complete(_lifecycle.leaveWorkspace(request), clearLocal));
  Future<AccountErasureResult> deleteWorkspace(WorkspaceConfirmation request) =>
      _run(() => _complete(_lifecycle.deleteWorkspace(request), clearWorkspaceLocal ?? clearLocal));
  Future<AccountErasureResult> closeAccount(CloseAccountRequest request) =>
      _run(() => _complete(_lifecycle.closeAccount(request), clearAccountLocal ?? clearLocal), accountWide: true);
  Future<AccountErasureResult> _complete(Future<int> operation, Future<void> Function() cleanup) async {
    final status = await operation;
    if (status != 202 && status != 204) throw StateError('Unexpected lifecycle response');
    try {
      await cleanup();
      return AccountErasureResult(status);
    } catch (_) {
      return AccountErasureResult(status, localCleanupFailed: true);
    }
  }

  Future<AccountErasureResult> erase() => _run(_erase);

  Future<AccountErasureResult> _erase() async {
    final status = await repository.erase();
    if (status != 202 && status != 204) throw StateError('Unexpected account erasure response');
    try {
      await clearLocal();
      return AccountErasureResult(status);
    } catch (_) {
      // 本机清理失败不能把服务端已提交的撤销显示为删除请求失败。
      return AccountErasureResult(status, localCleanupFailed: true);
    }
  }
}
