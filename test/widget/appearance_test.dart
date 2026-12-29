import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/data/storage/appearance_store.dart';
import 'package:memoswish/data/storage/picker_copies.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/appearance/appearance_background.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/appearance/appearance_settings.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

class _FailingStore extends AppearanceStore {
  _FailingStore(super.prefs, super.directory);
  bool failSave = false;
  bool failAfterSave = false;
  bool failPartialWrite = false;
  File? partialTarget;
  @override
  Future<File?> file(String? name) async {
    final target = await super.file(name);
    if (failPartialWrite && target != null) {
      partialTarget = target;
      return _PartialFile(target);
    }
    return target;
  }

  Completer<void>? pendingCleared;
  @override
  Future<void> pending(String? scope) async {
    await super.pending(scope);
    if (scope == null) {
      final cleared = pendingCleared;
      pendingCleared = null;
      cleared?.complete();
    }
  }

  Completer<void>? writeReady;
  Completer<void>? releaseWrite;
  Completer<void>? saveReady;
  Completer<void>? releaseSave;
  @override
  Future<String> write(Uint8List bytes) async {
    final name = await super.write(bytes);
    writeReady?.complete();
    await releaseWrite?.future;
    return name;
  }

  @override
  Future<void> save(Map<String, dynamic> value) async {
    if (saveReady != null && value['background'] == 'image') {
      final ready = saveReady!;
      saveReady = null;
      ready.complete();
      await releaseSave!.future;
      throw const FileSystemException('Injected pending preference write failure');
    }
    if (failSave) throw const FileSystemException('Injected preference write failure');
    await super.save(value);
    if (failAfterSave) {
      failAfterSave = false;
      throw const FileSystemException('Injected failure after preference cache update');
    }
  }
}

class _PartialFile implements File {
  _PartialFile(this.target);
  final File target;
  @override
  Directory get parent => target.parent;
  @override
  Future<bool> exists() => target.exists();
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) => target.delete(recursive: recursive);
  @override
  Future<File> writeAsBytes(List<int> bytes, {FileMode mode = FileMode.write, bool flush = false}) async {
    await target.writeAsBytes(bytes.take(4).toList(), flush: flush);
    throw const FileSystemException('Injected failure after partial file creation');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Picker extends ImagePicker {
  Future<XFile?> Function() result = () async => null;
  int calls = 0;
  final started = Completer<void>();
  LostDataResponse lost = LostDataResponse.empty();
  bool lostFailure = false;
  Future<LostDataResponse> Function()? recovery;
  @override
  Future<LostDataResponse> retrieveLostData() async {
    if (recovery != null) return recovery!();
    if (lostFailure) throw const FileSystemException('Injected lost-data failure');
    return lost;
  }

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) {
    expectSync(source, ImageSource.gallery);
    expectSync(requestFullMetadata, false);
    expectSync(maxWidth, 2048);
    calls++;
    if (!started.isCompleted) started.complete();
    return result();
  }
}

class _BlockingCopies extends PickerCopies {
  _BlockingCopies(Directory directory)
    : super(android: false, ios: false, cache: () async => directory, temporary: directory);
  final entered = Completer<void>();
  final finish = Completer<void>();
  @override
  Future<void> cancel() async {}
  @override
  Future<void> release() async {
    if (!entered.isCompleted) entered.complete();
    await finish.future;
  }
}

class _Scope extends Notifier<AccountScope?> {
  @override
  AccountScope? build() => const AccountScope.demo();
  void set(AccountScope? value) => state = value;
}

final _scope = NotifierProvider<_Scope, AccountScope?>(_Scope.new);

