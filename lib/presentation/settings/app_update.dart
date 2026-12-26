/// 服务端已经是更新的版本时，提示去网站下载新的 App。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/setting_row.dart';
import '../privacy/privacy_controller.dart';
import 'app_version.dart';
import 'server_info_provider.dart';

/// App 与服务端同时以相同版本号发布；只比较已连接服务端报告的版本，不访问其他网站。
final appUpdateProvider = Provider.autoDispose<String?>((ref) {
  final installed = _parse(ref.watch(appVersionProvider).value?.split(' ').first);
  // App 启动和回到前台时会刷新这份公开信息，这里不另发请求。
  final server = ref.watch(cachedServerInfoProvider)?.info.version;
  final offered = _parse(server);
  if (installed == null || offered == null) return null;
  for (var i = 0; i < 3; i++) {
    if (offered[i] != installed[i]) return offered[i] > installed[i] ? server : null;
  }
  return null;
});

/// 只接受正式版本号；测试版和自行构建的版本不提示。
List<int>? _parse(String? version) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(version ?? '');
  return match == null ? null : [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
}

class AppUpdateTile extends ConsumerWidget {
  const AppUpdateTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appUpdateProvider);
    if (version == null) return const SizedBox.shrink();
    final s = stringsOf(context);
    return SettingRow(
      key: const ValueKey('app-update'),
      leading: Icon(
        Icons.system_update_outlined,
        size: ReadingLayout.actionIcon,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: s.updateTitle(version),
      hint: s.updateHint,
      external: true,
      onTap: () => ref.read(policyLauncherProvider)(Uri.parse(AppConfig.downloadPage)),
    );
  }
}
