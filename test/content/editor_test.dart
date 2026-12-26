import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/repositories/content_repository.dart';
import 'package:memoswish/presentation/content/card_editor.dart';
import 'package:memoswish/presentation/content/card_editor_controller.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';

import '../support/fakes.dart';

class EditorRepository implements ContentRepository {
  LearnCard latest = LearnCard.fromJson(loadFixture('card.json'));
  final List<CardSave> calls = [];
  bool conflict = false;
  Completer<LearnCard>? gate;
  @override
  Future<LearnCard> save(CardSave command) async {
    calls.add(command);
    if (conflict) throw const ApiException(statusCode: 409, code: 'conflict', message: 'Revision mismatch');
    if (gate != null) return gate!.future;
    latest = LearnCard.fromJson({
      ...latest.toJson(),
      'front': command.card.front.toJson(),
      'back': command.card.back.toJson(),
      'revision': latest.revision + 1,
      'content': ContentMetadata(
        publication: command.publish ? 'published' : 'draft',
        provenance: command.provenance ?? const ContentProvenance(),
      ).toJson(),
    });
    return latest;
  }

  bool reportFails = false;
  final reported = <String>[];
  @override
  Future<ContentReport> report(LearnCard card, String text, List<String> sources) async {
    if (reportFails) throw const NetworkException('offline');
    reported.add(text);
    return ContentReport(
      id: 'report',
      cardId: card.id,
      userId: 'reader',
      observedRevision: card.revision,
      evidenceAvailable: true,
      text: text,
      sources: sources,
      createdAt: DateTime.utc(2026),
    );
  }

  final List<LearnCard> deletes = [];
  @override
  Future<void> delete(LearnCard card) async {
    deletes.add(card);
    if (conflict) throw const ApiException(statusCode: 409, code: 'conflict', message: 'Revision mismatch');
  }

