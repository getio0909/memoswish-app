/// 读取安装包版本，供设置页与未登录的“我的”页展示。
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/localization.dart';

/// Android 返回 versionName 与 versionCode；其他平台或通道不可用时为空。
final appVersionProvider = FutureProvider<String?>((ref) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final info = await const MethodChannel('com.memoswish.app/edition').invokeMapMethod<String, String>('appVersion');
    final name = info?['versionName'] ?? '';
    final code = info?['versionCode'] ?? '';
    if (name.isEmpty) return null;
    return code.isEmpty ? name : '$name ($code)';
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
});

/// 版本行；版本未知时不显示。
class AppVersionTile extends ConsumerWidget {
  const AppVersionTile({super.key, this.contentPadding});
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).value;
    if (version == null) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('app-version'),
      contentPadding: contentPadding,
      leading: const Icon(Icons.info_outline),
      title: Text(stringsOf(context).appVersionTitle),
      subtitle: Text(version),
    );
  }
}
