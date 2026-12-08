import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/logging.dart';
import '../../data/storage/appearance_store.dart';
import '../../data/storage/picker_copies.dart';
import '../../domain/domain.dart';
import '../providers.dart';

ThemeMode storedThemeMode(AppearanceStore store) {
  final name = store.read()['mode'];
  return ThemeMode.values.where((mode) => mode.name == name).firstOrNull ?? ThemeMode.system;
}

Future<void> syncAndroidLaunchTheme(ThemeMode mode) async {
  if (!Platform.isAndroid) return;
  try {
    await const MethodChannel('com.memoswish.app/appearance').invokeMethod<void>('themeMode', mode.name);
  } on MissingPluginException {
    // 保留没有实现本机外观通道的独立宿主。
  } on PlatformException {
    const Logger('appearance').warning('Could not synchronize Android launch theme');
  }
}

final appearanceStoreProvider = Provider<AppearanceStore>((ref) {
  return AppearanceStore(ref.watch(sharedPreferencesProvider), () async {
    final root = Platform.isIOS ? await getApplicationCacheDirectory() : await getApplicationSupportDirectory();
    return Directory('${root.path}/learntok-community-backgrounds');
  });
});
final appearanceInitializationProvider = FutureProvider<void>((ref) async {
  try {
    await ref.watch(sessionRestorationProvider.future);
  } catch (_) {
    // 会话恢复错误由原有入口呈现，背景仍清理失效归属。
  }
  if (ref.mounted) await ref.read(appearanceProvider.notifier).initialize();
});

final galleryPickerProvider = Provider<ImagePicker>((ref) => BackgroundGalleryPicker(ref.watch(pickerCopiesProvider)));
final pickerCopiesProvider = Provider<PickerCopies>((ref) => PickerCopies.platform());
final appearanceProvider = NotifierProvider<AppearanceController, AppearanceState>(AppearanceController.new);

enum CardTextSize {
  smaller(0.9),
  standard(1),
  larger(1.15);

  const CardTextSize(this.multiplier);

  final double multiplier;
}

class AppearanceState {
  const AppearanceState({
    this.mode = ThemeMode.system,
    this.background = 'default',
    this.image,
    this.dim = 0.2,
    this.blur = 0,
    this.cardTextSize = CardTextSize.standard,
  });
  final ThemeMode mode;
  final String background;
  final String? image;
  final double dim;
  final double blur;
  final CardTextSize cardTextSize;
  AppearanceState copyWith({
    ThemeMode? mode,
    String? background,
    String? image,
    double? dim,
    double? blur,
    CardTextSize? cardTextSize,
  }) => AppearanceState(
    mode: mode ?? this.mode,
    background: background ?? this.background,
    image: image ?? this.image,
    dim: dim ?? this.dim,
    blur: blur ?? this.blur,
    cardTextSize: cardTextSize ?? this.cardTextSize,
  );
}

/// 所有磁盘变更串行提交，异步选择持有世代以拒绝跨账户及重置后的晚到结果。
class AppearanceController extends Notifier<AppearanceState> {
  late AppearanceStore _store;
  Future<void> _tail = Future.value();
  int _generation = 0;
  bool _picking = false;
  bool _initialized = false;
  String? get _scope => (ref.read(accountScopeProvider) ?? ref.read(sessionProvider.notifier).renewalScope)?.encoding;

  @override
  AppearanceState build() {
    _store = ref.read(appearanceStoreProvider);
    final mode = storedThemeMode(_store);
    final resources = ref.read(sessionResourcesProvider);
    resources.registerAccount(retire);
    ref.onDispose(() {
      _generation++;
      resources.unregisterAccount(retire);
    });
    var ownedScope = _scope;
    ref.listen(sessionProvider, (previous, next) {
      AccountScope? scopeOf(Session? session) =>
          session == null || session.isAccountOnly ? null : AccountScope.fromSession(session);
      final nextScope = scopeOf(next)?.encoding;
      if (next == null && ref.read(sessionBusyProvider)) return;
      if (_initialized && ownedScope != nextScope) unawaited(retire().catchError((Object _) {}));
      ownedScope = nextScope;
    });
    return _load(mode);
  }

