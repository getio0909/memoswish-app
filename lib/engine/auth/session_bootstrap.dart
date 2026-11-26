import '../../core/clock.dart';
import '../../core/config.dart';
import '../../core/errors.dart';
import '../../domain/domain.dart';

/// 截止是部署配置的固定 Unix 秒，未设置时不从重启时间推算。
bool legacySessionAllowed(DateTime now, {int cutoff = AppConfig.legacyVerifyUntil}) =>
    cutoff == 0 || now.millisecondsSinceEpoch < cutoff * 1000;

/// 启动时先探测旧会话的服务端能力，升级后不能先暴露旧 JWT 给私有仓储。
Future<MemoswishException?> prepareStoredSession({
  required SessionStore store,
  required Future<ServerInfo> Function(String) fetchInfo,
  required Clock clock,
  int cutoff = AppConfig.legacyVerifyUntil,
}) async {
  final saved = store.loadSession();
  if (saved == null) return null;
  if (saved.mode != ConnectionMode.demo && saved.accessToken != null) {
    try {
      if (!AccountScope.allowsCredentialTransport(Uri.parse(AccountScope.canonicalServer(saved.baseUrl)))) {
        await store.clearSession();
        return const CredentialTransportException();
      }
    } on FormatException {
      await store.clearSession();
      return const ReauthenticationException('Invalid saved server address');
    }
  }
  if (saved.isOpaque || saved.mode == ConnectionMode.demo || !saved.serverInfo.requiresLogin) {
    return null;
  }
  ServerInfo info;
  try {
    info = await fetchInfo(saved.baseUrl);
    if (info.protocolMajor != AppConfig.supportedProtocolMajor) {
      await store.clearSession();
      return const IncompatibleServerException('Unsupported server protocol');
    }
  } catch (_) {
    await store.clearSession();
    return const ReauthenticationException('Legacy capability discovery failed');
  }
  if (info.opaqueSessions || !legacySessionAllowed(clock.nowUtc(), cutoff: cutoff) || saved.isExpired(clock.nowUtc())) {
    // 只删凭据，不删除已有账户范围的快照、队列和摘要校验资产。
    await store.clearSession();
    return const ReauthenticationException('Legacy session requires interactive authentication');
  }
  await store.saveSession(
    Session(
      mode: saved.mode,
      baseUrl: saved.baseUrl,
      serverInfo: info,
      accessToken: saved.accessToken,
      expiresAt: saved.expiresAt,
      user: saved.user,
    ),
  );
  return null;
}
