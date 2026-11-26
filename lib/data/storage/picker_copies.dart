import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Android 使用系统选图 URI，将唯一副本放入自有目录，避免插件隐藏的原图与缩放副本。
class BackgroundGalleryPicker extends ImagePicker {
  BackgroundGalleryPicker(this.copies, {bool? android}) : _android = android ?? Platform.isAndroid;
  final PickerCopies copies;
  final bool _android;
  static const channel = MethodChannel('com.memoswish.app/background-picker');

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    if (!_android) {
      return super.pickImage(
        source: source,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        imageQuality: imageQuality,
        preferredCameraDevice: preferredCameraDevice,
        requestFullMetadata: requestFullMetadata,
      );
    }
    if (source != ImageSource.gallery) throw ArgumentError('Background picker requires gallery source');
    final path = await channel.invokeMethod<String>('pick');
    return path == null ? null : XFile(path);
  }

  @override
  Future<LostDataResponse> retrieveLostData() async {
    if (!_android) return super.retrieveLostData();
    final path = await channel.invokeMethod<String>('recover');
    if (path != null) return LostDataResponse(files: [XFile(path)]);
    // 升级前插件记录保持到消费与清理完成，重启可再次恢复精确原图路径。
    final originals = await channel.invokeListMethod<String>('legacy') ?? [];
    await copies.trackLegacy(originals);
    return originals.isEmpty ? LostDataResponse.empty() : LostDataResponse(files: originals.map(XFile.new).toList());
  }
}

/// 清理边界由平台实际目录及 picker 专用命名确定，遍历时不跟随符号链接。
class PickerCopies {
  PickerCopies({
    required this.android,
    required this.ios,
    required this.cache,
    required this.temporary,
    this.afterRelease,
    this.beforeCancel,
  });
  final bool android;
  final bool ios;
  final Future<Directory> Function() cache;
  final Directory temporary;
  final Future<void> Function()? afterRelease;
  final Future<void> Function()? beforeCancel;
  final Set<String> _legacy = {};

  Future<void> trackLegacy(List<String> originals) async {
    if (!android) return;
    final root = await cache();
    final uuid = RegExp(r'^[a-f0-9-]{36}$');
    for (final path in originals) {
      final file = File(path);
      final parent = file.parent.uri.pathSegments.where((part) => part.isNotEmpty).last;
      if (file.parent.parent.path != root.path || !uuid.hasMatch(parent)) continue;
      // 每一层均拒绝链接，防止已记录路径在清理前被替换成外部目录。
      if (await FileSystemEntity.type(file.parent.path, followLinks: false) != FileSystemEntityType.directory) continue;
      _legacy.add(file.path);
      _legacy.add('${root.path}/scaled_${file.uri.pathSegments.last}');
    }
  }

  factory PickerCopies.platform() => PickerCopies(
    android: Platform.isAndroid,
    ios: Platform.isIOS,
    cache: getTemporaryDirectory,
    temporary: Directory.systemTemp,
    afterRelease: Platform.isAndroid ? () => BackgroundGalleryPicker.channel.invokeMethod<void>('clearLegacy') : null,
    beforeCancel: Platform.isAndroid ? () => BackgroundGalleryPicker.channel.invokeMethod<void>('cancel') : null,
  );

  Future<void> cancel() async {
    await beforeCancel?.call();
    await release();
  }

  /// iOS 插件可在取消扫描之后创建唯一副本，返回它的操作继续负责精确清理。
  Future<void> releaseReturned(Iterable<XFile> images) async {
    // Android 副本由原生取消屏障排空，固定路径可能已属于下一操作。
    if (!ios) return;
    final roots = <String>{};
    for (final directory in [await cache(), temporary]) {
      if (await directory.exists()) roots.add(await directory.resolveSymbolicLinks());
    }
    for (final image in images) {
      final file = File(image.path);
      if (!file.uri.pathSegments.last.startsWith('image_picker_')) continue;
      if (await FileSystemEntity.type(file.parent.path, followLinks: false) != FileSystemEntityType.directory) continue;
      if (!roots.contains(await file.parent.resolveSymbolicLinks())) continue;
      if (await FileSystemEntity.type(file.path, followLinks: false) == FileSystemEntityType.file) await file.delete();
    }
  }

  Future<void> release() async {
    if (!android && !ios) return;
    final cacheDirectory = await cache();
    if (android) {
      for (final path in _legacy.toList()) {
        final file = File(path);
        if (await FileSystemEntity.type(file.parent.path, followLinks: false) == FileSystemEntityType.directory &&
            await FileSystemEntity.type(path, followLinks: false) == FileSystemEntityType.file) {
          await file.delete();
        }
        _legacy.remove(path);
      }
      final directory = Directory('${cacheDirectory.path}/learntok-background-picker');
      if (await FileSystemEntity.type(directory.path, followLinks: false) == FileSystemEntityType.directory) {
        await for (final entry in directory.list(followLinks: false)) {
          if (entry is File) await entry.delete();
        }
      }
      await afterRelease?.call();
      return;
    }
    for (final directory in {cacheDirectory.path, temporary.path}.map(Directory.new)) {
      if (!await directory.exists()) continue;
      await for (final entry in directory.list(followLinks: false)) {
        if (entry is File && entry.uri.pathSegments.last.startsWith('image_picker_')) await entry.delete();
      }
    }
  }
}
