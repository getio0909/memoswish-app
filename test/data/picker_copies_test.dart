import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:memoswish/data/storage/picker_copies.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('returned iOS ownership deletes exact files and preserves replacements, sources and links', () async {
    final root = await Directory.systemTemp.createTemp('picker-returned-');
    addTearDown(() => root.delete(recursive: true));
    final cache = await Directory('${root.path}/cache').create();
    final temporary = await Directory('${root.path}/tmp').create();
    final owned = File('${temporary.path}/image_picker_A')..writeAsStringSync('A');
    final cached = File('${cache.path}/image_picker_cached')..writeAsStringSync('cached');
    final replacement = File('${temporary.path}/image_picker_B')..writeAsStringSync('B');
    final source = File('${root.path}/image_picker_source')..writeAsStringSync('source');
    final unrelated = File('${temporary.path}/unrelated')..writeAsStringSync('unrelated');
    final link = await Link('${temporary.path}/image_picker_link').create(source.path);
    final linkedDirectory = await Link('${root.path}/linked').create(temporary.path);
    final copies = PickerCopies(android: false, ios: true, cache: () async => cache, temporary: temporary);
    await copies.releaseReturned([
      XFile(owned.path),
      XFile(cached.path),
      XFile(source.path),
      XFile(unrelated.path),
      XFile(link.path),
      XFile('${linkedDirectory.path}/image_picker_B'),
    ]);
    await copies.releaseReturned([XFile(owned.path)]);
    expect(owned.existsSync(), isFalse);
    expect(cached.existsSync(), isFalse);
    expect(replacement.readAsStringSync(), 'B');
    expect(source.readAsStringSync(), 'source');
    expect(unrelated.readAsStringSync(), 'unrelated');
    expect(link.existsSync(), isTrue);
  });
  test('returned Android fixed path retains the replacement owned by native cancellation', () async {
    final root = await Directory.systemTemp.createTemp('picker-returned-android-');
    addTearDown(() => root.delete(recursive: true));
    final owned = await Directory('${root.path}/learntok-background-picker').create();
    final replacement = File('${owned.path}/original')..writeAsStringSync('B');
    final copies = PickerCopies(android: true, ios: false, cache: () async => root, temporary: root);
    await copies.releaseReturned([XFile(replacement.path)]);
    expect(replacement.readAsStringSync(), 'B');
  });
  test('Android cancellation waits for native copy owner before deleting files and metadata', () async {
    final root = await Directory.systemTemp.createTemp('picker-cancel-');
    addTearDown(() => root.delete(recursive: true));
    final owned = await Directory('${root.path}/learntok-background-picker').create();
    final original = File('${owned.path}/original')..writeAsStringSync('in flight');
    final unrelated = File('${root.path}/unrelated')..writeAsStringSync('preserve');
    final entered = Completer<void>();
    final drained = Completer<void>();
    final calls = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(BackgroundGalleryPicker.channel, (call) async {
      calls.add(call.method);
      if (call.method == 'cancel') {
        entered.complete();
        await drained.future;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(BackgroundGalleryPicker.channel, null));
    final cleaner = PickerCopies(
      android: true,
      ios: false,
      cache: () async => root,
      temporary: root,
      beforeCancel: () => BackgroundGalleryPicker.channel.invokeMethod<void>('cancel'),
      afterRelease: () => BackgroundGalleryPicker.channel.invokeMethod<void>('clearLegacy'),
    );
    final cancelling = cleaner.cancel();
    await entered.future;
    expect(original.existsSync(), isTrue);
    expect(calls, ['cancel']);
    drained.complete();
    await cancelling;
    expect(original.existsSync(), isFalse);
    expect(unrelated.readAsStringSync(), 'preserve');
    expect(calls, ['cancel', 'clearLegacy']);
  });
  for (final platform in ['ios', 'android']) {
    for (final outcome in ['success', 'cancel', 'failure', 'lost-data']) {
      test('$platform picker copies removed on $outcome with unrelated files preserved', () async {
        final sandbox = await Directory.systemTemp.createTemp('picker-copies-');
        addTearDown(() => sandbox.delete(recursive: true));
        final cache = await Directory('${sandbox.path}/Library/Caches').create(recursive: true);
        final temporary = await Directory('${sandbox.path}/tmp').create();
        final gallery = File('${sandbox.path}/gallery-original.jpg')..writeAsStringSync('gallery');
        final unrelated = File('${cache.path}/unrelated.jpg')..writeAsStringSync('cache');
        final unrelatedTemporary = File('${temporary.path}/unrelated.jpg')..writeAsStringSync('temporary');
        final copies = <File>[];
        if (platform == 'ios') {
          // Foundation 的缓存目录与 NSTemporaryDirectory 是两个独立位置。
          copies.add(File('${temporary.path}/image_picker_ABC.jpg')..writeAsStringSync('ios original'));
          copies.add(File('${cache.path}/image_picker_DEF.jpg')..writeAsStringSync('ios cached'));
        } else {
          // 专用目录收拢原图、缩放图和失败的部分写入，归属无需猜测 UUID 或文件名。
          final owned = await Directory('${cache.path}/learntok-background-picker').create();
          copies.add(File('${owned.path}/original')..writeAsStringSync('original'));
          copies.add(File('${owned.path}/scaled_original.jpg')..writeAsStringSync('resized'));
          copies.add(File('${owned.path}/partial')..writeAsStringSync('partial'));
          await Link('${owned.path}/link').create(gallery.path);
          final other = await Directory('${cache.path}/12345678-1234-1234-1234-123456789012').create();
          File('${other.path}/original.jpg').writeAsStringSync('unrelated uuid directory');
        }
        final cleaner = PickerCopies(
          android: platform == 'android',
          ios: platform == 'ios',
          cache: () async => cache,
          temporary: temporary,
        );
        await cleaner.release();
        await cleaner.release();
        expect(copies.every((file) => !file.existsSync()), true);
        expect(gallery.readAsStringSync(), 'gallery');
        expect(unrelated.readAsStringSync(), 'cache');
        expect(unrelatedTemporary.readAsStringSync(), 'temporary');
        if (platform == 'android') {
          expect(File('${cache.path}/12345678-1234-1234-1234-123456789012/original.jpg').existsSync(), true);
        }
      });
    }
  }
  test('Android legacy lost-data removes exactly recorded original and resized pair', () async {
    final sandbox = await Directory.systemTemp.createTemp('picker-legacy-');
    addTearDown(() => sandbox.delete(recursive: true));
    final owned = await Directory('${sandbox.path}/12345678-1234-1234-1234-123456789012').create();
    final original = File('${owned.path}/photo.jpg')..writeAsStringSync('original');
    final resized = File('${sandbox.path}/scaled_photo.jpg')..writeAsStringSync('resized');
    final sibling = File('${owned.path}/unrelated.jpg')..writeAsStringSync('unrelated');
    final unknown = File('${sandbox.path}/unrelated.jpg')..writeAsStringSync('unrelated');
    final gallery = File(
      '${sandbox.parent.path}/${sandbox.uri.pathSegments.where((s) => s.isNotEmpty).last}-gallery.jpg',
    )..writeAsStringSync('gallery');
    addTearDown(gallery.delete);
    final cleaner = PickerCopies(android: true, ios: false, cache: () async => sandbox, temporary: sandbox);
    await cleaner.trackLegacy([original.path, gallery.path, unknown.path]);
    await cleaner.release();
    expect(original.existsSync(), false);
    expect(resized.existsSync(), false);
    expect(sibling.existsSync(), true);
    expect(unknown.existsSync(), true);
    expect(gallery.existsSync(), true);
  });
  test('Android gallery channel keeps legacy ownership until cleanup completes and survives retry', () async {
    final root = await Directory.systemTemp.createTemp('picker-channel-');
    addTearDown(() => root.delete(recursive: true));
    final owned = await Directory('${root.path}/12345678-1234-1234-1234-123456789012').create();
    final original = File('${owned.path}/photo.jpg')..writeAsStringSync('original');
    final resized = File('${root.path}/scaled_photo.jpg')..writeAsStringSync('resized');
    final calls = <String>[];
    var metadata = [original.path];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(BackgroundGalleryPicker.channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'pick' => original.path,
        'recover' => null,
        'legacy' => metadata,
        'clearLegacy' => metadata = <String>[],
        _ => throw PlatformException(code: 'unexpected_method'),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(BackgroundGalleryPicker.channel, null));
    PickerCopies cleaner() => PickerCopies(
      android: true,
      ios: false,
      cache: () async => root,
      temporary: root,
      afterRelease: () async {
        expect(original.existsSync(), false);
        expect(resized.existsSync(), false);
        await BackgroundGalleryPicker.channel.invokeMethod<void>('clearLegacy');
      },
    );
    var copies = cleaner();
    var picker = BackgroundGalleryPicker(copies, android: true);
    expect((await picker.pickImage(source: ImageSource.gallery))!.path, original.path);
    expect((await picker.retrieveLostData()).files!.single.path, original.path);
    expect(metadata, [original.path]);
    // 模拟消费中进程终止，重新构造后仍能读取同一持久归属，不调用插件缩放路径。
    copies = cleaner();
    picker = BackgroundGalleryPicker(copies, android: true);
    expect((await picker.retrieveLostData()).files!.single.path, original.path);
    await copies.release();
    expect(metadata, isEmpty);
    expect(calls, ['pick', 'recover', 'legacy', 'recover', 'legacy', 'clearLegacy']);
  });
}
