import '../../domain/entities/account_lifecycle.dart';
import '../../domain/entities/server.dart';
import '../../domain/ports/account.dart';
import 'memoswish_api.dart';

class ApiAccountRepository implements LifecycleAccountRepository {
  ApiAccountRepository(this.api);
  final MemoswishApi api;
  @override
  Future<List<LinkedIdentity>> identities() => api.linkedIdentities();
  @override
  Future<void> unlink(String provider) => api.unlinkIdentity(provider);
  @override
  Future<Map<String, Object?>> export() => api.exportAccountData();
  @override
  Future<Map<String, Object?>> exportData({bool workspace = false}) =>
      api.exportScopedAccountData(workspace: workspace);
  @override
  Future<PersonalAccountExport> exportPersonal() => api.exportPersonalAccount();
  @override
  Future<WorkspaceExport> exportWorkspace() => api.exportWorkspace();
  @override
  Future<int> leaveWorkspace(WorkspaceConfirmation request) => api.leaveWorkspace(request);
  @override
  Future<int> deleteWorkspace(WorkspaceConfirmation request) => api.deleteWorkspace(request);
  @override
  Future<int> closeAccount(CloseAccountRequest request) => api.closeAccount(request);
  @override
  Future<int> transferOwnership(TransferOwnershipRequest request) => api.transferOwnership(request);
  @override
  Future<int> erase() => api.eraseAccount();
}
