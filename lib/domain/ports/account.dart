import '../entities/account_lifecycle.dart';
import '../entities/server.dart';

/// 账户管理绑定当前会话，完整导出保持服务器 JSON 的全部字段和资产。
abstract interface class AccountRepository {
  Future<List<LinkedIdentity>> identities();
  Future<void> unlink(String provider);
  Future<Map<String, Object?>> export();
  Future<int> erase();
}

abstract interface class AccountExportDestination {
  Future<void> save(Map<String, Object?> data);
}

/// 新能力独立于旧服务端兼容接口，禁止失败后自动降级为旧删除语义。
abstract interface class LifecycleAccountRepository implements AccountRepository {
  Future<Map<String, Object?>> exportData({bool workspace = false});
  Future<PersonalAccountExport> exportPersonal();
  Future<WorkspaceExport> exportWorkspace();
  Future<int> leaveWorkspace(WorkspaceConfirmation request);
  Future<int> deleteWorkspace(WorkspaceConfirmation request);
  Future<int> closeAccount(CloseAccountRequest request);
  Future<int> transferOwnership(TransferOwnershipRequest request);
}