void main() {
  late SharedPreferences prefs;
  late Directory directory;
  late _FailingStore store;
  late _Picker picker;
  late ProviderContainer container;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    directory = Directory.systemTemp.createTempSync('ui1-appearance-');
    store = _FailingStore(prefs, () async => directory);
    picker = _Picker();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        appearanceStoreProvider.overrideWithValue(store),
        galleryPickerProvider.overrideWithValue(picker),
        accountScopeProvider.overrideWith((ref) => ref.watch(_scope)),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  test('card text size survives appearance writes, account retirement and reload', () async {
    await store.save({'mode': 'dark', 'cardTextSize': 'unknown'});
    expect(container.read(appearanceProvider).cardTextSize, CardTextSize.standard);
    final controller = container.read(appearanceProvider.notifier);
    await Future.wait([
      controller.setCardTextSize(CardTextSize.larger),
      controller.select('rose'),
      controller.setMode(ThemeMode.light),
    ]);
    await controller.retire();
    await prefs.reload();
    expect(store.read()['cardTextSize'], 'larger');
    container.invalidate(appearanceProvider);
    final reloaded = container.read(appearanceProvider);
    expect(reloaded.cardTextSize, CardTextSize.larger);
    expect(reloaded.mode, ThemeMode.light);
    expect(reloaded.background, 'default');
  });

  Future<void> recover(AppearanceController controller) async {
    final cleared = Completer<void>();
    store.pendingCleared = cleared;
    await controller.initialize(recoverLostData: true);
    await cleared.future;
    await Future<void>.delayed(Duration.zero);
  }

  Widget controls({Brightness brightness = Brightness.light, String locale = 'en'}) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: buildMemoswishTheme(brightness: brightness),
      locale: Locale(locale),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const AppearanceBackground(
        child: Scaffold(
          body: SingleChildScrollView(child: Column(children: [ThemeModeTile(), BackgroundOptions()])),
        ),
      ),
    ),
  );

  Future<XFile> image({WidgetTester? tester, int width = 8, int height = 8}) async {
    Future<XFile> generate() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(Colors.pink, BlendMode.src);
      final picture = recorder.endRecording();
      final rendered = await picture.toImage(width, height);
      final bytes = await rendered.toByteData(format: ui.ImageByteFormat.png);
      rendered.dispose();
      picture.dispose();
      final file = File('${directory.path}/gallery-source.png');
      file.writeAsBytesSync(bytes!.buffer.asUint8List());
      return XFile(file.path);
    }

    return tester == null ? generate() : (await tester.runAsync(generate))!;
  }

  test('partial PNG write removes only new target and preserves committed A and unrelated files', () async {
    final controller = container.read(appearanceProvider.notifier);
    picker.result = image;
    await controller.pick();
    final previous = container.read(appearanceProvider).image!;
    final previousFile = (await store.file(previous))!;
    final previousBytes = await previousFile.readAsBytes();
    final saved = Map<String, dynamic>.from(store.read());
    final unrelated = File('${directory.path}/unrelated.txt')..writeAsStringSync('preserve');
    store.failPartialWrite = true;
    await expectLater(controller.pick(), throwsA(isA<FileSystemException>()));
    expect(store.partialTarget, isNotNull);
    expect(store.partialTarget!.path, isNot(previousFile.path));
    expect(await store.partialTarget!.exists(), isFalse);
    expect(await previousFile.readAsBytes(), previousBytes);
    expect(unrelated.readAsStringSync(), 'preserve');
    expect(container.read(appearanceProvider).image, previous);
    expect(store.read(), saved);
    expect(store.pendingScope, isNull);
  });

  for (final recovering in [false, true]) {
    test('new pick supersedes lingering operation and rejects late result recovering=$recovering', () async {
      final controller = container.read(appearanceProvider.notifier);
      final first = Completer<XFile?>();
      final lost = Completer<LostDataResponse>();
      picker.result = () => first.future;
      picker.recovery = () => lost.future;
      await store.pending(const AccountScope.demo().encoding);
      final old = recovering ? controller.initialize(recoverLostData: true) : controller.pick();
      if (recovering) {
        await old;
      } else {
        await picker.started.future;
      }
      final replacement = await image();
      final nextResult = Completer<XFile?>();
      final nextStarted = Completer<void>();
      picker.result = () {
        nextStarted.complete();
        return nextResult.future;
      };
      final next = controller.pick();
      await nextStarted.future;
      final stale = await image();
      if (recovering) {
        lost.complete(LostDataResponse(files: [stale]));
      } else {
        first.complete(stale);
        await old;
      }
      await Future<void>.delayed(Duration.zero);
      expect(store.pendingScope, const AccountScope.demo().encoding);
      nextResult.complete(replacement);
      await next;
      final committed = container.read(appearanceProvider).image!;
      expect(container.read(appearanceProvider).image, committed);
      expect((await store.file(committed))!.existsSync(), isTrue);
      expect(store.read()['image'], committed);
      expect(store.pendingScope, isNull);
    });
  }

  testWidgets('app defaults to system, follows live brightness, overrides immediately and restores device mode', (
    tester,
  ) async {
    directory.deleteSync();
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
      reduceMotion: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MemoswishApp()));
    await tester.pumpAndSettle();
    Brightness current() => Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
    expect(current(), Brightness.light);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeAnimationDuration, Duration.zero);
    expect(container.read(appearanceProvider).mode, ThemeMode.system);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(current(), Brightness.dark);
    await container.read(appearanceProvider.notifier).setMode(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(current(), Brightness.light);
    await container.read(appearanceProvider.notifier).setMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(current(), Brightness.dark);
    expect(store.read()['mode'], 'dark');
    container.invalidate(appearanceProvider);
    expect(container.read(appearanceProvider).mode, ThemeMode.dark);
    await container.read(appearanceProvider.notifier).setMode(ThemeMode.system);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(current(), Brightness.light);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('localized controls select preset and reset with accessible labels', (tester) async {
    directory.deleteSync();
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(controls());
    await tester.runAsync(() => tester.tap(find.byKey(const ValueKey('background-ocean'))));
    await tester.pumpAndSettle();
    expect(container.read(appearanceProvider).background, 'ocean');
    expect(store.read()['background'], 'ocean');
    expect(tester.getSemantics(find.text('Ocean')), isSemantics(label: 'Ocean', isSelected: true, isButton: true));
    await tester.runAsync(() => tester.tap(find.byKey(const ValueKey('background-default'))));
    await tester.pumpAndSettle();
    expect(container.read(appearanceProvider).background, 'default');
    await tester.pumpWidget(controls(locale: 'zh'));
    await tester.pumpAndSettle();
    expect(find.text('跟随系统'), findsOneWidget);
    expect(find.text('用自己的照片'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('gallery copy survives reload, supports dim/blur and reset deletes only private copies', (tester) async {
    final original = await image(tester: tester);
    picker.result = () async => original;
    await tester.pumpWidget(controls());
    await tester.runAsync(() => container.read(appearanceProvider.notifier).pick());
    final selected = container.read(appearanceProvider);
    expect(selected.background, 'image');
    expect(selected.image, isNot(contains('gallery-source')));
    expect((await store.file(selected.image))!.existsSync(), true);
    await tester.runAsync(() => container.read(appearanceProvider.notifier).adjust(dim: 0.7, blur: 8));
    container.invalidate(appearanceProvider);
    expect(container.read(appearanceProvider).dim, 0.7);
    expect(container.read(appearanceProvider).blur, 8);
    expect(container.read(appearanceProvider).image, selected.image);
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('background-dim')), findsOneWidget);
    expect(find.byKey(const ValueKey('background-blur')), findsOneWidget);
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(tester.widget<ColoredBox>(find.byKey(const ValueKey('background-dimming'))).color.a, closeTo(0.7, 0.001));
    await tester.runAsync(() => container.read(appearanceProvider.notifier).select('default'));
    expect((await store.file(selected.image))!.existsSync(), false);
    expect(File(original.path).existsSync(), true);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final event in ['reset', 'retire', 'switch']) {
    test('late gallery result after $event cannot resurrect private image', () async {
      final original = await image();
      final pending = Completer<XFile?>();
      picker.result = () => pending.future;
      final controller = container.read(appearanceProvider.notifier);
      await (() async {
        final picking = controller.pick();
        await picker.started.future;
        expectSync(picker.calls, 1);
        if (event == 'reset') await controller.select('default');
        if (event == 'retire') await container.read(sessionResourcesProvider).retire();
        if (event == 'switch') {
          container
              .read(_scope.notifier)
              .set(AccountScope(server: 'https://other.test', tenantId: 'tenant', userId: 'user'));
          await container.pump();
        }
        pending.complete(original);
        await picking;
      })();
      expect(container.read(appearanceProvider).background, 'default');
      expect(container.read(appearanceProvider).image, isNull);
      expect(directory.listSync().where((f) => f.path.endsWith('.png')).length, 1);
      expect(store.pendingScope, isNull);
    });
  }

  for (final event in ['reset', 'retire']) {
    for (final replacementPending in [false, true]) {
      test('late iOS copy after completed $event cleans A and preserves B pending=$replacementPending', () async {
        final cache = await Directory('${directory.path}/cache').create();
        final temporary = await Directory('${directory.path}/tmp').create();
        final copies = PickerCopies(android: false, ios: true, cache: () async => cache, temporary: temporary);
        container.dispose();
        container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            appearanceStoreProvider.overrideWithValue(store),
            galleryPickerProvider.overrideWithValue(picker),
            pickerCopiesProvider.overrideWithValue(copies),
            accountScopeProvider.overrideWith((ref) => ref.watch(_scope)),
          ],
        );
        final original = await image();
        final unrelated = File('${temporary.path}/unrelated')..writeAsStringSync('preserve');
        final late = File('${temporary.path}/image_picker_A.png');
        final responseA = Completer<XFile?>();
        picker.result = () => responseA.future;
        final controller = container.read(appearanceProvider.notifier);
        final pickingA = controller.pick();
        await picker.started.future;
        if (event == 'reset') {
          await controller.select('default');
        } else {
          await container.read(sessionResourcesProvider).retire();
        }
        expect(store.pendingScope, isNull);
        expect(late.existsSync(), isFalse);
        expect(container.read(appearanceProvider).image, isNull);

        final responseB = Completer<XFile?>();
        final startedB = Completer<void>();
        final replacement = File('${temporary.path}/image_picker_B.png');
        picker.result = () async {
          await File(original.path).copy(replacement.path);
          startedB.complete();
          return responseB.future;
        };
        final pickingB = controller.pick();
        await startedB.future;
        if (!replacementPending) {
          responseB.complete(XFile(replacement.path));
          await pickingB;
        }
        final savedB = Map<String, dynamic>.from(store.read());
        final nameB = container.read(appearanceProvider).image;
        final bytesB = nameB == null ? await replacement.readAsBytes() : await (await store.file(nameB))!.readAsBytes();
        // 屏障先确认重置或退役完成，再模拟插件创建并返回旧操作副本。
        await File(original.path).copy(late.path);
        responseA.complete(XFile(late.path));
        await pickingA;
        expect(late.existsSync(), isFalse);
        expect(store.read(), savedB);
        expect(container.read(appearanceProvider).image, nameB);
        expect(store.pendingScope, replacementPending ? const AccountScope.demo().encoding : isNull);
        if (replacementPending) {
          expect(await replacement.readAsBytes(), bytesB);
          responseB.complete(XFile(replacement.path));
          await pickingB;
        } else {
          expect(await (await store.file(nameB))!.readAsBytes(), bytesB);
        }
        expect(container.read(appearanceProvider).background, 'image');
        expect(store.pendingScope, isNull);
        expect(unrelated.readAsStringSync(), 'preserve');
        expect(File(original.path).existsSync(), isTrue);
      });
    }
  }

  test('profile retirement deletes committed image while retaining device theme', () async {
    final original = await image();
    picker.result = () async => original;
    final controller = container.read(appearanceProvider.notifier);
    await controller.setMode(ThemeMode.dark);
    await Future.sync(controller.pick);
    final name = container.read(appearanceProvider).image;
    expect(name, isNotNull);
    await Future.sync(() => container.read(sessionResourcesProvider).retire());
    expect((await store.file(name))!.existsSync(), false);
    expect(container.read(appearanceProvider).mode, ThemeMode.dark);
    expect(store.read()['image'], isNull);
  });

  test('cancel and invalid image preserve selection and clear picker ownership', () async {
    final controller = container.read(appearanceProvider.notifier);
    await Future.sync(() => controller.select('rose'));
    await Future.sync(controller.pick);
    expect(container.read(appearanceProvider).background, 'rose');
    final broken = File('${directory.path}/broken')..writeAsStringSync('invalid');
    picker.result = () async => XFile(broken.path);
    await Future.sync(() => expectLater(controller.pick(), throwsA(isA<Exception>())));
    expect(container.read(appearanceProvider).background, 'rose');
    expect(store.pendingScope, isNull);
  });

  for (final owned in [true, false]) {
    test('Android lost picker result checks persisted scope ownership=$owned', () async {
      final original = await image();
      final controller = container.read(appearanceProvider.notifier);
      await store.pending(owned ? const AccountScope.demo().encoding : 'another-profile');
      picker.lost = LostDataResponse(files: [original]);
      await recover(controller);
      expect(container.read(appearanceProvider).background, owned ? 'image' : 'default');
      expect(store.pendingScope, isNull);
    });
  }

  test('missing image and malformed recovered image return to default and remove pending ownership', () async {
    final controller = container.read(appearanceProvider.notifier);
    final broken = File('${directory.path}/invalid.png')..writeAsStringSync('invalid');
    picker.lost = LostDataResponse(files: [XFile(broken.path)]);
    await store.pending(const AccountScope.demo().encoding);
    await recover(controller);
    expect(container.read(appearanceProvider).background, 'default');
    expect(store.pendingScope, isNull);
    await store.save({
      'mode': 'dark',
      'scope': const AccountScope.demo().encoding,
      'background': 'image',
      'image': '12345678-1234-1234-1234-123456789012.png',
    });
    container.invalidate(appearanceProvider);
    await Future.sync(() => container.read(appearanceProvider.notifier).initialize(recoverLostData: false));
    expect(container.read(appearanceProvider).background, 'default');
    expect(container.read(appearanceProvider).mode, ThemeMode.dark);
  });

  for (final failure in ['malformed', 'pixel-budget', 'preference-save', 'preference-cache-failure']) {
    test('rejected recovered B preserves committed A and later startup and picking: $failure', () async {
      final original = await image();
      picker.result = () async => original;
      await container.read(appearanceProvider.notifier).pick();
      final previous = container.read(appearanceProvider).image;
      final committed = store.read();
      final cache = await Directory('${directory.path}/native-cache').create();
      final owned = await Directory('${cache.path}/learntok-background-picker').create();
      final replacement = File('${owned.path}/original');
      if (failure == 'malformed') {
        replacement.writeAsStringSync('invalid image');
      } else {
        final source = failure == 'pixel-budget' ? await image(width: 4097, height: 4096) : original;
        await File(source.path).copy(replacement.path);
      }
      await store.pending(const AccountScope.demo().encoding);
      container.dispose();
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          appearanceStoreProvider.overrideWithValue(store),
          galleryPickerProvider.overrideWithValue(picker),
          pickerCopiesProvider.overrideWithValue(
            PickerCopies(android: true, ios: false, cache: () async => cache, temporary: cache),
          ),
          accountScopeProvider.overrideWith((ref) => ref.watch(_scope)),
        ],
      );
      picker.lost = LostDataResponse(files: [XFile(replacement.path)]);
      store.failSave = failure == 'preference-save';
      store.failAfterSave = failure == 'preference-cache-failure';
      await recover(container.read(appearanceProvider.notifier));
      expect(container.read(appearanceProvider).image, previous);
      expect(container.read(appearanceProvider).background, 'image');
      expect(store.read(), committed);
      expect((await store.file(previous))!.existsSync(), true);
      expect(replacement.existsSync(), false);
      expect(store.pendingScope, isNull);
      final savedImages = directory.listSync().whereType<File>().where(
        (file) => RegExp(r'^[a-f0-9-]{36}\.png$').hasMatch(file.uri.pathSegments.last),
      );
      expect(savedImages.map((file) => file.uri.pathSegments.last), [previous]);
      store.failSave = false;
      container.invalidate(appearanceProvider);
      final restarted = container.read(appearanceProvider.notifier);
      await restarted.initialize(recoverLostData: false);
      expect(container.read(appearanceProvider).image, previous);
      expect(store.read(), committed);
      final later = await image();
      picker.result = () async => later;
      await restarted.pick();
      expect(container.read(appearanceProvider).background, 'image');
      expect(container.read(appearanceProvider).image, isNot(previous));
      expect(store.pendingScope, isNull);
    });
  }

  for (final retiring in [false, true]) {
    test('asynchronous recovered result respects reset and account retirement retiring=$retiring', () async {
      final original = await image();
      picker.result = () async => original;
      final controller = container.read(appearanceProvider.notifier);
      await controller.pick();
      await store.pending(const AccountScope.demo().encoding);
      final response = Completer<LostDataResponse>();
      picker.recovery = () => response.future;
      await controller.initialize(recoverLostData: true);
      if (retiring) {
        await container.read(sessionResourcesProvider).retire();
        container.read(_scope.notifier).set(null);
      } else {
        await controller.select('forest');
      }
      response.complete(LostDataResponse(files: [original]));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(appearanceProvider).background, retiring ? 'default' : 'forest');
      expect(container.read(appearanceProvider).image, isNull);
      expect(store.read()['image'], isNull);
      expect(store.pendingScope, isNull);
    });
  }

  test('retirement drains after provider disposal without accessing disposed state', () async {
    final original = await image();
    picker.result = () async => original;
    final controller = container.read(appearanceProvider.notifier);
    await Future.sync(controller.pick);
    final name = container.read(appearanceProvider).image;
    await Future.sync(() async {
      final draining = container.read(sessionResourcesProvider).retire();
      container.dispose();
      await draining;
    });
    expect((await store.file(name))!.existsSync(), false);
    expect(store.read()['image'], isNull);
  });

  test('failed image persistence rolls back and failed reset still erases private files', () async {
    final original = await image();
    picker.result = () async => original;
    final controller = container.read(appearanceProvider.notifier);
    store.failSave = true;
    await Future.sync(() => expectLater(controller.pick(), throwsA(isA<FileSystemException>())));
    expect(container.read(appearanceProvider).background, 'default');
    expect(directory.listSync().length, 1);
    store.failSave = false;
    await Future.sync(controller.pick);
    final name = container.read(appearanceProvider).image;
    store.failSave = true;
    await Future.sync(() => expectLater(controller.select('default'), throwsA(isA<FileSystemException>())));
    expect((await store.file(name))!.existsSync(), false);
    expect(File(original.path).existsSync(), true);
  });

  test('theme and slider edits during image copy preserve both committed preferences', () async {
    final original = await image();
    picker.result = () async => original;
    final controller = container.read(appearanceProvider.notifier);
    store.writeReady = Completer<void>();
    store.releaseWrite = Completer<void>();
    await Future.sync(() async {
      final picking = controller.pick();
      await store.writeReady!.future;
      final theme = controller.setMode(ThemeMode.light);
      final sliders = controller.adjust(dim: 0.6, blur: 7);
      store.releaseWrite!.complete();
      await Future.wait([picking, theme, sliders]);
    });
    container.invalidate(appearanceProvider);
    final restored = container.read(appearanceProvider);
    expect(restored.background, 'image');
    expect(restored.mode, ThemeMode.light);
    expect(restored.dim, 0.6);
    expect(restored.blur, 7);
    expect((await store.file(restored.image))!.existsSync(), true);
  });

  test('portrait and landscape copies cap both dimensions while preserving aspect ratio', () async {
    final controller = container.read(appearanceProvider.notifier);
    for (final size in [const Size(8, 4096), const Size(4096, 8)]) {
      final original = await image(width: size.width.toInt(), height: size.height.toInt());
      picker.result = () async => original;
      await controller.pick();
      final copied = (await store.file(container.read(appearanceProvider).image))!;
      final buffer = await ui.ImmutableBuffer.fromFilePath(copied.path);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      expect(descriptor.width, (size.width / 2).round());
      expect(descriptor.height, (size.height / 2).round());
      descriptor.dispose();
      buffer.dispose();
    }
  });

  test('initial session restoration retains its owned image until scope is available', () async {
    final original = await image();
    picker.result = () async => original;
    await container.read(appearanceProvider.notifier).pick();
    final name = container.read(appearanceProvider).image;
    container.dispose();
    final restored = Completer<void>();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        appearanceStoreProvider.overrideWithValue(store),
        galleryPickerProvider.overrideWithValue(picker),
        accountScopeProvider.overrideWith((ref) => ref.watch(_scope)),
        sessionRestorationProvider.overrideWith((ref) async {
          await restored.future;
          ref.read(_scope.notifier).set(const AccountScope.demo());
        }),
      ],
    );
    container.read(_scope.notifier).set(null);
    final initializing = container.read(appearanceInitializationProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(appearanceProvider).background, 'default');
    expect((await store.file(name))!.existsSync(), true);
    restored.complete();
    await initializing;
    expect(container.read(appearanceProvider).background, 'image');
    expect(container.read(appearanceProvider).image, name);
    expect((await store.file(name))!.existsSync(), true);
  });

  for (final terminal in ['never', 'completed', 'cancelled', 'failed', 'interrupted']) {
    test('Android recovery never gates app startup and retains A: $terminal', () async {
      late String? previous;
      late XFile original;
      late Future<void> initializing;
      final recovery = Completer<String?>();
      final entered = Completer<void>();
      final calls = <String>[];
      original = await image();
      picker.result = () async => original;
      await container.read(appearanceProvider.notifier).pick();
      previous = container.read(appearanceProvider).image;
      await store.pending(const AccountScope.demo().encoding);
      container.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        BackgroundGalleryPicker.channel,
        (call) async {
          calls.add(call.method);
          if (call.method == 'recover') {
            entered.complete();
            return recovery.future;
          }
          if (call.method == 'legacy') return <String>[];
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          BackgroundGalleryPicker.channel,
          null,
        );
      });
      final cache = Directory('${directory.path}/native-cache');
      final copies = PickerCopies(
        android: true,
        ios: false,
        cache: () async => cache,
        temporary: cache,
        afterRelease: () => BackgroundGalleryPicker.channel.invokeMethod<void>('clearLegacy'),
      );
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          appearanceStoreProvider.overrideWithValue(store),
          galleryPickerProvider.overrideWithValue(BackgroundGalleryPicker(copies, android: true)),
          pickerCopiesProvider.overrideWithValue(copies),
          accountScopeProvider.overrideWith((ref) => ref.watch(_scope)),
          sessionRestorationProvider.overrideWith((ref) async {}),
          // Linux 测试宿主显式进入 Android 恢复分支，核验启动门使用的 Future。
          appearanceInitializationProvider.overrideWith((ref) async {
            await ref.watch(sessionRestorationProvider.future);
            await ref.read(appearanceProvider.notifier).initialize(recoverLostData: true);
          }),
        ],
      );
      final cleared = Completer<void>();
      store.pendingCleared = cleared;
      initializing = container.read(appearanceInitializationProvider.future);
      await entered.future;
      await Future<void>.delayed(Duration.zero);
      expect(container.read(appearanceInitializationProvider).hasValue, true);
      expect(container.read(appearanceProvider).image, previous);
      expect(store.read()['image'], previous);
      expect((await store.file(previous))!.existsSync(), true);
      if (terminal == 'never') return;
      recovery.complete(terminal == 'completed' ? original.path : null);
      await initializing;
      await cleared.future;
      await Future<void>.delayed(Duration.zero);
      expect(store.pendingScope, isNull);
      expect(container.read(appearanceProvider).background, 'image');
      expect(container.read(appearanceProvider).image, terminal == 'completed' ? isNot(previous) : previous);
      expect((await store.file(container.read(appearanceProvider).image))!.existsSync(), true);
      await container.read(appearanceProvider.notifier).pick();
      expect(container.read(appearanceInitializationProvider).hasValue, true);
      expect(calls, contains('clearLegacy'));
      expect(calls, contains('pick'));
    });
  }

  for (final startup in [false, true]) {
    test('production same-scope renewal preserves saved background and pending picker startup=$startup', () async {
      final original = await image();
      picker.result = () async => original;
      await container.read(appearanceProvider.notifier).pick();
      final name = container.read(appearanceProvider).image;
      container.dispose();
      final clock = FakeClock();
      final saved = opaque(clock, workspace: true, expired: startup);
      final scope = AccountScope.fromSession(saved).encoding;
      await store.save({...store.read(), 'scope': scope});
      await store.pending(scope);
      final entered = Completer<void>();
      final release = Completer<void>();
      final network = SessionNetwork()
        ..rotate = (token) async {
          if (!entered.isCompleted) entered.complete();
          await release.future;
          return credential(
            token.contains('workspace') ? 'new-workspace' : 'new-root',
            tenant: token.contains('workspace') ? 'one' : null,
          );
        };
      final sessions = MemorySessionStore(session: saved);
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(clock),
          sessionStoreProvider.overrideWithValue(sessions),
          apiFactoryProvider.overrideWithValue(
            (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
                SessionApi(network, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
          ),
          appearanceStoreProvider.overrideWithValue(store),
          galleryPickerProvider.overrideWithValue(picker),
        ],
      );
      // 保留真实恢复入口及凭据屏障，模拟应用在恢复前已订阅外观。
      container.read(appearanceProvider);
      if (!startup) await container.read(appearanceInitializationProvider.future);
      final renewal = startup
          ? container.read(appearanceInitializationProvider.future)
          : container.read(sessionProvider.notifier).refreshSession();
      await entered.future;
      expect(container.read(sessionProvider), isNull);
      expect(container.read(apiProvider), isNull);
      expect(store.pendingScope, scope);
      expect(store.read()['image'], name);
      expect((await store.file(name))!.existsSync(), true);
      release.complete();
      await renewal;
      expect(container.read(appearanceProvider).image, name);
      expect(store.read()['image'], name);
      expect(store.pendingScope, scope);
      expect((await store.file(name))!.existsSync(), true);
      expect(sessions.session!.rotationPending, false);
      expect(container.read(accountScopeProvider)!.encoding, scope);
      expect(network.rotations, startup ? ['refresh-workspace-a', 'refresh-root-a'] : ['refresh-workspace-a']);
      String? finalName;
      if (startup) {
        picker.lost = LostDataResponse(files: [original]);
        await recover(container.read(appearanceProvider.notifier));
        finalName = container.read(appearanceProvider).image;
        expect(finalName, isNotNull);
        expect(store.pendingScope, isNull);
      } else {
        final pickerReady = Completer<void>();
        final choice = Completer<XFile?>();
        picker.result = () {
          pickerReady.complete();
          return choice.future;
        };
        final picking = container.read(appearanceProvider.notifier).pick();
        await pickerReady.future;
        final rotating = Completer<void>();
        final finishRotation = Completer<void>();
        network.rotate = (_) async {
          rotating.complete();
          await finishRotation.future;
          return credential('third-workspace', tenant: 'one');
        };
        final renewing = container.read(sessionProvider.notifier).refreshSession();
        await rotating.future;
        choice.complete(original);
        await picking;
        finalName = container.read(appearanceProvider).image;
        expect(finalName, isNotNull);
        expect(store.read()['image'], finalName);
        finishRotation.complete();
        await renewing;
        expect(container.read(appearanceProvider).image, finalName);
      }
      await container.read(sessionProvider.notifier).logout();
      expect(container.read(appearanceProvider).image, isNull);
      expect(store.read()['image'], isNull);
      expect(store.pendingScope, isNull);
      expect((await store.file(name))!.existsSync(), false);
      expect((await store.file(finalName))!.existsSync(), false);
    });
  }

  for (final retirement in [false, true]) {
    testWidgets('failed image B save after reset or retirement stays cleared retirement=$retirement', (tester) async {
      final original = await image(tester: tester);
      picker.result = () async => original;
      final controller = container.read(appearanceProvider.notifier);
      await tester.runAsync(controller.pick);
      await tester.pumpWidget(controls());
      await tester.runAsync(() async {
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      final oldName = container.read(appearanceProvider).image;
      final oldFile = (await store.file(oldName))!;
      final cacheKey = await ResizeImage(FileImage(oldFile), width: 2048).obtainKey(ImageConfiguration.empty);
      expect(find.byType(Image), findsOneWidget);
      await tester.runAsync(() async {
        store.saveReady = Completer<void>();
        final entered = store.saveReady!;
        store.releaseSave = Completer<void>();
        final picking = controller.pick();
        final failure = expectLater(picking, throwsA(isA<FileSystemException>()));
        await entered.future;
        final clearing = retirement ? container.read(sessionResourcesProvider).retire() : controller.select('default');
        store.releaseSave!.complete();
        await failure;
        await clearing;
      });
      await tester.pumpAndSettle();
      expect(container.read(appearanceProvider).image, isNull);
      expect(container.read(appearanceProvider).background, 'default');
      expect(store.read()['image'], isNull);
      expect(store.read()['background'], 'default');
      expect(store.pendingScope, isNull);
      expect(directory.listSync().where((file) => RegExp(r'[a-f0-9-]{36}\.png$').hasMatch(file.path)), isEmpty);
      expect(find.byType(Image), findsNothing);
      expect(PaintingBinding.instance.imageCache.statusForKey(cacheKey).tracked, false);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final platform in ['ios', 'android']) {
    for (final outcome in ['success', 'cancel', 'failure', 'lost-data', 'lost-failure', 'invalid']) {
      test('controller releases $platform copies after $outcome', () async {
        final original = await image();
        final cache = await Directory('${directory.path}/cache').create();
        final temporary = await Directory('${directory.path}/tmp').create();
        final owned = platform == 'android'
            ? await Directory('${cache.path}/learntok-background-picker').create()
            : temporary;
        final returned = await File(original.path)
            .copy('${owned.path}/${platform == 'ios' ? 'image_picker_result.png' : 'original'}');
        final companion = File(
          '${owned.path}/${platform == 'ios' ? 'image_picker_companion.png' : 'scaled_original.png'}',
        )..writeAsStringSync('private companion');
        final unrelated = File('${cache.path}/unrelated')..writeAsStringSync('preserve');
        container.dispose();
        container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            appearanceStoreProvider.overrideWithValue(store),
            galleryPickerProvider.overrideWithValue(picker),
            accountScopeProvider.overrideWith((ref) => ref.watch(_scope)),
            pickerCopiesProvider.overrideWithValue(
              PickerCopies(
                android: platform == 'android',
                ios: platform == 'ios',
                cache: () async => cache,
                temporary: temporary,
              ),
            ),
          ],
        );
        final controller = container.read(appearanceProvider.notifier);
        picker.result = () async {
          if (outcome == 'failure') throw const FileSystemException('Injected picker failure');
          if (outcome == 'cancel') return null;
          if (outcome == 'success') await File(original.path).copy(returned.path);
          if (outcome == 'invalid') returned.writeAsStringSync('invalid image');
          return XFile(returned.path);
        };
        if (outcome == 'lost-data' || outcome == 'lost-failure') {
          picker.lostFailure = outcome == 'lost-failure';
          await store.pending(const AccountScope.demo().encoding);
          picker.lost = LostDataResponse(files: [XFile(returned.path)]);
          await recover(controller);
        } else if (outcome == 'failure' || outcome == 'invalid') {
          await expectLater(controller.pick(), throwsA(isA<Exception>()));
        } else {
          await controller.pick();
        }
        expect(returned.existsSync(), false);
        expect(companion.existsSync(), false);
        expect(File(original.path).existsSync(), true);
        expect(unrelated.readAsStringSync(), 'preserve');
        expect(store.pendingScope, isNull);
        expect(
          container.read(appearanceProvider).background,
          outcome == 'success' || outcome == 'lost-data' ? 'image' : 'default',
        );
      });
    }
  }

  for (final recovering in [false, true]) {
    test('picker admission stays closed until cleanup finishes recovering=$recovering', () async {
      final copies = _BlockingCopies(directory);
      container.dispose();
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          appearanceStoreProvider.overrideWithValue(store),
          galleryPickerProvider.overrideWithValue(picker),
          pickerCopiesProvider.overrideWithValue(copies),
          accountScopeProvider.overrideWith((ref) => ref.watch(_scope)),
        ],
      );
      final controller = container.read(appearanceProvider.notifier);
      final operation = recovering ? controller.initialize(recoverLostData: true) : controller.pick();
      await copies.entered.future;
      final calls = picker.calls;
      await controller.pick();
      expect(picker.calls, calls);
      final cleared = Completer<void>();
      store.pendingCleared = cleared;
      copies.finish.complete();
      await operation;
      await cleared.future;
      await Future<void>.delayed(Duration.zero);
      await controller.pick();
      expect(picker.calls, calls + 1);
      expect(store.pendingScope, isNull);
    });
  }

  test('corrupt preferences, path traversal and unowned metadata fail closed', () async {
    await store.save({
      'mode': 'future',
      'scope': 'different',
      'background': 'image',
      'image': '../../outside',
      'dim': 100,
      'blur': -1,
    });
    expect(container.read(appearanceProvider).mode, ThemeMode.system);
    expect(container.read(appearanceProvider).background, 'default');
    expect(container.read(appearanceProvider).image, isNull);
    expect(container.read(appearanceProvider).dim, 0.8);
    expect(container.read(appearanceProvider).blur, 0);
    expect(await store.file('../../outside'), isNull);
    expect(await store.file('/etc/passwd'), isNull);
    expect(() => container.read(appearanceProvider.notifier).select('untrusted'), throwsArgumentError);
  });

  for (final brightness in Brightness.values) {
    testWidgets('AA text/control contrast on every desk and over extreme images in $brightness', (tester) async {
      final scheme = buildMemoswishTheme(brightness: brightness).colorScheme;
      for (final desk in ['default', ...deskTones.keys]) {
        final colors = buildMemoswishTheme(brightness: brightness, desk: desk).colorScheme;
        expect(colors.surfaceDim, deskColor(desk, brightness));
        for (final paper in [colors.surfaceDim, colors.surfaceContainerHigh, colors.surfaceContainerLowest]) {
          for (final text in [colors.onSurface, colors.onSurfaceVariant]) {
            expect(contrastRatio(text, paper), greaterThanOrEqualTo(4.5), reason: '$desk: $text on $paper');
          }
        }
        final edge = brightness == Brightness.light ? colors.onSurface : colors.outline;
        expect(contrastRatio(edge, colors.surfaceDim), greaterThanOrEqualTo(3), reason: '$desk: card edge');
      }
      final onImage = buildMemoswishTheme(brightness: brightness, desk: 'image').colorScheme;
      final veil = brightness == Brightness.light ? imageDeskLight : imageDeskDark;
      for (final image in [Colors.white, Colors.black, Colors.red, Colors.cyan]) {
        final desk = Color.alphaBlend(onImage.surfaceDim.withValues(alpha: veil), image);
        for (final text in [onImage.onSurface, onImage.onSurfaceVariant]) {
          expect(contrastRatio(text, desk), greaterThanOrEqualTo(4.5), reason: '$text on $desk');
        }
      }
      for (final text in [scheme.primary, scheme.secondary, scheme.tertiary]) {
        expect(contrastRatio(text, scheme.surface), greaterThanOrEqualTo(4.5), reason: '$text on a card');
      }
      for (final accent in [Colors.white, Colors.black, Colors.yellow, Colors.transparent]) {
        expect(contrastRatio(readableAccent(accent, scheme.surface), scheme.surface), greaterThanOrEqualTo(4.5));
      }
      for (final pair in [
        (scheme.primary, scheme.onPrimary),
        (scheme.secondary, scheme.onSecondary),
        (scheme.error, scheme.onError),
        (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
      ]) {
        expect(contrastRatio(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
      expect(contrastRatio(scheme.outline, scheme.surface), greaterThanOrEqualTo(3));
    });
  }
}
