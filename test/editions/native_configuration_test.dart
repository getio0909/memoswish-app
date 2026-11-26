import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android flavor declarations retain community identity and separate reference identity', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(gradle, contains('applicationId = "com.memoswish.app"'));
    expect(gradle, contains('create("community")'));
    expect(gradle, contains('create("commercial")'));
    expect(gradle, contains('applicationIdSuffix = ".commercial"'));
    for (final scheme in ['com.memoswish.app', 'com.memoswish.app.commercial']) {
      expect(gradle, contains('"memoswish_callback_scheme", "$scheme"'));
    }
    expect(manifest, contains('android:scheme="@string/memoswish_callback_scheme"'));
    expect(manifest, contains('android:icon="\${editionIcon}"'));
    expect(manifest, contains('android:allowBackup="false"'));
    expect(RegExp(r'manifestPlaceholders\["editionIcon"\] = "@mipmap/ic_launcher"').allMatches(gradle), hasLength(2));
  });

  test('all iOS scheme actions resolve to edition-qualified configurations', () {
    final project = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final blocks = RegExp(r'([A-F0-9]{24}) /\* ([^\n]+) \*/ = \{\n\s*isa = XCBuildConfiguration;[\s\S]*?\n\t\t\};')
        .allMatches(project)
        .toList();
    final runnerBlocks = blocks.where((match) => match[0]!.contains('INFOPLIST_FILE = Runner/Info.plist;')).toList();
    for (final edition in ['community', 'commercial']) {
      final scheme = File('ios/Runner.xcodeproj/xcshareddata/xcschemes/$edition.xcscheme').readAsStringSync();
      for (final mode in ['Debug', 'Profile', 'Release']) {
        final name = '$mode-$edition';
        expect(scheme, contains('buildConfiguration = "$name"'));
        final block = runnerBlocks.singleWhere((match) => match[2] == name)[0]!;
        final id = edition == 'community' ? 'com.memoswish.app' : 'com.memoswish.app.commercial';
        final callback = edition == 'community' ? 'com.memoswish.app' : 'com.memoswish.app.commercial';
        expect(block, contains('PRODUCT_BUNDLE_IDENTIFIER = $id;'));
        expect(block, contains('MEMOSWISH_EDITION = $edition;'));
        expect(block, contains('MEMOSWISH_CALLBACK_SCHEME = $callback;'));
        expect(block, contains('MEMOSWISH_NAMESPACE = "${edition == 'community' ? '' : 'commercial'}";'));
        expect(
          block,
          contains('ASSETCATALOG_COMPILER_APPICON_NAME = ${edition == 'community' ? 'AppIcon' : 'AppIconCommercial'};'),
        );
        // project、应用与测试 target 的配置和引用必须成对存在。
        final matching = blocks.where((match) => match[2] == name).toList();
        expect(matching, hasLength(3));
        for (final match in matching) {
          expect(project, contains('${match[1]} /* $name */,'));
        }
      }
    }
    for (final mode in ['Debug', 'Profile', 'Release']) {
      final block = runnerBlocks.singleWhere((match) => match[2] == mode)[0]!;
      expect(block, contains('MEMOSWISH_EDITION = community;'));
      expect(block, contains('PRODUCT_BUNDLE_IDENTIFIER = com.memoswish.app;'));
    }
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('<string>\$(MEMOSWISH_CALLBACK_SCHEME)</string>'));
    expect(plist, contains('<string>\$(MEMOSWISH_EDITION)</string>'));
    expect(plist, contains('<string>\$(MEMOSWISH_NAMESPACE)</string>'));
    final entitlements = File('ios/Runner/Runner.entitlements').readAsStringSync();
    expect(entitlements, contains('\$(AppIdentifierPrefix)\$(PRODUCT_BUNDLE_IDENTIFIER)'));
    final catalog = Directory('ios/Runner/Assets.xcassets/AppIconCommercial.appiconset');
    final contents = jsonDecode(File('${catalog.path}/Contents.json').readAsStringSync()) as Map<String, dynamic>;
    final images = contents['images'] as List<dynamic>;
    for (final image in images.cast<Map<String, dynamic>>()) {
      expect(File('${catalog.path}/${image['filename']}').existsSync(), true);
    }
  });
  test('desktop products and Apple localized-name build phases use the canonical identity', () {
    expect(File('linux/CMakeLists.txt').readAsStringSync(), contains('set(APPLICATION_ID "com.memoswish.app")'));
    expect(File('linux/CMakeLists.txt').readAsStringSync(), contains('set(BINARY_NAME "memoswish")'));
    expect(File('windows/CMakeLists.txt').readAsStringSync(), contains('set(BINARY_NAME "memoswish")'));
    expect(File('windows/runner/main.cpp').readAsStringSync(), contains('window.Create(MEMOSWISH_PRODUCT_NAME_W,'));
    expect(File('windows/runner/main.cpp').readAsStringSync(), contains('#include "brand_name.h"'));
    expect(File('windows/runner/brand_name.h').readAsStringSync(), contains('L"Memoswish"'));
    final mac = File('macos/Runner/Configs/AppInfo.xcconfig').readAsStringSync();
    expect(mac, contains('PRODUCT_BUNDLE_IDENTIFIER = com.memoswish.app'));
    expect(mac, contains('PRODUCT_NAME = Memoswish'));
    for (final platform in ['ios', 'macos']) {
      final project = File('$platform/Runner.xcodeproj/project.pbxproj').readAsStringSync();
      expect(project, contains('install_apple_name.sh'));
      expect(project, contains('Runner/Brand/'));
      expect(project, contains('zh-Hans.lproj/InfoPlist.strings'));
    }
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, isNot(contains('"app_name",')));
    expect(gradle, isNot(contains('dev.learntok')));
  });
}
