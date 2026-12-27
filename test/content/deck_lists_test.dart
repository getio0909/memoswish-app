import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/storage/deck_files.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/repositories/content_repository.dart';
import 'package:memoswish/presentation/community/community_providers.dart';
import 'package:memoswish/presentation/content/card_editor.dart';
import 'package:memoswish/presentation/content/content_providers.dart';
import 'package:memoswish/presentation/content/content_screen.dart';
import 'package:memoswish/presentation/content/deck_sheet.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

Deck _deck(String id, String title, int count) =>
    Deck.fromJson({...loadFixture('deck.json'), 'id': id, 'title': title, 'card_count': count});

LearnCard _card(String id, String deck, String front, String back, {int revision = 1}) => LearnCard.fromJson({
  'id': id,
  'deck_id': deck,
  'language': 'en-US',
  'front': {'title': front, 'blocks': <Object?>[]},
  'back': {'title': back, 'blocks': <Object?>[]},
  'revision': revision,
  'created_at': '2026-12-01T00:00:00Z',
  'updated_at': '2026-12-01T00:00:00Z',
});

/// 在内存里保存两个卡组；行为与服务端相同，只实现这些测试用到的部分。
class _Decks implements ContentRepository {
  final all = [_deck('animals', 'Animals', 12), _deck('plants', 'Plants', 0)];
  late final stored = [for (var i = 0; i < 12; i++) _card('card-$i', 'animals', 'animal $i', 'back $i')];
  final batches = <(String, DeckCardsAdd)>[];
  final queries = <String>[];
  final saves = <CardSave>[];
  int failAfter = -1;
  Object? exportError;

  @override
  Future<List<Deck>> decks() async => [
    for (final deck in all) _deck(deck.id, deck.title, stored.where((card) => card.deckId == deck.id).length),
  ];

  @override
  Future<List<LearnCard>> cards(String deckId, {int offset = 0, String query = ''}) async {
    queries.add(query);
    return stored
        .where((card) => card.deckId == deckId && '${card.front.title} ${card.back.title}'.contains(query))
        .skip(offset)
        .take(50)
        .toList();
  }

  @override
  Future<List<LearnCard>> allCards(String deckId) async => stored.where((card) => card.deckId == deckId).toList();

  @override
  Future<DeckCardsAdded> addCards(String deckId, DeckCardsAdd input) async {
    if (batches.length == failAfter) throw const NetworkException('offline');
    batches.add((deckId, input));
    final known = {for (final card in stored) (card.deckId, card.front.title, card.back.title)};
    var added = 0;
    for (final card in input.cards) {
      if (!known.add((deckId, card.front.title, card.back.title))) continue;
      stored.add(_card('new-${stored.length}', deckId, card.front.title, card.back.title));
      added++;
    }
    final deck = (await decks()).firstWhere((deck) => deck.id == deckId);
    return DeckCardsAdded(added: added, skipped: input.cards.length - added, deck: deck);
  }

  @override
  Future<LearnCard> save(CardSave command) async {
    saves.add(command);
    final draft = command.card;
    final card = _card(draft.id!, draft.deckId, draft.front.title, draft.back.title, revision: 3);
    stored[stored.indexWhere((item) => item.id == card.id)] = card;
    return card;
  }

  /// 以前的版本；默认只有文字不同。
  LearnCard earlier = _card('card-1', 'animals', 'older front', 'older back', revision: 0);

  @override
  Future<List<CardRevision>> revisions(String id, {int before = 4294967296}) async => [
    CardRevision(revision: 1, card: _card(id, 'animals', 'animal 1', 'back 1')),
    CardRevision(revision: 0, card: earlier),
  ];

  @override
  Future<PortableDeckPack> exportPortable(String deckId) async => throw exportError!;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Files implements DeckFileTransfer {
  DeckFile? next;
  final shared = <(String, List<int>)>[];
  @override
  Future<DeckFile?> pick() async => next;
  @override
  Future<bool> share(String fileName, List<int> bytes) async {
    shared.add((fileName, bytes));
    return true;
  }
}

final s = lookupAppLocalizations(const Locale('en'));

Future<void> _open(
  WidgetTester tester,
  _Decks repository, {
  DeckFileTransfer? files,
  String? protocol,
  LearnCard? card,
}) async {
  final session = Session(
    mode: ConnectionMode.selfHosted,
    baseUrl: 'https://learn.example',
    serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': ?protocol}),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
        contentRepositoryProvider.overrideWithValue(repository),
        deckFileTransferProvider.overrideWithValue(files ?? _Files()),
        publishedDecksProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Text('behind')),
      ),
    ),
  );
  unawaited(
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push<void>(MaterialPageRoute<void>(builder: (_) => ContentScreen(initialCard: card))),
  );
  await tester.pumpAndSettle();
  if (card == null) await _tap(tester, find.text('Animals'));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _menu(WidgetTester tester, String menu, String action) async {
  await _tap(tester, find.byKey(ValueKey(menu)));
  await _tap(tester, find.byKey(ValueKey(action)));
}

