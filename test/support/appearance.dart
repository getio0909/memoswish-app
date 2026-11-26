import 'dart:io';

import 'package:memoswish/data/storage/appearance_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// 纯偏好测试使用未创建的私有子目录，避免调用原生路径插件。
AppearanceStore testAppearanceStore(SharedPreferences prefs) => AppearanceStore(
  prefs,
  () async => Directory('${Directory.systemTemp.path}/ui1-no-image-${const Uuid().v4()}'),
  'test.',
);

Future<SharedPreferences> resetTestPreferences() {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}
