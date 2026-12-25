import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/study_backup.dart';
import 'package:memoswish/presentation/account/backup_screen.dart';
import 'package:memoswish/presentation/content/content_providers.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

class _Files implements BackupFiles {
  String? name;
  List<String> saved = [];
  Stream<String>? picked;
  @override
  Future<bool> shareLines(String fileName, Stream<String> lines) async {
    name = fileName;
    saved = await lines.toList();
    return true;
  }

  @override
  Future<Stream<String>?> pickLines() async => picked;
}

class _Repository extends Fake implements StudyBackupRepository {
  Object? failure;
  @override
  bool get supportsProgress => false;
  @override
  Future<List<Deck>> decks() async => failure == null ? [] : throw failure!;
}

void main() {
  late _Files files;
  late _Repository repository;
  Future<void> pump(WidgetTester tester, {List<String> features = const []}) async {
    files = _Files();
    repository = _Repository();
    final session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'http://local.example',
      serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'features': features}),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          backupFilesProvider.overrideWithValue(files),
          studyBackupRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BackupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<String> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    // 提前结束读取文件时的取消操作不在测试时钟内完成。
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    return tester.widget<Text>(find.byKey(const ValueKey('backup-result')).first).data!;
  }

  testWidgets('a backup is saved with the day in its name', (tester) async {
    await pump(tester, features: ['study-progress-v1']);
    expect(find.textContaining('too old'), findsNothing);
    expect(await tap(tester, 'backup-save'), 'Saved 0 decks, with progress on 0 cards.');
    expect(files.name, matches(r'^Memoswish backup \d{4}-\d\d-\d\d\.jsonl$'));
    expect(jsonDecode(files.saved.single), containsPair('memoswish_backup', 1));
  });

  testWidgets('an older server says that progress is not included', (tester) async {
    await pump(tester);
    expect(find.textContaining('too old to include study progress'), findsOneWidget);
  });

  testWidgets('cancelling, a wrong file, a newer file and a lost connection each say what to do', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('backup-restore')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('backup-result')), findsNothing);
    files.picked = Stream.value('hello');
    expect(await tap(tester, 'backup-restore'), contains('isn’t a Memoswish backup'));
    files.picked = Stream.value('{"memoswish_backup":9}');
    expect(await tap(tester, 'backup-restore'), contains('newer version'));
    repository.failure = const NetworkException('offline');
    files.picked = Stream.value('{"memoswish_backup":1}');
    expect(await tap(tester, 'backup-restore'), contains('stopped partway'));
  });
}