void main() {
  testWidgets('a list goes into the open deck in batches and skips cards it has', (tester) async {
    final repository = _Decks()..failAfter = 1;
    await _open(tester, repository);
    await _menu(tester, 'deck-menu', 'deck-add-list');
    expect(find.byKey(const ValueKey('deck-title')), findsNothing);
    final lines = ['animal 0 - back 0', for (var i = 0; i < 250; i++) 'word $i - meaning $i'];
    await tester.enterText(find.byKey(const ValueKey('word-list')), lines.join('\n'));
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('import-study')));
    // 第二批断网：留在这一页，原样重试。
    expect(repository.batches, hasLength(1));
    expect(find.byKey(const ValueKey('word-list')), findsOneWidget);
    repository.failAfter = -1;
    await _tap(tester, find.byKey(const ValueKey('import-study')));

    expect(repository.batches.map((batch) => batch.$2.cards.length), [200, 200, 51]);
    expect(repository.batches.every((batch) => batch.$1 == 'animals' && batch.$2.publish), isTrue);
    expect(repository.stored.where((card) => card.deckId == 'animals'), hasLength(262));
    expect(find.text('${s.contentListAdded(51)} ${s.contentListSkipped(200)}'), findsOneWidget);
    expect(find.text('animal 0'), findsOneWidget);
  });

  testWidgets('a pasted list can go to a deck picked on the page, and a file too', (tester) async {
    final repository = _Decks();
    final files = _Files()..next = DeckFile('fruit.apkg', utf8.encode('x'));
    await _open(tester, repository, files: files);
    await _menu(tester, 'deck-menu', 'deck-add-list');
    await _tap(tester, find.byKey(const ValueKey('list-choose-file')));
    expect(find.text(s.contentListOnly), findsOneWidget);
    files.next = DeckFile('fruit.csv', utf8.encode('Front,Back\nApfel,apple\n'));
    await _tap(tester, find.byKey(const ValueKey('list-choose-file')));
    expect(find.text(s.contentListOnly), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('list-target')));
    await _tap(tester, find.text('Plants'));
    await _tap(tester, find.byKey(const ValueKey('import-draft')));
    expect(repository.batches.single.$1, 'plants');
    expect(repository.batches.single.$2.publish, isFalse);
    expect(find.text('Plants'), findsOneWidget);
    expect(find.text('Apfel'), findsOneWidget);
  });

  testWidgets('a deck can be searched and the search is forgotten on leaving', (tester) async {
    final repository = _Decks();
    await _open(tester, repository);
    await tester.enterText(find.byKey(const ValueKey('deck-search')), 'back 11');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(repository.queries, ['', 'back 11']);
    expect(find.text('animal 11'), findsOneWidget);
    expect(find.text('animal 1'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('deck-search')), 'nothing');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text(s.libraryNoMatch), findsOneWidget);
    // 清空以后，重新读取的途中查找框也不离开。
    await tester.enterText(find.byKey(const ValueKey('deck-search')), '');
    await tester.pump();
    expect(find.byKey(const ValueKey('deck-search')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('deck-search')), 'nothing');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    // 没有结果时仍然可以学习和添加卡片。
    expect(find.byKey(const ValueKey('deck-study')), findsOneWidget);
    await _tap(tester, find.byType(BackButton).last);
    await _tap(tester, find.text('Animals'));
    expect(repository.queries.last, '');
    expect(find.text('animal 0'), findsOneWidget);
  });

  testWidgets('older servers offer neither search nor adding a list', (tester) async {
    await _open(tester, _Decks(), protocol: '2.43.0');
    expect(find.byKey(const ValueKey('deck-search')), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('deck-menu')));
    expect(find.byKey(const ValueKey('deck-add-list')), findsNothing);
    expect(find.byKey(const ValueKey('export-sheet')), findsOneWidget);
  });

  testWidgets('a card moves to another deck with what was just typed', (tester) async {
    final repository = _Decks();
    await _open(tester, repository);
    await _tap(tester, find.text('animal 1'));
    await tester.enterText(find.byKey(const ValueKey('card-back')), 'new back');
    await _menu(tester, 'card-menu', 'move-card');
    expect(find.text('Animals'), findsNothing);
    await _tap(tester, find.text('Plants'));
    final draft = repository.saves.single.card;
    expect((draft.id, draft.deckId, draft.expectedRevision), ('card-1', 'plants', 1));
    expect(draft.back.title, 'new back');
    expect(find.text(s.contentMoved('Plants')), findsOneWidget);
    expect(find.text('animal 0'), findsOneWidget);
    expect(find.text('animal 1'), findsNothing);
  });

  testWidgets('moving a card opened on its own returns to where it came from', (tester) async {
    final repository = _Decks();
    await _open(tester, repository, card: repository.stored.first);
    await _menu(tester, 'card-menu', 'move-card');
    await _tap(tester, find.text('Plants'));
    expect(find.text('behind'), findsOneWidget);
    expect(find.text(s.contentMoved('Plants')), findsOneWidget);
  });

  testWidgets('an earlier version fills the form and is only kept on saving', (tester) async {
    final repository = _Decks();
    await _open(tester, repository);
    await _tap(tester, find.text('animal 1'));
    await _menu(tester, 'card-menu', 'card-history');
    expect(find.byKey(const ValueKey(('use-version', 1))), findsNothing);
    await _tap(tester, find.byKey(const ValueKey(('use-version', 0))));
    expect(find.widgetWithText(TextField, 'older front'), findsOneWidget);
    expect(repository.saves, isEmpty);
    await _tap(tester, find.byKey(const ValueKey('card-save')));
    final draft = repository.saves.single.card;
    expect((draft.front.title, draft.back.title, draft.expectedRevision), ('older front', 'older back', 1));
  });

  testWidgets('an earlier version that differs outside the text boxes counts as an unsaved change', (tester) async {
    final repository = _Decks();
    final old = _card('card-1', 'animals', 'animal 1', 'back 1', revision: 0).toJson();
    repository.earlier = LearnCard.fromJson({
      ...old,
      'back': {...(old['back']! as Map<String, dynamic>), 'subtitle': 'noun'},
    });
    await _open(tester, repository);
    await _tap(tester, find.text('animal 1'));
    final editor = tester.state<CardEditorPageState>(find.byType(CardEditorPage));
    expect(editor.dirty, isFalse);
    await _menu(tester, 'card-menu', 'card-history');
    await _tap(tester, find.byKey(const ValueKey(('use-version', 0))));
    expect(editor.dirty, isTrue);
    await _tap(tester, find.byKey(const ValueKey('card-save')));
    expect(repository.saves.single.card.back.subtitle, 'noun');
  });

  testWidgets('a deck is saved as a spreadsheet, and a deck too big for one file says so', (tester) async {
    final repository = _Decks()
      ..exportError = const ApiException(
        statusCode: 501,
        code: 'unsupported',
        message: 'portable DeckPack exceeds 500 cards',
      );
    final files = _Files();
    await _open(tester, repository, files: files);
    await _menu(tester, 'deck-menu', 'export-sheet');
    final (name, bytes) = files.shared.single;
    expect(name, 'Animals.csv');
    // Excel 靠开头的标记认出 UTF-8。
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    expect(utf8.decode(bytes), startsWith('Front,Back\r\nanimal 0,back 0\r\n'));
    await _menu(tester, 'deck-menu', 'export-deck');
    expect(find.text(s.contentExportTooBig), findsOneWidget);
  });

  test('a title stays in the spreadsheet unless the text repeats it', () {
    final card = LearnCard.fromJson({
      ..._card('c', 'd', '', '').toJson(),
      'front': const CardFace(
        title: 'app',
        blocks: [TextBlock(text: 'apple pie')],
      ).toJson(),
      'back': const CardFace(
        title: 'one',
        blocks: [TextBlock(text: 'one\ntwo')],
      ).toJson(),
    });
    expect(cardsCsv([card], front: 'F', back: 'B'), '\uFEFFF,B\r\n"app\napple pie","one\ntwo"\r\n');
  });

  test('a spreadsheet file reads back as the same cards', () {
    final entries = [
      (front: 'plain', back: 'words'),
      (front: 'with, comma', back: 'and "quotes"'),
      (front: 'one line\nand another', back: '- dash\n=1+1'),
      (front: 'x' * 260, back: 'long front'),
    ];
    final cards = [
      for (final (i, card) in wordListCards(entries).indexed)
        LearnCard.fromJson({
          ..._card('c$i', 'd', '', '').toJson(),
          'front': card.front.toJson(),
          'back': card.back.toJson(),
        }),
    ];
    for (final (front, back) in [('Front', 'Back'), ('正面', '背面')]) {
      expect(parseDelimitedList(cardsCsv(cards, front: front, back: back)).entries, entries);
    }
  });
}
