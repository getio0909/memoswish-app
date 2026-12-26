import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/errors.dart';
import '../../core/json.dart';
import '../../data/storage/prefs_stores.dart';
import '../../domain/domain.dart';
import '../providers.dart';

typedef ServerInfoSnapshot = ({ServerInfo info, DateTime refreshedAt});

String? _serverUrl(Session? session) => session?.mode == ConnectionMode.selfHosted ? session?.baseUrl : null;

// 公开信息独立刷新，避免替换会话对象而重建学习视口或重开账户资源。
final liveServerInfoProvider = FutureProvider.autoDispose<ServerInfoSnapshot?>((ref) async {
  final url = _serverUrl(ref.watch(sessionProvider));
  if (url == null) return null;

  final clock = ref.read(clockProvider);
  final api = ref.read(apiFactoryProvider)(url);
  ref.onDispose(api.close);
  final info = await api.serverInfo();
  if (!ref.mounted) return null;
  if (info.protocolMajor != AppConfig.supportedProtocolMajor) {
    throw const IncompatibleServerException('Unsupported server-info protocol major');
  }
  final refreshedAt = clock.nowUtc();
  try {
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          PrefsKeys.serverInfo,
          jsonEncode({'url': url, 'info': info.toJson(), 'refreshed_at': formatRfc3339(refreshedAt)}),
        );
  } catch (_) {
    // 本地缓存写入失败不影响当前在线结果。
  }
  if (ref.mounted) ref.invalidate(cachedServerInfoProvider);
  return (info: info, refreshedAt: refreshedAt);
}, retry: (_, _) => null);

final cachedServerInfoProvider = Provider.autoDispose<ServerInfoSnapshot?>((ref) {
  final url = ref.watch(sessionProvider.select(_serverUrl));
  if (url == null) return null;
  try {
    final saved = ref.watch(sharedPreferencesProvider).getString(PrefsKeys.serverInfo);
    if (saved == null) return null;
    final data = asJsonMap(jsonDecode(saved));
    if (data['url'] != url) return null;
    final info = data.reqObject('info', ServerInfo.fromJson);
    final refreshedAt = data.optDateTime('refreshed_at');
    if (refreshedAt == null || info.protocolMajor != AppConfig.supportedProtocolMajor) return null;
    return (info: info, refreshedAt: refreshedAt);
  } catch (_) {
    return null;
  }
});

/// 判断服务器支持哪些功能时使用最新的信息；离线时沿用上次读到的。
final currentServerInfoProvider = Provider.autoDispose<ServerInfo?>((ref) {
  final live = ref.watch(liveServerInfoProvider);
  return (live.hasError ? null : live.value?.info) ??
      ref.watch(cachedServerInfoProvider)?.info ??
      ref.watch(sessionProvider)?.serverInfo;
});

/// 没有起名的服务端用地址称呼，不显示程序名。
String serverLabel(ServerInfo info, String baseUrl) {
  final authority = Uri.tryParse(baseUrl)?.authority ?? '';
  return info.name == 'memoswishd' && authority.isNotEmpty ? authority : info.name;
}
