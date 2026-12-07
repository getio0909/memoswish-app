import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/community/catalog_screen.dart';
import 'package:memoswish/presentation/community/community_providers.dart';
import 'package:memoswish/presentation/community/preference_tile.dart';
import 'package:memoswish/presentation/community/preview_card.dart';
import 'package:memoswish/presentation/community/publish_sheet.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

class _Community extends Fake implements CommunityRepository {
  bool own = false;
  bool followed = true;
  final calls = <String>[];
  final proposal = CommunityProposalPreview.fromJson(loadFixture('community-proposal-preview.json'));
  final deck = PublicDeckDetail.fromJson(loadFixture('public-deck-detail.json'));
  @override
  Future<AnonymousCommunityFeed> anonymousFeed({String? cursor}) async {
    calls.add('guest');
    final p = AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first;
    return AnonymousCommunityFeed(items: [p, p]);
  }

  @override
  Future<AccountFeedPreferences> preferences() async {
    calls.add('get');
    return AccountFeedPreferences(onlyOwnKnowledge: own);
  }

  @override
  Future<AccountFeedPreferences> setPreferences(bool onlyOwn) async {
    calls.add('patch');
    own = onlyOwn;
    return AccountFeedPreferences(onlyOwnKnowledge: own);
  }

  @override
  Future<PublicCatalogPage> catalog(PublicCatalogQuery query) async {
    calls.add('catalog:${query.language}:${query.tag}');
    return PublicCatalogPage.fromJson(loadFixture('public-catalog-page.json'));
  }

  @override
  Future<CommunitySubscriptionsPage> subscriptions({String? cursor}) async => CommunitySubscriptionsPage(
    items: followed ? CommunitySubscriptionsPage.fromJson(loadFixture('community-subscriptions-page.json')).items : [],
  );
  @override
  Future<void> subscribe(CommunitySubscription command) async {
    calls.add('subscribe:${command.publicDeckId}:${command.subscribed}');
    followed = command.subscribed;
  }

  @override
  Future<PublicDeckDetail> detail(String id) async => deck;
  @override
  Future<void> hide(CommunityHide command) async {
    throw const ApiException(statusCode: 501, code: 'not_available', message: 'Unavailable');
  }

  @override
  Future<CommunityForkReceipt> fork(CommunityFork command) async {
    calls.add('fork:${command.publicDeckId}:${command.publicVersion}');
    return CommunityForkReceipt(
      publicDeckId: command.publicDeckId,
      publicVersion: command.publicVersion,
      deckId: 'copy',
    );
  }

  @override
  Future<CommunityAuthorProfile> profile() async =>
      CommunityAuthorProfile(author: proposal.snapshot.attribution.author);
  @override
  Future<void> rememberAuthor(String pseudonym) async {
    calls.add('remember:$pseudonym');
  }

  @override
  Future<List<CommunityProposalPreview>> pending() async => [];
  @override
  Future<CommunityProposalPreview> propose(CommunityProposalRequest request) async {
    calls.add('propose:${request.sourceDeckId}:${request.cards.length}');
    return proposal;
  }

  @override
  Future<PublicDeckDetail> approve(CommunityApproval approval) async {
    calls.add('approve:${approval.proposalId}:${approval.snapshotDigest.value}');
    return deck;
  }
}

class _Sessions extends SessionController {
  _Sessions(this.initial);
  final Session? initial;
  @override
  Session? build() => initial;
  @override
  Future<List<MembershipSummary>> memberships() async => [
    const MembershipSummary(tenantId: 'one', name: 'Workspace', role: 'owner'),
  ];
}

final _deck = Deck.fromJson({...loadFixture('deck.json'), 'revision': 2});

class _Feed extends FakeFeedRepository {
  _Feed(super.pages) : super(decks: [_deck]);
  @override
  Future<RepositoryResult<DeckPack>> exportDeck(String id) async => liveResult(
    DeckPack(deck: _deck, cards: [LearnCard.fromJson(loadFixture('card.json'))], exportedAt: DateTime.utc(2026)),
  );
}

