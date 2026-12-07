import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/theme.dart';

Future<(ui.Image, List<int>)> pixels(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  return (image, data!.buffer.asUint8List());
}

void main() {
  test('Android 11 light-system launch uses the dark brand surface before Flutter restores explicit Dark', () {
    const res = 'android/app/src/main/res';
    for (final qualifier in ['drawable', 'drawable-v21']) {
      final launch = File('$res/$qualifier/launch_background.xml').readAsStringSync();
      expect(launch, contains('<item android:drawable="@color/brand_background"/>'));
    }
    for (final qualifier in ['values', 'values-night']) {
      final styles = File('$res/$qualifier/styles.xml').readAsStringSync();
      expect(styles, contains('android:windowBackground">@drawable/launch_background'));
      expect(styles, contains('android:windowBackground">@color/brand_background'));
      expect(styles, contains('android:windowLightStatusBar">false'));
    }
  });

  test('master and every generated platform asset retain their source digest', () {
    final manifest = jsonDecode(File('assets/brand/generated.json').readAsStringSync()) as Map<String, dynamic>;
    expect(sha256.convert(File('assets/brand/master.svg').readAsBytesSync()).toString(), manifest['master_sha256']);
    final outputs = manifest['outputs'] as Map<String, dynamic>;
    for (final entry in outputs.entries) {
      expect(sha256.convert(File(entry.key).readAsBytesSync()).toString(), entry.value, reason: entry.key);
    }
    expect(outputs.keys, contains('windows/runner/resources/app_icon.ico'));
    expect(outputs.keys, contains('linux/runner/resources/app_icon.png'));
    expect(outputs.keys, contains(startsWith('ios/Runner/Assets.xcassets/AppIcon.appiconset/')));
    expect(outputs.keys, isNot(contains(contains(RegExp('commercial', caseSensitive: false)))));
  });

  test('all nontransparent foreground pixels including stroke fit the 66 dp safe circle', () async {
    final (image, rgba) = await pixels('assets/brand/mark.png');
    var visible = 0;
    var radius = 0.0;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        if (rgba[(y * image.width + x) * 4 + 3] == 0) continue;
        visible++;
        final dx = (x + 0.5) * 108 / image.width - 54;
        final dy = (y + 0.5) * 108 / image.height - 54;
        radius = math.max(radius, math.sqrt(dx * dx + dy * dy));
      }
    }
    expect(visible, greaterThan(10000));
    expect(radius, lessThanOrEqualTo(33));
    image.dispose();
  });

  test('themed alpha mask has transparent text holes and no opaque black overlay', () async {
    final (image, rgba) = await pixels('assets/brand/monochrome.png');
    int alphaAt(double x, double y) => rgba[((y * 4).floor() * image.width + (x * 4).floor()) * 4 + 3];
    for (var index = 0; index < rgba.length; index += 4) {
      if (rgba[index + 3] == 0) continue;
      expect(rgba.sublist(index, index + 3), [255, 255, 255]);
    }
    for (final y in [44, 52, 60]) {
      expect(alphaAt(44 * 0.86 + 7.56, y * 0.86 + 7.56), 0);
      expect(alphaAt(44 * 0.86 + 7.56, (y + 3) * 0.86 + 7.56), 255);
    }
    expect(alphaAt(54, 54), 255);
    expect(alphaAt(5, 5), 0);
    image.dispose();
  });

  test('Apple app icons use RGB PNG without an alpha channel', () {
    final catalog = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
    for (final file in catalog.listSync().whereType<File>().where((file) => file.path.endsWith('.png'))) {
      expect(file.readAsBytesSync()[25], 2, reason: file.path);
    }
  });

  test('Android API variants preserve adaptive, monochrome, matching splash and legacy fallbacks', () {
    const res = 'android/app/src/main/res';
    expect(File('$res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync(), isNot(contains('<monochrome')));
    expect(
      File('$res/mipmap-anydpi-v33/ic_launcher.xml').readAsStringSync(),
      contains('<monochrome android:drawable="@drawable/brand_monochrome"'),
    );
    final mono = File('$res/drawable/brand_monochrome.xml').readAsStringSync();
    expect(mono, contains('android:fillType="evenOdd"'));
    expect(mono, isNot(contains('#000000')));
    for (final (mode, brightness) in [('', ui.Brightness.light), ('-night', ui.Brightness.dark)]) {
      final styles = File('$res/values$mode-v31/styles.xml').readAsStringSync();
      expect(styles, contains('android:windowSplashScreenBackground">@color/launch_surface'));
      expect(styles, contains('android:windowSplashScreenAnimatedIcon">@drawable/brand_splash'));
      final surface = buildMemoswishTheme(brightness: brightness).colorScheme.surface.toARGB32();
      final hex = (surface & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase();
      expect(File('$res/values$mode/launch_colors.xml').readAsStringSync(), contains('>#$hex<'));
      expect(styles, contains('android:windowBackground">@color/launch_surface'));
    }
    expect(File('$res/values/brand_colors.xml').readAsStringSync(), contains('#0B0A0E'));
    final launch = File('$res/drawable/launch_background.xml').readAsStringSync();
    expect(launch, File('$res/drawable-v21/launch_background.xml').readAsStringSync());
    expect(launch, contains('@drawable/brand_splash'));
    expect(File('$res/drawable-v31/launch_background.xml').readAsStringSync(), contains('@color/launch_surface'));
    for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      expect(File('$res/mipmap-$density/ic_launcher.png').existsSync(), isTrue);
    }
  });
}
