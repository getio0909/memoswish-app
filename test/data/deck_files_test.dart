import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/storage/deck_files.dart';

void main() {
  late Directory root;
  late Directory cache;
  late Directory temporary;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('deck-files-test');
    cache = await Directory('${root.path}/cache').create();
    temporary = await Directory('${root.path}/tmp').create();
  });
  tearDown(() => root.delete(recursive: true));

  SystemDeckFileTransfer transfer({XFile? picked, List<String>? shared}) => SystemDeckFileTransfer(
    shareFile: (path) async {
      shared?.add(path);
      return true;
    },
    open: () async => picked,
    cacheDirectory: () async => cache,
    temporaryDirectory: () async => temporary,
  );

  Future<File> pickerCopy(String name, List<int> bytes) async {
    final directory = await Directory('${cache.path}/picker-copy').create();
    return File('${directory.path}/$name').writeAsBytes(bytes);
  }

  test('export names keep readable titles and drop path separators', () {
    expect(deckExportFileName('Spanish: verbs/irregular'), 'Spanish verbs irregular.memoswish.json');
    expect(deckExportFileName('  '), 'deck.memoswish.json');
    expect(deckExportFileName('x' * 120), '${'x' * 80}.memoswish.json');
    expect(DeckFile('Verbs.memoswish.json', Uint8List(0)).stem, 'Verbs');
    expect(DeckFile('Anki deck.APKG', Uint8List(0)).isApkg, isTrue);
  });

  test('picked files are read and the picker copy in the app cache is removed', () async {
    final copy = await pickerCopy('deck.apkg', [1, 2, 3]);
    final file = await transfer(picked: XFile(copy.path)).pick();
    expect(file!.name, 'deck.apkg');
    expect(file.bytes, [1, 2, 3]);
    expect(await copy.exists(), isFalse);
    expect(await copy.parent.exists(), isFalse);
    expect(await cache.exists(), isTrue);
  });

  test('backups are written and read line by line', () async {
    final shared = <String>[];
    final written = await transfer(shared: shared).shareLines('backup.jsonl', Stream.fromIterable(['{"a":1}', '卡片']));
    expect(written, isTrue);
    expect(await File(shared.single).readAsString(), '{"a":1}\n卡片\n');
    final copy = await pickerCopy('backup.jsonl', await File(shared.single).readAsBytes());
    expect(await (await transfer(picked: XFile(copy.path)).pickLines())!.toList(), ['{"a":1}', '卡片']);
    expect(await copy.exists(), isFalse);
    expect(await transfer().pickLines(), isNull);
  });

  test('files outside the app cache are read but never deleted', () async {
    final outside = await File('${root.path}/deck.json').writeAsString('{}');
    final file = await transfer(picked: XFile(outside.path)).pick();
    expect(file!.isJson, isTrue);
    expect(await outside.exists(), isTrue);
  });

  test('unsupported and oversized files are rejected before import', () async {
    final text = await pickerCopy('notes.pdf', [1]);
    await expectLater(transfer(picked: XFile(text.path)).pick(), throwsA(isA<DeckFileUnsupported>()));
    expect(await text.exists(), isFalse);
    final large = await pickerCopy('large.apkg', Uint8List(apkgFileLimit + 1));
    await expectLater(transfer(picked: XFile(large.path)).pick(), throwsA(isA<DeckFileTooLarge>()));
    expect(await large.exists(), isFalse);
    expect(await transfer().pick(), isNull);
  });

  test('sharing keeps only the latest export and erase removes it', () async {
    final shared = <String>[];
    final files = transfer(shared: shared);
    await files.share('first.memoswish.json', [1]);
    await files.share('second.memoswish.json', [2]);
    expect(shared.map((path) => path.split('/').last), ['first.memoswish.json', 'second.memoswish.json']);
    expect(await File(shared.first).exists(), isFalse);
    expect(await File(shared.last).readAsBytes(), [2]);
    await files.erase();
    expect(await Directory('${temporary.path}/${SystemDeckFileTransfer.exportFolder}').exists(), isFalse);
  });

  test('erase waits for a running export, removes its file and never shares it', () async {
    final shared = <String>[];
    final directory = Completer<Directory>();
    final files = SystemDeckFileTransfer(
      shareFile: (path) async {
        shared.add(path);
        return true;
      },
      cacheDirectory: () async => cache,
      temporaryDirectory: () => directory.future,
    );
    final sharing = expectLater(files.share('late.memoswish.json', [1]), throwsStateError);
    await pumpEventQueue();
    final erasing = files.erase();
    directory.complete(temporary);
    await sharing;
    await erasing;
    expect(shared, isEmpty);
    expect(await Directory('${temporary.path}/${SystemDeckFileTransfer.exportFolder}').exists(), isFalse);
    await expectLater(files.share('after.memoswish.json', [2]), throwsStateError);
  });

  test('the Linux save copy goes where the user chose and a cancel reports nothing saved', () async {
    final source = await File('${temporary.path}/deck.memoswish.json').writeAsBytes([7]);
    final target = '${root.path}/chosen.json';
    final names = <String>[];
    expect(
      await saveDeckExportCopy(
        source.path,
        choose: (name) async {
          names.add(name);
          return FileSaveLocation(target);
        },
      ),
      isTrue,
    );
    expect(names, ['deck.memoswish.json']);
    expect(await File(target).readAsBytes(), [7]);
    expect(await saveDeckExportCopy(source.path, choose: (_) async => null), isFalse);
  });
}