  AppearanceState _load(ThemeMode mode) {
    final data = _store.read();
    final owned = _scope != null && data['scope'] == _scope;
    final background = owned && ['default', 'rose', 'ocean', 'forest', 'image'].contains(data['background'])
        ? data['background'] as String
        : 'default';
    return AppearanceState(
      mode: mode,
      background: background,
      image: owned && data['image'] is String ? data['image'] as String : null,
      dim: _number(data['dim'], 0.2, 0, 0.8),
      blur: _number(data['blur'], 0, 0, 20),
      cardTextSize:
          CardTextSize.values.where((size) => size.name == data['cardTextSize']).firstOrNull ?? CardTextSize.standard,
    );
  }

  static double _number(dynamic value, double fallback, double min, double max) =>
      value is num && value.isFinite ? value.toDouble().clamp(min, max) : fallback;

  Future<void> _serial(Future<void> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.catchError((Object _) {});
    return result;
  }

  Map<String, dynamic> _snapshot() => {
    'mode': state.mode.name,
    'scope': _scope,
    'background': state.background,
    'image': state.image,
    'dim': state.dim,
    'blur': state.blur,
    'cardTextSize': state.cardTextSize.name,
  };

  Future<void> setMode(ThemeMode mode) {
    state = state.copyWith(mode: mode);
    final snapshot = _snapshot();
    return _serial(() async {
      final current = ref.mounted ? _snapshot() : snapshot;
      await _store.save(current);
      await syncAndroidLaunchTheme(ThemeMode.values.byName(current['mode'] as String));
    });
  }

  Future<void> setCardTextSize(CardTextSize size) {
    state = state.copyWith(cardTextSize: size);
    final snapshot = _snapshot();
    return _serial(() => _store.save(ref.mounted ? _snapshot() : snapshot));
  }

  Future<void> select(String background) {
    if (!['default', 'rose', 'ocean', 'forest'].contains(background)) throw ArgumentError('Unknown background');
    _generation++;
    _picking = false;
    state = AppearanceState(
      mode: state.mode,
      background: background,
      dim: state.dim,
      blur: state.blur,
      cardTextSize: state.cardTextSize,
    );
    final snapshot = _snapshot();
    final copies = ref.read(pickerCopiesProvider);
    return _serial(() => _saveAndPrune(snapshot, copies));
  }

  Future<void> _prune(String? keep) => _store.prune(
    keep,
    beforeDelete: (file) async {
      await FileImage(file).evict();
      await ResizeImage(FileImage(file), width: 2048).evict();
    },
  );

  Future<void> _saveAndPrune(Map<String, dynamic> snapshot, PickerCopies copies) async {
    try {
      await _store.save(snapshot);
    } finally {
      try {
        await copies.cancel();
      } finally {
        try {
          await _store.pending(null);
        } finally {
          await _prune(null);
        }
      }
    }
  }

  Future<void> adjust({double? dim, double? blur}) {
    state = state.copyWith(
      dim: dim == null ? null : _number(dim, state.dim, 0, 0.8),
      blur: blur == null ? null : _number(blur, state.blur, 0, 20),
    );
    final snapshot = _snapshot();
    return _serial(() => _store.save(ref.mounted ? _snapshot() : snapshot));
  }

  Future<void> retire() {
    _generation++;
    _picking = false;
    state = AppearanceState(mode: state.mode, cardTextSize: state.cardTextSize);
    final snapshot = _snapshot();
    final copies = ref.read(pickerCopiesProvider);
    return _serial(() => _saveAndPrune(snapshot, copies));
  }

  Future<void> initialize({bool? recoverLostData}) async {
    if (_picking) return;
    _picking = true;
    try {
      if (!_initialized) {
        _initialized = true;
        state = _load(state.mode);
      }
      final selected = await _store.file(state.image);
      if (state.background == 'image' && (selected == null || !selected.existsSync())) {
        await select('default');
      }
      await _serial(() => _prune(state.image));
      if (!(recoverLostData ?? Platform.isAndroid)) {
        await ref.read(pickerCopiesProvider).release();
        _picking = false;
        return;
      }
    } catch (_) {
      _picking = false;
      rethrow;
    }
    // 原生恢复可以长期等待结果，用户始终能发起新的选择以替换它。
    _picking = false;
    unawaited(_recover(_generation, _store.pendingScope).catchError((Object _) {}));
  }

