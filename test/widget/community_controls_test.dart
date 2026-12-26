import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/community/community_controls_screen.dart';
import 'package:memoswish/presentation/community/owner_reports_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';

import '../support/fakes.dart';

class _Repository extends Fake implements CommunityRepository {
  final hidden = <String>{'deck-a', 'deck-b'};
  final blocked = <String>{'author-x'};
  final calls = <String>[];
  final reportCursors = <String?>[];
  Object? failure;

  @override
  Future<CommunityHiddenDecksPage> hiddenDecks({String? cursor}) async {
    calls.add('hidden:$cursor');
    final ids = hidden.toList()..sort();
    return cursor == null
        ? CommunityHiddenDecksPage(publicDeckIds: ids.take(1).toList(), nextCursor: ids.length > 1 ? 'next' : null)
        : CommunityHiddenDecksPage(publicDeckIds: ids.skip(1).toList(), titles: const {'deck-b': 'Kitchen Italian'});
  }

  @override
  Future<CommunityBlockedAuthorsPage> blockedAuthors({String? cursor}) async {
    calls.add('blocked:$cursor');
    return CommunityBlockedAuthorsPage(publicAuthorIds: blocked.toList(), pseudonyms: const {'author-x': 'Nettle'});
  }

  @override
  Future<void> hide(CommunityHide command) async {
    calls.add('hide:${command.publicDeckId}:${command.hidden}');
    if (failure case final error?) throw error;
    if (!command.hidden) hidden.remove(command.publicDeckId);
  }

  @override
  Future<void> block(CommunityBlock command) async {
    calls.add('block:${command.publicAuthorId}:${command.blocked}');
    if (!command.blocked) blocked.remove(command.publicAuthorId);
  }

  @override
  Future<CommunityCardReportsPage> ownerCardReports({String? cursor, int? limit}) async {
    reportCursors.add(cursor);
    final fixture = loadFixture('community-card-reports-page.json');
    if (cursor != null) {
      final group = asJsonMap((fixture['groups'] as List<Object?>).first);
      fixture['groups'] = [
        {
          ...group,
          'target': {...asJsonMap(group['target']), 'card_id': 'card-2'},
        },
      ];
    }
    final page = CommunityCardReportsPage.fromJson(fixture);
    return CommunityCardReportsPage(groups: page.groups, nextCursor: cursor == null ? 'more' : null);
  }
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('hidden decks and blocked authors page by cursor and can be restored', (tester) async {
    final repository = _Repository();
    var changes = 0;
    await tester.pumpWidget(_app(CommunityControlsPanel(repository: repository, onChanged: () => changes++)));
    await tester.pumpAndSettle();
    final s = await AppLocalizations.delegate.load(const Locale('en'));

    expect(find.text('deck-a'), findsOneWidget);
    expect(find.text('deck-b'), findsNothing);
    expect(find.text('Nettle'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('hidden-decks-more')));
    await tester.tap(find.byKey(const ValueKey('hidden-decks-more')));
    await tester.pumpAndSettle();
    expect(find.text('Kitchen Italian'), findsOneWidget);
    expect(find.byKey(const ValueKey('hidden-decks-more')), findsNothing);

    await tester.tap(find.widgetWithText(OutlinedButton, s.communityUnhide).first);
    await tester.pumpAndSettle();
    expect(repository.calls, contains('hide:deck-a:false'));
    expect(changes, 1);
    expect(find.text('deck-a'), findsNothing);

    final unblock = find.widgetWithText(OutlinedButton, s.communityUnblock);
    await tester.ensureVisible(unblock);
    await tester.tap(unblock);
    await tester.pumpAndSettle();
    expect(repository.calls, contains('block:author-x:false'));
    expect(changes, 2);
    expect(find.text(s.communityBlockedAuthorsEmpty), findsOneWidget);
  });

  testWidgets('showing a deck again keeps the loaded pages and the position', (tester) async {
    final repository = _Repository()
      ..hidden.clear()
      ..hidden.addAll([for (var i = 10; i < 50; i++) 'deck-$i']);
    await tester.pumpWidget(_app(CommunityControlsPanel(repository: repository)));
    await tester.pumpAndSettle();
    final s = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.tap(find.byKey(const ValueKey('hidden-decks-more')));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    final unhide = find.descendant(
      of: find.byWidgetPredicate((widget) => widget is Tooltip && widget.message == 'Show again: deck-30'),
      matching: find.text(s.communityUnhide),
    );
    await tester.ensureVisible(unhide);
    await tester.pumpAndSettle();
    final before = position.pixels;
    expect(before, greaterThan(500));
    repository.calls.clear();

    repository.failure = const NetworkException('offline');
    await tester.tap(unhide);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(unhide, findsOneWidget);
    expect(position.pixels, before);

    repository.failure = null;
    await tester.tap(unhide);
    await tester.pumpAndSettle();
    expect(find.text('deck-30'), findsNothing);
    expect(find.text('deck-31'), findsOneWidget);
    expect(position.pixels, before);
    expect(repository.calls, ['hide:deck-30:false', 'hide:deck-30:false']);
  });

  testWidgets('owner card reports show grouped reasons and load the next page', (tester) async {
    final repository = _Repository();
    await tester.pumpWidget(_app(OwnerCardReportsPanel(repository: repository)));
    await tester.pumpAndSettle();
    final s = await AppLocalizations.delegate.load(const Locale('en'));

    expect(find.text(s.communityReportedCard(1, 2)), findsOneWidget);
    expect(find.text('${s.cardReportIncorrect} · 2'), findsOneWidget);
    expect(find.text('public-deck-7'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('owner-reports-more')));
    await tester.tap(find.byKey(const ValueKey('owner-reports-more')));
    await tester.pumpAndSettle();
    expect(repository.reportCursors, [null, 'more']);
    expect(find.text(s.communityReportedCard(1, 2)), findsOneWidget);
    expect(find.text(s.communityReportedCard(2, 2)), findsOneWidget);
    expect(find.byKey(const ValueKey('owner-reports-more')), findsNothing);
  });
}
