import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/feedback/feedback_uploader.dart';
import 'package:memoswish/engine/library/library_coordinator.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/app_localizations_en.dart';
import 'package:memoswish/presentation/library/library_screen.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/library_fakes.dart';

void main() {
  for (final language in ['zh', 'en']) {
    testWidgets('library $language at 200 percent has explicit favorite and real disposition', (tester) async {
      var readers = 0;
      final repo = LibraryFake()..control = const LearnerCardControl(cardId: 'card', revision: 1, suspended: true);
      final favorites = FavoriteMemory()
        ..values['card'] = const FavoriteState(cardId: 'card', starred: false, revision: 0);
      final coordinator = LibraryCoordinator(
        repository: repo,
        store: favorites,
        newId: () => 'operation-${favorites.queue.length}-${repo.commands.length}',
      );
      final clock = FakeClock();
      final feedback = FakeFeedbackRepository();
      final uploader = FeedbackUploader(
        repository: feedback,
        store: MemoryFeedbackQueueStore(),
        clock: clock,
        scheduler: ManualScheduler(clock),
        clientId: 'widget',
        flushFavorites: coordinator.flush,
      );
      final sessions = MemorySessionStore()
        ..session = Session(
          mode: ConnectionMode.selfHosted,
          baseUrl: 'http://local.example',
          serverInfo: ServerInfo.fromJson({
            ...loadFixture('server-info.json'),
            'features': ['personal-library-v1'],
          }),
        );
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(sessions),
          libraryRepositoryProvider.overrideWithValue(repo),
          libraryCoordinatorProvider.overrideWithValue(coordinator),
          feedbackUploaderProvider.overrideWithValue(uploader),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        ],
      );
      addTearDown(container.dispose);
      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              locale: Locale(language),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: LibraryScreen(
                onReaderOpened: () {
                  readers++;
                  return () {
                    readers--;
                  };
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(repo.reads, 1);
        await tester.ensureVisible(find.text('front card'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('front card'));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderScreen), findsOneWidget);
        expect(readers, 1);
        Navigator.of(tester.element(find.byType(ReaderScreen))).pop();
        await tester.pumpAndSettle();
        expect(readers, 0);
        expect(find.textContaining(language == 'zh' ? '已隐藏，需手动恢复' : 'Hidden until you bring it back'), findsOneWidget);
        expect(find.byIcon(Icons.favorite_border), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byIcon(Icons.favorite_border));
        await tester.pumpAndSettle();
        Focus.of(tester.element(find.byIcon(Icons.favorite_border))).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(favorites.values['card']!.starred, true);
        expect(find.byIcon(Icons.favorite), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(favorites.values['card']!.starred, false);
        expect(repo.commands.map((c) => c.desiredState), [true, false]);
        expect(feedback.batches, isEmpty);
        expect(uploader.pendingCount, 0);

        final history = find.text(language == 'zh' ? '复习历史' : 'History');
        await tester.ensureVisible(history);
        await tester.pumpAndSettle();
        await tester.tap(history);
        await tester.pumpAndSettle();
        expect(find.textContaining(language == 'zh' ? '送达太晚，未计入' : 'Arrived too late, not counted'), findsOneWidget);
        expect(find.textContaining(language == 'zh' ? '已隐藏，需手动恢复' : 'Hidden until you bring it back'), findsOneWidget);
        await container.read(sessionResourcesProvider).retire();
        await tester.pumpAndSettle();
        expect(find.text('archived'), findsNothing);
      } finally {
        await uploader.dispose();
      }
    });
  }
  testWidgets('cards appear before their saved marks are written to the device', (tester) async {
    final store = _SlowFavorites();
    final sessions = MemorySessionStore()
      ..session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'http://local.example',
        serverInfo: ServerInfo.fromJson({
          ...loadFixture('server-info.json'),
          'features': ['personal-library-v1'],
        }),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(sessions),
          libraryRepositoryProvider.overrideWithValue(_TwoPages()),
          feedbackQueueStoreProvider.overrideWithValue(store),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LibraryScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('front one'), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsNothing);

    // 前一页还没写完就翻页，前一页的收藏也要对上。
    await tester.tap(find.text(AppLocalizationsEn().libraryNext));
    await tester.pump();
    await tester.pump();
    expect(find.text('front three'), findsOneWidget);

    // 本机还有没上传的收藏，写完以后以它为准。
    for (final id in ['one', 'two', 'three']) {
      store.values[id] = FavoriteState(cardId: id, starred: true, revision: 1);
    }
    store.written.complete();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite), findsNWidgets(3));
  });
  testWidgets('old capability never issues a library request', (tester) async {
    final repo = LibraryFake();
    final sessions = MemorySessionStore()
      ..session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'http://local.example',
        serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(sessions),
          libraryRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: LibraryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.reads, 0);
  });
  testWidgets('a new search never reuses the page mark of the old one', (tester) async {
    final repo = LibraryFake()..nextCursor = 'page-2';
    final sessions = MemorySessionStore()
      ..session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'http://local.example',
        serverInfo: ServerInfo.fromJson({
          ...loadFixture('server-info.json'),
          'features': ['personal-library-v1'],
        }),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(sessions),
          libraryRepositoryProvider.overrideWithValue(repo),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LibraryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final more = find.text(AppLocalizationsEn().libraryNext);
    expect(more, findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ho');
    await tester.pump();
    expect(more, findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect((repo.queries.last.query, repo.queries.last.cursor), ('ho', null));
    expect(more, findsOneWidget);
  });

  testWidgets('a card opens for editing or shows its deck, from the list and from the history', (tester) async {
    final repo = LibraryFake();
    final opened = <(String?, String?)>[];
    final sessions = MemorySessionStore()
      ..session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'http://local.example',
        serverInfo: ServerInfo.fromJson({
          ...loadFixture('server-info.json'),
          'features': ['personal-library-v1'],
        }),
      );
    var studying = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(sessions),
          libraryRepositoryProvider.overrideWithValue(repo),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LibraryScreen(
                    onOpenContent: ({card, deckId}) async {
                      opened.add((card?.id, deckId));
                      return studying;
                    },
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('front card'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reader-edit')));
    await tester.pumpAndSettle();
    expect(opened, [('card', null)]);
    // 回到原来的清单，只重新读取这一张。
    expect(repo.queries.last.cardId, 'card');
    expect(find.text('front card'), findsOneWidget);

    await tester.tap(find.text('front card'));
    await tester.pumpAndSettle();
    studying = true;
    await tester.tap(find.byKey(const ValueKey('reader-deck')));
    await tester.pumpAndSettle();
    expect(opened.last, (null, testCard('card').deckId));
    expect(find.text('open'), findsOneWidget);
  });
}

class _SlowFavorites extends MemoryFeedbackQueueStore with FavoriteMemory {
  final written = Completer<void>();
  @override
  Future<void> cacheFavorite(FavoriteState state) => written.future;
}

class _TwoPages extends LibraryFake {
  @override
  Future<LibraryPage> library(LibraryQuery q) async => LibraryPage(
    nextCursor: q.cursor == null ? 'page-2' : null,
    items: [
      for (final id in q.cursor == null ? ['one', 'two'] : ['three'])
        LibraryEntry(
          card: testCard(id),
          favorite: FavoriteState(cardId: id, starred: false, revision: 0),
        ),
    ],
  );
}