  Future<void> _recover(int generation, String? scope) async {
    final copies = ref.read(pickerCopiesProvider);
    List<XFile> images = [];
    try {
      final response = await ref.read(galleryPickerProvider).retrieveLostData();
      images = response.files ?? [];
      if (scope != null && ref.mounted && scope == _scope && images.isNotEmpty) {
        await _accept(images.first, generation, scope);
      }
    } finally {
      try {
        await _serial(() => copies.releaseReturned(images));
      } finally {
        await _finishPick(generation, copies);
      }
    }
  }

  Future<void> _finishPick(int generation, PickerCopies copies) async {
    if (!ref.mounted || generation != _generation) return;
    _picking = true;
    try {
      await _serial(() async {
        if (!ref.mounted || generation != _generation) return;
        try {
          await copies.release();
        } finally {
          if (ref.mounted && generation == _generation) await _store.pending(null);
        }
      });
    } finally {
      if (ref.mounted && generation == _generation) _picking = false;
    }
  }

  Future<void> pick() async {
    if (_picking || _scope == null) return;
    _picking = true;
    final generation = ++_generation;
    final scope = _scope!;
    final copies = ref.read(pickerCopiesProvider);
    XFile? image;
    try {
      await _serial(() async {
        await copies.cancel();
        if (ref.mounted && generation == _generation && scope == _scope) await _store.pending(scope);
      });
      if (!ref.mounted || generation != _generation || scope != _scope) return;
      _picking = false;
      image = await ref
          .read(galleryPickerProvider)
          .pickImage(source: ImageSource.gallery, maxWidth: 2048, maxHeight: 2048, requestFullMetadata: false);
      if (image != null) await _accept(image, generation, scope);
    } finally {
      try {
        await _serial(() => copies.releaseReturned([?image]));
      } finally {
        await _finishPick(generation, copies);
      }
    }
  }

  Future<void> _accept(XFile image, int generation, String scope) async {
    if (!ref.mounted || generation != _generation || scope != _scope) return;
    if (await image.length() > 20 * 1024 * 1024) throw const FormatException('Background image exceeds byte limit');
    final buffer = await ui.ImmutableBuffer.fromUint8List(await image.readAsBytes());
    ui.ImageDescriptor? descriptor;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (descriptor.width * descriptor.height > 16777216) {
        throw const FormatException('Background image exceeds pixel limit');
      }
      final longestSide = descriptor.width > descriptor.height ? descriptor.width : descriptor.height;
      final scale = longestSide > 2048 ? 2048 / longestSide : 1.0;
      final codec = await descriptor.instantiateCodec(
        targetWidth: (descriptor.width * scale).round().clamp(1, 2048),
        targetHeight: (descriptor.height * scale).round().clamp(1, 2048),
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.png);
          await _serial(() async {
            if (!ref.mounted || generation != _generation || scope != _scope) return;
            final previous = state;
            final name = await _store.write(bytes!.buffer.asUint8List());
            if (!ref.mounted || generation != _generation || scope != _scope) {
              await _prune(previous.image);
              return;
            }
            state = state.copyWith(background: 'image', image: name);
            try {
              await _store.save(_snapshot());
            } catch (_) {
              if (ref.mounted && generation == _generation && scope == _scope) {
                state = AppearanceState(
                  mode: state.mode,
                  background: previous.background,
                  image: previous.image,
                  dim: state.dim,
                  blur: state.blur,
                  cardTextSize: state.cardTextSize,
                );
                // preferences 可能先更新内存缓存再报告失败，串行回写旧选择以恢复归属。
                try {
                  await _store.save(_snapshot());
                } catch (_) {
                  // 持续写入失败仍须保留旧图片并清理被拒绝副本。
                }
              }
              await _prune(ref.mounted ? state.image : null);
              rethrow;
            }
            await _prune(name);
          });
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor?.dispose();
      buffer.dispose();
    }
  }
}
