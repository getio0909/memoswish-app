/// 卡组文件经系统选择器读入、经系统分享（Linux 为保存对话框）导出；内容只在内存和本应用临时目录中停留。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/ports/study_backup.dart';

const _listExtensions = ['.csv', '.tsv', '.txt'];

/// 选中的卡组文件：名称只用于判断格式与默认标题，内容整体读入后由调用方解析。
class DeckFile {
  const DeckFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;

  bool get isApkg => name.toLowerCase().endsWith('.apkg');
  bool get isJson => name.toLowerCase().endsWith('.json');

  /// 新版 Anki 的默认导出格式；协议 2.43 之前的服务端读不了。文件名在压缩包里是明文。
  bool get isModernAnki {
    const name = 'collection.anki21b';
    for (var i = 0; i + name.length <= bytes.length; i++) {
      var matched = 0;
      while (matched < name.length && bytes[i + matched] == name.codeUnitAt(matched)) {
        matched++;
      }
      if (matched == name.length) return true;
    }
    return false;
  }

  bool get isList => _listExtensions.any(name.toLowerCase().endsWith);

  /// 清单文件的文字；表格软件常用带标记的 UTF-16，其余必须是 UTF-8。
  String get text {
    if (bytes.length >= 2 && (bytes[0] == 0xFF && bytes[1] == 0xFE || bytes[0] == 0xFE && bytes[1] == 0xFF)) {
      final order = bytes[0] == 0xFF ? Endian.little : Endian.big;
      final data = ByteData.sublistView(bytes);
      return String.fromCharCodes([for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, order)]);
    }
    return utf8.decode(bytes);
  }

  /// 去掉扩展名后的文件名，作为 APKG 导入的默认卡组标题。
  String get stem {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    return base.endsWith('.memoswish') ? base.substring(0, base.length - '.memoswish'.length) : base;
  }
}

/// 文件超过服务端同类请求的上限时在本机拒绝，不读入更大的正文也不发起请求。
class DeckFileTooLarge implements Exception {
  const DeckFileTooLarge(this.limit);
  final int limit;
}

class DeckFileUnsupported implements Exception {
  const DeckFileUnsupported();
}

/// 与服务端 DeckPack 文档上限和 APKG 原档上限一致。
const deckPackFileLimit = 12 * 1024 * 1024;
const apkgFileLimit = 10 * 1024 * 1024;
const listFileLimit = 4 * 1024 * 1024;

abstract interface class DeckFileTransfer {
  /// 用户取消选择时返回 null。
  Future<DeckFile?> pick();

  /// 把导出内容写成文件并交给系统分享或保存；用户取消保存时返回 false。
  Future<bool> share(String fileName, List<int> bytes);
}

/// 导出文件名只保留可移植字符，避免标题中的路径分隔符或控制字符进入文件系统。
String deckExportFileName(String title, {String extension = 'memoswish.json'}) {
  final cleaned = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final base = cleaned.isEmpty ? 'deck' : (cleaned.length > 80 ? cleaned.substring(0, 80).trim() : cleaned);
  return '$base.$extension';
}

/// 导出正文与服务端 PortableDeckPack JSON 逐字段一致，可原样导入。
List<int> encodeDeckExport(Map<String, Object?> pack) => utf8.encode(jsonEncode(pack));

class SystemDeckFileTransfer implements DeckFileTransfer, BackupFiles {
  SystemDeckFileTransfer({
    required this.shareFile,
    this.open = _openFile,
    this.cacheDirectory = getApplicationCacheDirectory,
    this.temporaryDirectory = getTemporaryDirectory,
  });

  /// 交出文件后返回 true；桌面保存对话框被取消时返回 false。
  final Future<bool> Function(String path) shareFile;
  final Future<XFile?> Function() open;
  final Future<Directory> Function() cacheDirectory;
  final Future<Directory> Function() temporaryDirectory;

  static Future<XFile?> _openFile() => openFile();

  /// 本应用分享目录；每次导出前清空，最多保留最近一次导出。
  static const exportFolder = 'deck-export';

