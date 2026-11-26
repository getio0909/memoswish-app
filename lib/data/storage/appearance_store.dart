import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// 外观数据只进入本机私有目录，不复用上传、导出或资产仓储。
class AppearanceStore {
  AppearanceStore(this.prefs, this.directory, this.prefix);
  final SharedPreferences prefs;
  final Future<Directory> Function() directory;
  final String prefix;

  Map<String, dynamic> read() {
    try {
      return jsonDecode(prefs.getString('${prefix}appearance.v1') ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> save(Map<String, dynamic> value) async {
    if (!await prefs.setString('${prefix}appearance.v1', jsonEncode(value))) {
      throw const FileSystemException('Appearance preferences could not be saved');
    }
  }

  String? get pendingScope => prefs.getString('${prefix}background-picker-scope');
  Future<void> pending(String? scope) async {
    final ok = scope == null
        ? await prefs.remove('${prefix}background-picker-scope')
        : await prefs.setString('${prefix}background-picker-scope', scope);
    if (!ok) throw const FileSystemException('Picker ownership could not be saved');
  }

  Future<File?> file(String? name) async {
    if (name == null || !RegExp(r'^[a-f0-9-]{36}\.png$').hasMatch(name)) return null;
    return File('${(await directory()).path}/$name');
  }

  Future<String> write(Uint8List bytes) async {
    final name = '${const Uuid().v4()}.png';
    final target = (await file(name))!;
    await target.parent.create(recursive: true);
    try {
      await target.writeAsBytes(bytes, flush: true);
    } catch (_) {
      // 写入可能已创建部分文件，失败时只删除本次 UUID 目标。
      if (await target.exists()) await target.delete();
      rethrow;
    }
    return name;
  }

  /// 只回收本目录内由此存储创建的文件，保留当前提交的图片。
  Future<void> prune(String? keep, {Future<void> Function(File)? beforeDelete}) async {
    final root = await directory();
    if (!root.existsSync()) return;
    await for (final entry in root.list(followLinks: false)) {
      final name = entry.uri.pathSegments.last;
      if (entry is File && name != keep && RegExp(r'^[a-f0-9-]{36}\.png$').hasMatch(name)) {
        await beforeDelete?.call(entry);
        await entry.delete();
      }
    }
  }
}