void main() {
  late SharedPreferences prefs;
  late _Community repo;
  late Session session;
  late _Feed feed;
  final clock = FakeClock();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    repo = _Community();
    final original = opaque(clock, workspace: true);
    final cred = original.workspaceCredentials!.response;
    session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://example.com/instance',
      serverInfo: original.serverInfo,
      accountCredentials: original.accountCredentials,
      workspaceCredentials: SessionCredential.issue(
        SessionResponse.fromJson({
          ...cred.toJson(),
          'workspace': {...cred.workspace!.toJson(), 'role': 'owner'},
        }),
        clock.nowUtc(),
      ),
    );
    feed = _Feed([CommunityFeedPage(MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json')))]);
  });
  Future<ProviderContainer> show(
    WidgetTester tester,
    Widget home, {
    bool guest = false,
    GuestIntent? intent,
    String? previousServer,
  }) async {
    final players = FakePlayerFactory();
    final c = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(() => _Sessions(guest ? null : session)),
        sessionRestorationProvider.overrideWith((ref) async {}),
        publicServerUrlProvider.overrideWithValue('https://example.com/instance'),
        guestRepositoryProvider.overrideWithValue(repo),
        communityRepositoryProvider.overrideWithValue(repo),
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: guest ? null : session)),
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              SessionApi(SessionNetwork(), baseUrl: url, mode: mode, accessToken: accessToken),
        ),
        feedRepositoryProvider.overrideWithValue(feed),
        feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
        feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        audioPlayerFactoryProvider.overrideWithValue(() => players.call),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
      ],
    );
    addTearDown(c.dispose);
    if (intent != null) c.read(pendingCommunityIntentProvider.notifier).set(intent);
    if (previousServer != null) await c.read(sessionStoreProvider).saveLastServerUrl(previousServer);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('first run restores guest position locally and gates a fork at public sign-in', (tester) async {
    final c = await show(tester, const RootGate(), guest: true);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.byType(ConnectScreen), findsNothing);
    await tester.fling(find.byType(PageView), const Offset(0, -550), 1400);
    await tester.pumpAndSettle();
    expect(prefs.getKeys().any((k) => k.contains('.community.position.')), isTrue);
    expect(c.read(feedbackUploaderProvider.exists), isFalse);
    await tester.tap(find.text('Add to my learning').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(ConnectScreen), findsOneWidget);
    expect(c.read(pendingCommunityIntentProvider)?.action, CommunityAction.add);
    expect(repo.calls, ['guest']);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsOneWidget);
    expect(c.read(pendingCommunityIntentProvider), isNull);
  });
  testWidgets('returning signed-out visitor can choose the anonymous feed from server selection', (tester) async {
    await show(tester, const RootGate(), guest: true, previousServer: 'https://example.com/private');
    expect(find.byType(ConnectScreen), findsOneWidget);
    expect(repo.calls, isEmpty);
    await tester.tap(find.text('Community'));
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsOneWidget);
    expect(repo.calls, ['guest']);
  });
  testWidgets('community agent shortcut opens workspace help for the mounted instance', (tester) async {
    await show(
      tester,
      const FeedScreen(),
      intent: (server: session.baseUrl, action: CommunityAction.agent, deckId: null, version: null),
    );
    expect(find.text('AI agents / MCP'), findsOneWidget);
    expect(find.text('https://example.com/instance/mcp'), findsOneWidget);
  });
  for (final sameServer in [true, false]) {
    testWidgets('guest intent is consumed only on its original instance: same=$sameServer', (tester) async {
      final c = await show(
        tester,
        const FeedScreen(),
        intent: (
          server: sameServer ? session.baseUrl : 'https://example.com/another',
          action: CommunityAction.follow,
          deckId: 'deck',
          version: 2,
        ),
      );
      expect(repo.calls.contains('subscribe:deck:true'), sameServer);
      expect(c.read(pendingCommunityIntentProvider), isNull);
    });
  }
  testWidgets('mixed preview has no outbox event and a confirmed own-only setting clears the viewport', (tester) async {
    final c = await show(tester, const FeedScreen());
    final before = c.read(feedControllerProvider);
    expect(
      find.byType(PageView),
      findsOneWidget,
      reason: '${before.lifecycle} ${before.error} ${feed.requests} ${repo.calls}',
    );
    await tester.fling(find.byType(PageView), const Offset(0, -550), 1800);
    await tester.pumpAndSettle();
    expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
    expect(c.read(feedControllerProvider.notifier).tracker.isActive, isFalse);
    expect(c.read(feedControllerProvider).emittedFeedback, 1);
    await tester.tap(find.text('Show answer'));
    await tester.pump();
    await c.read(communityPreferenceProvider.notifier).save(true);
    await tester.pumpAndSettle();
    expect(find.byType(CommunityPreviewCard), findsNothing);
    expect(c.read(communityVisibleProvider), isFalse);
    expect(c.read(feedControllerProvider).emittedFeedback, 1);
    expect(repo.calls, contains('patch'));
  });
  testWidgets('a second client reads the account setting and writes its next value', (tester) async {
    repo.own = true;
    await show(tester, const Scaffold(body: CommunityPreferenceTile()));
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(repo.own, isFalse);
    expect(repo.calls, ['get', 'patch']);
  });
  testWidgets('catalog applies filters, opens the version, follows, forks, and tolerates missing moderation', (
    tester,
  ) async {
    await show(tester, const CommunityCatalogScreen());
    await tester.enterText(find.byType(TextField).first, 'en');
    await tester.enterText(find.byType(TextField).last, 'geometry');
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('catalog:en:geometry'));
    expect(find.text('New version'), findsOneWidget);
    await tester.tap(find.text('Squares'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unfollow deck'));
    await tester.pumpAndSettle();
    expect(repo.followed, isFalse);
    await tester.tap(find.text('Add to my learning'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('fork:public-deck-7:2'));
    expect(find.text('Added to your learning'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Hide deck'), 250);
    await tester.tap(find.text('Hide deck').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('This feature is unavailable on this server.'), findsOneWidget);
  });
  testWidgets('publishing remembers the author and approves only after explicit review of the staged snapshot', (
    tester,
  ) async {
    await show(tester, const Scaffold(body: PublishSheet()));
    expect(find.text('Paper Kite'), findsOneWidget);
    final stage = find.widgetWithText(FilledButton, 'Review public snapshot');
    expect(tester.widget<FilledButton>(stage).onPressed, isNull);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.ensureVisible(stage);
    await tester.tap(stage);
    await tester.pumpAndSettle();
    expect(repo.calls, contains('remember:Paper Kite'));
    await tester.scrollUntilVisible(find.text('Omitted from publication'), 200);
    expect(find.text('Omitted from publication'), findsOneWidget);
    final approve = find.widgetWithText(FilledButton, 'Agree and publish this version');
    await tester.scrollUntilVisible(approve, 150);
    expect(tester.widget<FilledButton>(approve).onPressed, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(approve);
    await tester.pumpAndSettle();
    expect(
      repo.calls.last,
      'approve:${repo.proposal.receipt.proposalId}:${repo.proposal.receipt.snapshotDigest.value}',
    );
    expect(find.text('Copy link'), findsOneWidget);
  });
}