  @override
  Future<DeckFile?> pick() async {
    final file = await open();
    if (file == null) return null;
    try {
      final name = file.name;
      final lower = name.toLowerCase();
      final limit = lower.endsWith('.apkg')
          ? apkgFileLimit
          : lower.endsWith('.json')
          ? deckPackFileLimit
          : _listExtensions.any(lower.endsWith)
          ? listFileLimit
          : throw const DeckFileUnsupported();
      if (await file.length() > limit) throw DeckFileTooLarge(limit);
      final bytes = await file.readAsBytes();
      if (bytes.length > limit) throw DeckFileTooLarge(limit);
      return DeckFile(name, bytes);
    } finally {
      await _discardPickerCopy(file.path);
    }
  }

  @override
  Future<Stream<String>?> pickLines() async {
    final file = await open();
    if (file == null) return null;
    return _lines(file);
  }

  Stream<String> _lines(XFile file) async* {
    try {
      yield* file
          .openRead()
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter());
    } finally {
      await _discardPickerCopy(file.path);
    }
  }

  /// Android 选择器把所选文件复制到缓存目录下的独立子目录；读入后删除这份副本。
  /// 只删除位于本应用缓存或临时目录内的文件，原始文件不受影响。
  Future<void> _discardPickerCopy(String path) async {
    if (path.isEmpty) return;
    try {
      final file = File(path);
      if (!await file.exists()) return;
      final roots = await Future.wait([cacheDirectory(), temporaryDirectory()]);
      final resolved = await file.resolveSymbolicLinks();
      for (final root in roots) {
        final base = await Directory(root.path).resolveSymbolicLinks();
        if (!resolved.startsWith('$base${Platform.pathSeparator}')) continue;
        await file.delete();
        final parent = file.parent;
        // 选择器专用的单层子目录在清空后一并移除，不触碰缓存根目录本身。
        if (await parent.resolveSymbolicLinks() != base && await parent.list().isEmpty) {
          await parent.delete();
        }
        return;
      }
    } on FileSystemException {
      // 清理失败不影响已读入的内容；系统会按缓存策略回收。
    }
  }

  Future<void> _writing = Future.value();
  bool _erased = false;

  @override
  Future<bool> share(String fileName, List<int> bytes) =>
      _share(fileName, (file) => file.writeAsBytes(bytes, flush: true));

  @override
  Future<bool> shareLines(String fileName, Stream<String> lines) => _share(fileName, (file) async {
    final output = await file.open(mode: FileMode.writeOnly);
    try {
      await for (final line in lines) {
        if (_erased) throw StateError('Deck export erased');
        await output.writeFrom(utf8.encode('$line\n'));
      }
      await output.flush();
    } finally {
      await output.close();
    }
  });

  Future<bool> _share(String fileName, Future<void> Function(File file) write) async {
    if (_erased) throw StateError('Deck export erased');
    final writing = _writing.then((_) => _write(fileName, write));
    _writing = writing.then<void>((_) {}, onError: (Object _) {});
    final path = await writing;
    // 写入期间会话已结束时，副本由 erase 删除，不再交给系统分享。
    if (_erased) throw StateError('Deck export erased');
    return shareFile(path);
  }

  Future<String> _write(String fileName, Future<void> Function(File file) write) async {
    if (_erased) throw StateError('Deck export erased');
    final root = await temporaryDirectory();
    final directory = Directory('${root.path}/$exportFolder');
    if (await directory.exists()) await directory.delete(recursive: true);
    await directory.create(recursive: true);
    final file = File('${directory.path}/$fileName');
    await write(file);
    return file.path;
  }

  /// 会话结束时关闭新导出，等待进行中的写入，再删除留在分享目录中的导出副本。
  Future<void> erase() async {
    _erased = true;
    await _writing;
    final root = await temporaryDirectory();
    final directory = Directory('${root.path}/$exportFolder');
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

/// Linux 没有系统分享面板：经保存对话框把导出副本复制到用户选择的位置。
Future<bool> saveDeckExportCopy(String path, {Future<FileSaveLocation?> Function(String name)? choose}) async {
  final name = path.split(Platform.pathSeparator).last;
  final location = await (choose ?? (name) => getSaveLocation(suggestedName: name))(name);
  if (location == null) return false;
  await File(path).copy(location.path);
  return true;
}