  @override
  Future<LearnCard> card(String id) async => latest;
  @override
  Future<List<ContentReport>> reports(String id, {int offset = 0}) async => [];
  @override
  Future<List<CardRevision>> revisions(String id, {int before = 4294967296}) async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final conflict in [false, true]) {
    testWidgets('deleting a card confirms first and keeps the editor open on conflict=$conflict', (tester) async {
      final repo = EditorRepository()..conflict = conflict;
      final card = repo.latest;
      final deleted = <LearnCard>[];
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CardEditorPage(
            repository: repo,
            deckId: card.deckId,
            initial: card,
            canEdit: true,
            onDeleted: deleted.add,
          ),
        ),
      );
      final s = lookupAppLocalizations(const Locale('en'));
      Future<void> requestDelete() async {
        await tester.tap(find.byKey(const ValueKey('card-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('delete-card')));
        await tester.pumpAndSettle();
      }

      await requestDelete();
      expect(find.text(s.contentDeleteCardConfirm), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, s.cancelAction));
      await tester.pumpAndSettle();
      expect(repo.deletes, isEmpty);

      await requestDelete();
      await tester.tap(find.byKey(const ValueKey('delete-card-confirm')));
      await tester.pumpAndSettle();
      expect(repo.deletes.single.revision, card.revision);
      expect(deleted, conflict ? isEmpty : [card]);
      if (conflict) expect(find.text(s.contentConflict), findsOneWidget);
    });
  }

  test('Agent recipes preserve valid JSON for every command in both ARB locales', () {
    for (final locale in [const Locale('zh'), const Locale('en')]) {
      final recipe = lookupAppLocalizations(locale).contentAgentRecipe;
      final lines = recipe.split('\n');
      expect(lines.length, 4);
      final commands = <String, JsonMap>{};
      for (final line in lines) {
        final start = line.indexOf('{');
        expect(start, greaterThan(0));
        final command = line.substring(3, start).trim();
        commands[command] = asJsonMap(jsonDecode(line.substring(start)));
      }
      expect(commands.keys, ['deck_create', 'card_upsert', 'card_get', 'card_publish']);
      final upsert = commands['card_upsert']!;
      expect(upsert['content_lifecycle'], isTrue);
      final card = asJsonMap((upsert['cards']! as List<dynamic>).single);
      expect(asJsonMap(card['back'])['title'], 'Answer');
      expect(commands['card_publish']!['publish'], isTrue);
    }
  });
  for (final digest in [false, true]) {
    for (final publish in [false, true]) {
      testWidgets('editor preserves source identity digest=$digest publish=$publish through save and reload', (
        tester,
      ) async {
        final repo = EditorRepository();
        final provenance = ContentProvenance(
          method: 'import',
          sourceId: 'sha256:NaN',
          sourceIdIsDigest: digest,
          sourceRevision: 7,
        );
        repo.latest = LearnCard.fromJson({
          ...repo.latest.toJson(),
          'content': ContentMetadata(publication: 'published', provenance: provenance).toJson(),
        });
        Widget panel() => MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CardEditorPage(
            key: UniqueKey(),
            repository: repo,
            deckId: repo.latest.deckId,
            initial: repo.latest,
            canEdit: true,
          ),
        );
        for (final title in ['Edited title', 'Saved after reload']) {
          await tester.pumpWidget(panel());
          await tester.enterText(find.byType(TextField).first, title);
          final study = find.byKey(const ValueKey('card-study'));
          final on = tester.widget<SwitchListTile>(find.descendant(of: study, matching: find.byType(SwitchListTile)));
          if (on.value != publish) {
            await tester.ensureVisible(study);
            await tester.tap(study);
            await tester.pumpAndSettle();
          }
          await tester.tap(find.byKey(const ValueKey('card-save')));
          await tester.pumpAndSettle();
          final request = CardSave.fromJson(repo.calls.last.toJson());
          expect(request.publish, publish);
          expect(request.card.front.title, title);
          expect(request.provenance!.toJson(), provenance.toJson());
          final reloaded = LearnCard.fromJson((await repo.card(repo.latest.id)).toJson());
          expect(reloaded.content!.provenance.toJson(), provenance.toJson());
          expect(reloaded.content!.provenance.sourceIdIsDigest, digest);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
  for (final count in [101, 100]) {
    Future<void> tapVisible(WidgetTester tester, Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<PagedEditorRepository> open(WidgetTester tester, String entry) async {
      final repo = PagedEditorRepository(count);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CardEditorPage(repository: repo, deckId: repo.latest.deckId, initial: repo.latest, canEdit: true),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('card-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(entry)));
      await tester.pumpAndSettle();
      return repo;
    }

    final more = find.byKey(const ValueKey('list-more'));
    testWidgets('reports reach $count rows and terminate from the last page', (tester) async {
      final repo = await open(tester, 'card-reports');
      await tapVisible(tester, more);
      await tapVisible(tester, more);
      expect(repo.offsets, [0, 50, 100]);
      expect(more, findsNothing);
      if (count == 101) {
        expect(find.text('Issue 101'), findsOneWidget);
        await tapVisible(tester, find.text('Fix it'));
        expect(find.text('Saving also marks the reported problem as fixed.'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('card-save')));
        await tester.pumpAndSettle();
        expect(repo.calls.single.reportId, 'report-101');
      }
      expect(tester.takeException(), isNull);
    });
    testWidgets('revision history reaches $count rows and terminates from the last cursor', (tester) async {
      final repo = await open(tester, 'card-history');
      await tapVisible(tester, more);
      await tapVisible(tester, more);
      expect(repo.cursors, [4294967296, count + 51, count + 1]);
      expect(more, findsNothing);
      if (count == 101) expect(find.textContaining('Historical 101'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('cards can be added one after another and studied both ways', (tester) async {
    final repo = EditorRepository();
    final saved = <LearnCard>[];
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CardEditorPage(repository: repo, deckId: 'deck', canEdit: true, onSaved: saved.add, onDone: () => done++),
      ),
    );
    final front = find.byKey(const ValueKey('card-front')), back = find.byKey(const ValueKey('card-back'));
    Future<void> tap(String key) async {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    expect(find.text('Who made it').hitTestable(), findsNothing);
    await tap('card-save');
    expect(find.text('Write the front first.'), findsOneWidget);
    expect(repo.calls, isEmpty);
    await tester.enterText(front, 'el perro');
    await tester.enterText(back, 'dog');
    await tap('card-two-way');
    await tap('save-another');
    expect(repo.calls, hasLength(2));
    expect(repo.calls.every((call) => call.publish && call.card.id == null), isTrue);
    expect(repo.calls[1].card.front.toJson(), repo.calls[0].card.back.toJson());
    expect(repo.calls[1].card.back.toJson(), repo.calls[0].card.front.toJson());
    expect(saved, hasLength(2));
    expect(find.text('Saved. Here’s the next card.'), findsOneWidget);
    expect(tester.widget<TextField>(front).controller!.text, isEmpty);
    expect(tester.widget<TextField>(front).focusNode!.hasFocus, isTrue);

    await tester.enterText(front, 'la casa');
    await tester.pumpAndSettle();
    await tap('card-two-way');
    await tap('card-save');
    expect(repo.calls.last.card.front.title, 'la casa');
    expect(repo.calls, hasLength(3));
    expect(done, 1);
  });

  testWidgets('content labels follow the application locale without resetting private input', (tester) async {
    final repo = EditorRepository();
    Widget editor(String locale) => MaterialApp(
      locale: resolveAppLocale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CardEditorPage(repository: repo, deckId: repo.latest.deckId, initial: repo.latest, canEdit: true),
    );
    await tester.pumpWidget(editor('zh-CN'));
    expect(find.text('正面'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Retained question');
    await tester.pumpWidget(editor('en'));
    expect(find.text('Front'), findsOneWidget);
    expect(find.text('Retained question'), findsOneWidget);
    expect(find.text('正面'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('late save notices use the current ARB locale and expose live semantics', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final repo = EditorRepository()..gate = Completer<LearnCard>();
      Widget editor(String locale) => MaterialApp(
        locale: resolveAppLocale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CardEditorPage(repository: repo, deckId: repo.latest.deckId, initial: repo.latest, canEdit: true),
      );
      await tester.pumpWidget(editor('en'));
      final save = find.byKey(const ValueKey('card-save'));
      expect(tester.getSize(save).height, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(save),
        matchesSemantics(
          label: 'Save',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      await tester.tap(save);
      await tester.pump();
      await tester.pumpWidget(editor('zh'));
      repo.gate!.complete(repo.latest);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(SnackBar, '已保存'), findsOneWidget);
      expect(find.text('Saved'), findsNothing);
      final live = find.ancestor(
        of: find.text('已保存'),
        matching: find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.liveRegion == true),
      );
      expect(live, findsWidgets);
    } finally {
      semantics.dispose();
    }
  });

  test('conflict preserves local input and requires explicit reapply of the baseline', () async {
    final repo = EditorRepository();
    final original = repo.latest;
    final editor = CardEditorController(repo, deckId: original.deckId, initial: original);
    editor.frontTitle = 'Local question';
    repo.latest = LearnCard.fromJson({...original.toJson(), 'revision': original.revision + 1});
    repo.conflict = true;
    expect(await editor.save(publish: true), isNull);
    expect(editor.frontTitle, 'Local question');
    expect(editor.source!.revision, original.revision);
    expect(editor.current!.revision, original.revision + 1);
    await editor.save(publish: true);
    expect(repo.calls.last.card.expectedRevision, original.revision);
    editor.reapply();
    repo.conflict = false;
    await editor.save(publish: false);
    expect(repo.calls.last.card.expectedRevision, original.revision + 1);
    expect(repo.calls.last.publish, false);
    expect(editor.source!.published, false);
    expect(repo.calls.last.card.tags, original.tags);
    expect(repo.calls.last.card.attributes, original.attributes);
    expect(repo.calls.last.card.visual!.toJson(), original.visual.toJson());
  });
  test('rich imported blocks are preserved even if a stale plain-text buffer changes', () async {
    final repo = EditorRepository();
    final original = LearnCard.fromJson(loadFixture('card-rich.json'));
    final editor = CardEditorController(repo, deckId: original.deckId, initial: original);
    expect(editor.rich, true);
    editor.frontText = 'Must not flatten';
    await editor.save(publish: true);
    if (!CardEditorController.simple(original.front)) {
      expect(repo.calls.single.card.front.blocks, original.front.blocks);
    }
    if (!CardEditorController.simple(original.back)) expect(repo.calls.single.card.back.blocks, original.back.blocks);
  });
  test('retired editor discards late success and clears its private buffer', () async {
    final repo = EditorRepository()..gate = Completer<LearnCard>();
    final editor = CardEditorController(repo, deckId: repo.latest.deckId, initial: repo.latest);
    editor.frontTitle = 'Private input';
    final result = editor.save(publish: true);
    editor.dispose();
    repo.gate!.complete(repo.latest);
    expect(await result, isNull);
    expect(editor.source, isNull);
    expect(editor.frontTitle, isEmpty);
  });
  testWidgets('narrow large-text editor exposes save actions and retains input on errors', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = EditorRepository()..conflict = true;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: CardEditorPage(repository: repo, deckId: repo.latest.deckId, initial: repo.latest, canEdit: true),
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('card-front')), 'My retained question');
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('card-save'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.calls.single.card.front.title, 'My retained question');
    expect(find.textContaining('This was also changed somewhere else'), findsOneWidget);
    expect(find.text('My retained question'), findsOneWidget);
    await tester.ensureVisible(find.text('Keep mine'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('read-only learners have report access without authoring actions', (tester) async {
    final repo = EditorRepository();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CardEditorPage(repository: repo, deckId: repo.latest.deckId, initial: repo.latest, canEdit: false),
      ),
    );
    expect(find.byKey(const ValueKey('card-save')), findsNothing);
    expect(find.byKey(const ValueKey('card-study')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('card-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('delete-card')), findsNothing);
    expect(find.byKey(const ValueKey('card-history')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('card-report')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('card-report-text')), 'The accent is missing');
    await tester.pump();
    // 没能发出时，写过的内容还在，再点一次就行。
    repo.reportFails = true;
    await tester.tap(find.byKey(const ValueKey('card-report-send')));
    await tester.pumpAndSettle();
    expect(repo.reported, isEmpty);
    repo.reportFails = false;
    await tester.tap(find.byKey(const ValueKey('card-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('card-report')));
    await tester.pumpAndSettle();
    expect(find.text('The accent is missing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('card-report-send')));
    await tester.pumpAndSettle();
    expect(repo.reported, ['The accent is missing']);
    expect(find.text('The problem was recorded.'), findsOneWidget);
  });
}

class PagedEditorRepository extends EditorRepository {
  PagedEditorRepository(this.count);
  final int count;
  final List<int> offsets = [], cursors = [];
  @override
  Future<List<ContentReport>> reports(String id, {int offset = 0}) async {
    offsets.add(offset);
    return List.generate(
      count,
      (i) => ContentReport(
        id: 'report-${i + 1}',
        cardId: id,
        userId: 'reporter',
        observedRevision: 1,
        evidenceAvailable: true,
        text: 'Issue ${i + 1}',
        sources: const [],
        createdAt: DateTime.utc(2026),
        correctedRevision: i < 100 ? 2 : null,
      ),
    ).skip(offset).take(50).toList();
  }

  @override
  Future<List<CardRevision>> revisions(String id, {int before = 4294967296}) async {
    cursors.add(before);
    return List.generate(
      count,
      (i) => CardRevision(
        revision: 100 + count - i,
        card: LearnCard.fromJson({
          ...latest.toJson(),
          'front': {'title': 'Historical ${i + 1}', 'blocks': []},
        }),
      ),
    ).where((r) => r.revision < before).take(50).toList();
  }
}
