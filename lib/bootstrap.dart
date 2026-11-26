/// 公开宿主启动面，原生发行核验先于偏好、安全存储及网络访问。
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/clock.dart';
import 'core/config.dart';
import 'core/edition.dart';
import 'data/api/memoswish_api.dart';
import 'data/auth/account_export.dart';
import 'data/storage/learning_cleanup.dart';
import 'data/storage/learning_database.dart';
import 'data/storage/prefs_stores.dart';
import 'data/storage/secure_session_store.dart';
import 'engine/auth/session_bootstrap.dart';
import 'presentation/providers.dart';
import 'presentation/startup_failure.dart';

/// 仅宿主层解析 Flutter flavor，桌面公开发行只接受社区版。
EditionConfiguration resolveEdition({required TargetPlatform platform, String? flavor, String configuredEdition = ''}) {
  final name = flavor ?? (configuredEdition.isEmpty ? 'community' : configuredEdition);
  final edition = switch (name) {
    'community' => EditionConfiguration.community,
    'commercial' => EditionConfiguration.commercial,
    _ => throw StateError('Unknown edition'),
  };
  if (configuredEdition.isNotEmpty && configuredEdition != name) throw StateError('Edition flavor mismatch');
  if (platform != TargetPlatform.android && platform != TargetPlatform.iOS && name != 'community') {
    throw StateError('Desktop supports community only');
  }
  return edition;
}

/// 原生宿主返回安装身份和实际注册的回调，缺少桥接或配置不符均停止启动。
Future<void> validateNativeEdition(EditionConfiguration edition, TargetPlatform platform) async {
  edition.validate();
  if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
    if (edition.name != 'community' || edition.namespace.isNotEmpty) {
      throw StateError('Desktop supports community only');
    }
    return;
  }
  final identity = await const MethodChannel('com.memoswish.app/edition').invokeMapMethod<String, String>('identity');
  if (identity?['edition'] != edition.name ||
      identity?['applicationId'] != edition.applicationId ||
      identity?['callbackScheme'] != edition.callbackScheme ||
      identity?['namespace'] != edition.namespace) {
    throw StateError('Native edition identity mismatch');
  }
}

/// 独立宿主可以等待准备完成后，将返回的根组件交给 runApp。
Future<Widget> prepareMemoswish({EditionConfiguration? edition}) async {
  AppConfig.validateEnvironment();
  WidgetsFlutterBinding.ensureInitialized();
  const configuredEdition = String.fromEnvironment('MEMOSWISH_EDITION');
  final configuration =
      edition ??
      resolveEdition(platform: defaultTargetPlatform, flavor: appFlavor, configuredEdition: configuredEdition);
  if ((appFlavor != null && configuration.name != appFlavor) ||
      (configuredEdition.isNotEmpty && configuredEdition != configuration.name)) {
    throw StateError('Host edition flavor mismatch');
  }
  await validateNativeEdition(configuration, defaultTargetPlatform);
  final prefs = await SharedPreferences.getInstance();
  final sessions = SecureSessionStore(
    prefs,
    PlatformCredentialVault(edition: configuration),
    prefix: configuration.preferencePrefix,
  );
  await sessions.initialize();
  final restorationError = await prepareStoredSession(
    store: sessions,
    clock: SystemClock(),
    fetchInfo: (url) async {
      final api = MemoswishApi(baseUrl: url);
      try {
        return await api.serverInfo();
      } finally {
        api.close();
      }
    },
  );
  final support = await getApplicationSupportDirectory();
  final learning = await LearningDatabase.open('${support.path}/learntok-${configuration.name}-learning.sqlite');
  await LearningCleanup(
    database: learning,
    prefs: prefs,
    edition: configuration,
    assets: Directory('${support.path}/${configuration.assetDirectoryName}'),
    eraseExport: (scope) => FileAccountExport(
      share: (_) async {},
      fileName: '${configuration.exportPrefix}-${scopeKey(scope)}.json',
    ).erase(),
  ).resume();
  return ProviderScope(
    overrides: [
      learningDatabaseProvider.overrideWithValue(learning),
      editionProvider.overrideWithValue(configuration),
      sharedPreferencesProvider.overrideWithValue(prefs),
      sessionStoreProvider.overrideWithValue(sessions),
      initialSessionErrorProvider.overrideWithValue(restorationError),
      assetCacheDirectoryProvider.overrideWithValue(Directory('${support.path}/${configuration.assetDirectoryName}')),
    ],
    child: const MemoswishApp(),
  );
}

/// 默认入口与独立宿主共用启动失败界面，重试重新核验原生身份。
Future<void> runMemoswish({EditionConfiguration? edition}) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    runApp(await prepareMemoswish(edition: edition));
  } catch (_) {
    runApp(StartupFailureApp(onRetry: () => runMemoswish(edition: edition)));
  }
}
