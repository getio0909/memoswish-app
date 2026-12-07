import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../../domain/ports/account.dart';

/// 应用文档目录中保存完整 JSON，可经系统文件管理器获取或由分享界面发送。
class FileAccountExport implements AccountExportDestination {
  FileAccountExport({
    required this.share,
    this.fileName = 'learntok-account-export.json',
    this.registerOwnership,
    this.documentsDirectory = getApplicationDocumentsDirectory,
    this.cacheDirectory = getApplicationCacheDirectory,
    this.temporaryDirectory = getTemporaryDirectory,
  });
  static String scopedFileName(String scopeHash) => 'learntok-account-export-$scopeHash.json';

  final String fileName;
  final Future<void> Function()? registerOwnership;
  final Future<Directory> Function() documentsDirectory;
  final Future<Directory> Function() cacheDirectory;
  final Future<Directory> Function() temporaryDirectory;
  Future<void> _pending = Future.value();
  bool _erased = false;
  final Future<void> Function(String path) share;
  @override
  Future<void> save(Map<String, Object?> data) {
    if (_erased) return Future.error(StateError('Account export erased'));
    final saving = _pending.then((_) => _save(data));
    _pending = saving.catchError((Object _) {});
    return saving;
  }

  Future<void> _save(Map<String, Object?> data) async {
    if (_erased) throw StateError('Account export erased');
    await registerOwnership?.call();
    final directory = await documentsDirectory();
    final file = File('${directory.path}/$fileName');
    await file.writeAsBytes(Uint8List.fromList(utf8.encode(jsonEncode(data))), flush: true);
    await share(file.path);
  }

  /// 关闭新写入并等待系统分享结束；普通切换保留已经落盘的归档。
  Future<void> retire() async {
    _erased = true;
    await _pending;
  }

  /// 退役后删除文档及插件缓存中本实例文件名对应的应用副本。
  Future<void> erase() async {
    await retire();
    final directories = await Future.wait([documentsDirectory(), cacheDirectory(), temporaryDirectory()]);
    final paths = <String>{
      '${directories[0].path}/$fileName',
      for (final directory in directories.skip(1)) ...[
        '${directory.path}/$fileName',
        '${directory.path}/share_plus/$fileName',
      ],
    };
    await Future.wait(
      paths.map((path) async {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }),
    );
  }
}
