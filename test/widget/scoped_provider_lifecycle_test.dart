import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/cache/asset_disk_cache.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/provider_lifecycle.dart';
import '../support/session_fakes.dart';

class PausedScanDirectory implements Directory {
  PausedScanDirectory(this.delegate, this.entered, this.release);

  final Directory delegate;
  final Completer<void> entered;
  final Completer<void> release;

  @override
  String get path => delegate.path;

  @override
  Future<bool> exists() => delegate.exists();

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) => delegate.delete(recursive: recursive);

  @override
  Future<Directory> create({bool recursive = false}) async {
    entered.complete();
    await release.future;
    return delegate.create(recursive: recursive);
  }

  @override
  Stream<FileSystemEntity> list({bool recursive = false, bool followLinks = true}) async* {
    entered.complete();
    await release.future;
    yield* delegate.list(recursive: recursive, followLinks: followLinks);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final existing in [false, true]) {
    for (final erase in [false, true]) {
      test('cache cleanup drains a paused scan existing=$existing erase=$erase', () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final root = await Directory.systemTemp.createTemp('ltk-provider-lifecycle-');
        addTearDown(() async {
          if (await root.exists()) await root.delete(recursive: true);
        });
        final clock = FakeClock();
        final entered = Completer<void>();
        final release = Completer<void>();
        final parentZone = Zone.current;
        await IOOverrides.runZoned(
          () async {
            final container = ProviderContainer(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                sessionStoreProvider.overrideWithValue(MemorySessionStore(session: opaque(clock, workspace: true))),
                assetCacheDirectoryProvider.overrideWithValue(root),
                clockProvider.overrideWithValue(clock),
              ],
            );
            final cache = container.read(assetRepositoryProvider) as AssetDiskCache;
            final initializing = cache.init();
            await entered.future;
            var deleted = false;
            final draining = erase ? cache.erase().whenComplete(container.dispose) : disposeSessionContainer(container);
            final cleanup = draining.then((_) {
              root.deleteSync(recursive: true);
              deleted = true;
            });
            // 冲刷微任务，扫描保持在显式屏障上，无需依赖机器负载。
            await Future.any([cleanup, Future<void>.value()]);
            try {
              expect(deleted, false);
              expect(await root.exists(), true);
            } finally {
              release.complete();
              await initializing;
              await cleanup;
            }
            expect(await root.exists(), false);
          },
          createDirectory: (path) {
            final directory = parentZone.run(() => Directory(path));
            if (!path.startsWith('${root.path}/scoped-v2/')) return directory;
            if (existing) directory.createSync(recursive: true);
            return PausedScanDirectory(directory, entered, release);
          },
        );
      });
    }
  }
}
