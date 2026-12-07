import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android exposes one release-compatible flavor and preserves the installed identity', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(gradle, contains('applicationId = "com.memoswish.app"'));
    final flavors = RegExp(r'create\("([^"]+)"\) \{\s+dimension = "edition"').allMatches(gradle);
    expect(flavors.map((match) => match[1]), ['community']);
    expect(gradle, isNot(contains('applicationIdSuffix')));
    expect(Directory('android/app/src/commercial').existsSync(), isFalse);
    expect(gradle, contains('"memoswish_edition", "community"'));
    expect(gradle, contains('"memoswish_namespace", ""'));
    expect(gradle, contains('"memoswish_callback_scheme", "com.memoswish.app"'));
    expect(gradle, contains('versionCode = flutter.versionCode'));
    expect(gradle, contains('versionName = flutter.versionName'));
    expect(gradle, contains('signingConfig = signingConfigs.findByName("release")'));
    expect(gradle, contains('dependsOn(validateReleaseSigning)'));
    expect(manifest, contains('android:scheme="@string/memoswish_callback_scheme"'));
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
    expect(manifest, contains('android:allowBackup="false"'));
  });

  test('both iOS entry schemes resolve to the same app identity and signing settings', () {
    final project = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    final blocks = RegExp(r'([A-F0-9]{24}) /\* ([^\n]+) \*/ = \{\n\s*isa = XCBuildConfiguration;[\s\S]*?\n\t\t\};')
        .allMatches(project)
        .toList();
    final runnerBlocks = blocks.where((match) => match[0]!.contains('INFOPLIST_FILE = Runner/Info.plist;')).toList();
    const schemes = 'ios/Runner.xcodeproj/xcshareddata/xcschemes';
    expect(
      Directory(schemes).listSync().map((file) => file.uri.pathSegments.last),
      unorderedEquals(['Runner.xcscheme', 'community.xcscheme']),
    );
    expect(project.toLowerCase(), isNot(contains('commercial')));
    expect(runnerBlocks, hasLength(6));
    for (final schemeName in ['Runner', 'community']) {
      final scheme = File('$schemes/$schemeName.xcscheme').readAsStringSync();
      final suffix = schemeName == 'community' ? '-community' : '';
      for (final mode in ['Debug', 'Profile', 'Release']) {
        final name = '$mode$suffix';
        expect(scheme, contains('buildConfiguration = "$name"'));
        final block = runnerBlocks.singleWhere((match) => match[2] == name)[0]!;
        expect(block, contains('PRODUCT_BUNDLE_IDENTIFIER = com.memoswish.app;'));
        expect(block, contains('MEMOSWISH_EDITION = community;'));
        expect(block, contains('MEMOSWISH_CALLBACK_SCHEME = com.memoswish.app;'));
        expect(block, contains('MEMOSWISH_NAMESPACE = "";'));
        expect(block, contains('ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;'));
        expect(block, contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'));
        expect(block, contains(r'CURRENT_PROJECT_VERSION = "$(FLUTTER_BUILD_NUMBER)";'));
        // project、应用与测试 target 的配置和引用必须成对存在。
        final matching = blocks.where((match) => match[2] == name).toList();
        expect(matching, hasLength(3));
        for (final match in matching) {
          expect(project, contains('${match[1]} /* $name */,'));
        }
      }
    }
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains(r'<string>$(MEMOSWISH_CALLBACK_SCHEME)</string>'));
    expect(plist, contains(r'<string>$(MEMOSWISH_EDITION)</string>'));
    expect(plist, contains(r'<string>$(MEMOSWISH_NAMESPACE)</string>'));
    final entitlements = File('ios/Runner/Runner.entitlements').readAsStringSync();
    expect(entitlements, contains(r'$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)'));
    const assets = 'ios/Runner/Assets.xcassets';
    final catalog = Directory('$assets/AppIcon.appiconset');
    expect(Directory('$assets/AppIconCommercial.appiconset').existsSync(), isFalse);
    expect(Directory('ios/Runner/Brand/commercial').existsSync(), isFalse);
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
