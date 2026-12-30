/// 公开宿主启动面，原生发行核验先于偏好、安全存储及网络访问。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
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
import 'core/logging.dart';
import 'data/api/memoswish_api.dart';
import 'data/auth/account_export.dart';
import 'data/storage/appearance_store.dart';
import 'data/storage/learning_cleanup.dart';
import 'data/storage/learning_database.dart';
import 'data/storage/prefs_stores.dart';
import 'data/storage/secure_session_store.dart';
import 'engine/auth/session_bootstrap.dart';
import 'presentation/appearance/appearance_controller.dart';
import 'presentation/layout/paper.dart';
import 'presentation/providers.dart';
import 'presentation/startup_failure.dart';

/// 在读取凭据前核对 Android 和 iOS 安装身份及系统回调。
Future<void> validateNativeIdentity(TargetPlatform platform) async {
  if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) return;

  final identity = await const MethodChannel('com.memoswish.app/edition').invokeMapMethod<String, String>('identity');
  if (identity?['edition'] != 'community' ||
      identity?['applicationId'] != 'com.memoswish.app' ||
      identity?['callbackScheme'] != 'com.memoswish.app' ||
      identity?['namespace'] != '') {
    throw StateError('Native app identity mismatch');
  }
}

/// 依赖包的许可由 Flutter 收集，自带的字体、听写和跟读的模型与运行库要另外登记。
void registerBundledLicences() => LicenseRegistry.addLicense(() async* {
  yield LicenseEntryWithLineBreaks(const [paperFont], await rootBundle.loadString('assets/fonts/OFL.txt'));
  final data = await rootBundle.load('assets/practice/licences.txt.gz');
  final text = utf8.decode(gzip.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)));
  for (final part in text.split('\f')) {
    final name = part.indexOf('\n');
    yield LicenseEntryWithLineBreaks([part.substring(0, name)], part.substring(name + 1));
  }
});

/// 独立宿主可以等待准备完成后，将返回的根组件交给 runApp。
Future<Widget> prepareMemoswish({VoidCallback? onFirstMeaningfulFrame}) async {
  AppConfig.validateEnvironment();
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicences();
  await validateNativeIdentity(defaultTargetPlatform);
  final prefs = await SharedPreferences.getInstance();
  if (Platform.isAndroid) {
    await syncAndroidLaunchTheme(storedThemeMode(AppearanceStore(prefs, getApplicationSupportDirectory)));
  }
  final sessions = SecureSessionStore(prefs, PlatformCredentialVault());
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
  final learning = await LearningDatabase.open('${support.path}/${LearningDatabase.storageFileName}');
  final assets = Directory('${support.path}/learntok_assets');
  await LearningCleanup(
    database: learning,
    prefs: prefs,
    assets: assets,
    eraseExport: (scope) =>
        FileAccountExport(share: (_) async {}, fileName: FileAccountExport.scopedFileName(scopeKey(scope))).erase(),
  ).resume();
  return ProviderScope(
    overrides: [
      learningDatabaseProvider.overrideWithValue(learning),
      sharedPreferencesProvider.overrideWithValue(prefs),
      sessionStoreProvider.overrideWithValue(sessions),
      initialSessionErrorProvider.overrideWithValue(restorationError),
      assetCacheDirectoryProvider.overrideWithValue(assets),
    ],
    child: MemoswishApp(onFirstMeaningfulFrame: onFirstMeaningfulFrame),
  );
}

/// 默认入口与独立宿主共用启动失败界面，重试重新核验原生身份。
Future<void> runMemoswish() async {
  final started = Stopwatch()..start();
  final binding = WidgetsFlutterBinding.ensureInitialized()..deferFirstFrame();
  // Android 14 及更早的版本也让页面画到手势条下面，否则那里会露出一条别的颜色。
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  var released = false;
  void reveal({required bool ready}) {
    if (released) return;
    released = true;
    binding.allowFirstFrame();
    if (ready && kProfileMode) {
      unawaited(
        binding.waitUntilFirstFrameRasterized.then((_) {
          final elapsed = started.elapsedMilliseconds;
          developer.Timeline.instantSync('Memoswish.firstMeaningfulFrame', arguments: {'elapsedMs': elapsed});
          const Logger('startup').info('First meaningful Flutter frame: $elapsed ms');
        }),
      );
    }
  }

  try {
    runApp(await prepareMemoswish(onFirstMeaningfulFrame: () => reveal(ready: true)));
  } catch (_) {
    runApp(const StartupFailureApp(onRetry: runMemoswish));
    reveal(ready: false);
  }
}
