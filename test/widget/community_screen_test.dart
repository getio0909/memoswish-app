import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/feed/widgets/card_metadata.dart';
import 'package:memoswish/presentation/feed/widgets/deep_explain_drawer.dart';
import 'package:memoswish/presentation/feed/widgets/feed_header.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

class _Community extends Fake implements CommunityRepository {
  bool own = false;
  bool followed = true;
  bool emptyCatalog = false;
  CommunityPreview? guestPreview;
  PublicCatalogPage? catalogPage;
  PublicCatalogPage? nextCatalogPage;
  final catalogCursors = <String?>[];
  final calls = <String>[];
  final pendingProposals = <CommunityProposalPreview>[];
  final proposal = CommunityProposalPreview.fromJson(loadFixture('community-proposal-preview.json'));
  PublicDeckDetail deck = PublicDeckDetail.fromJson(loadFixture('public-deck-detail.json'));
  @override
  Future<AnonymousCommunityFeed> anonymousFeed({String? cursor}) async {
    calls.add('guest');
    final p = guestPreview ?? AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first;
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
    catalogCursors.add(query.cursor);
    if (query.cursor != null) return nextCatalogPage ?? const PublicCatalogPage(items: []);
    if (emptyCatalog) return const PublicCatalogPage(items: []);
    return catalogPage ?? PublicCatalogPage.fromJson(loadFixture('public-catalog-page.json'));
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
  Future<PublicDeckDetail> detail(String id) async {
    calls.add('detail:$id');
    return deck;
  }

  @override
  Uri shareLink(String id) {
    final api = SessionApi(SessionNetwork(), baseUrl: 'https://example.com/instance');
    try {
      return CommunityRepository(api).shareLink(id);
    } finally {
      api.close();
    }
  }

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
  Future<List<CommunityProposalPreview>> pending() async => pendingProposals;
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
  bool offline = false;
  CommunityDeckNotice? notice;
  CardExplanation? explanation;
  @override
  Future<RepositoryResult<CardExplanation>> explainCard(LearnCard card, {String? question, String? locale}) async {
    final result = explanation;
    if (result == null) return super.explainCard(card, question: question, locale: locale);
    return liveResult(result);
  }

  final exports = <String>[];
  @override
  Future<RepositoryResult<DeckPack>> exportDeck(String id) async {
    exports.add(id);
    if (offline) return const Failed(NetworkException('Offline'), StackTrace.empty);
    return liveResult(
      DeckPack(
        deck: _deck,
        cards: [LearnCard.fromJson(loadFixture('card.json'))],
        exportedAt: DateTime.utc(2026),
        communityNotice: notice,
      ),
    );
  }
}

void main() {
  late SharedPreferences prefs;
  late _Community repo;
  late Session session;
  late _Feed feed;
  late List<Uri> openedLinks;
  final clock = FakeClock();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    repo = _Community();
    openedLinks = [];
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
    String locale = 'en',
    double textScale = 1,
  }) async {
    final players = FakePlayerFactory();
    final c = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(() => _Sessions(guest ? null : session)),
        sessionRestorationProvider.overrideWith((ref) async {}),
        publicServerUrlProvider.overrideWithValue('https://example.com/instance'),
        guestRepositoryProvider.overrideWithValue(repo),
        communityRepositoryProvider.overrideWithValue(repo),
        communityShareLauncherProvider.overrideWithValue((uri) async {
          openedLinks.add(uri);
          return true;
        }),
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
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return c;
  }

  const origin = CommunityFork(publicDeckId: 'public-deck-7', publicVersion: 2);
  const source = 'https://example.com/instance/c/public-deck-7';
  // 由 Rust 序列化契约夹具内的原始署名并计算 SHA-256。
  const digest = 'f70a2030c0d73abfbf68a14eee79234dc213e6d4eed5d187d1cf3ddcbe717bfa';

  PublicAttribution sourcedAttribution({String? url = source, String? pseudonym}) {
    final attribution = repo.deck.snapshot.attribution;
    return PublicAttribution.fromJson({
      ...attribution.toJson(),
      'source_url': url,
      if (pseudonym != null) 'author': {...attribution.author.toJson(), 'pseudonym': pseudonym},
    });
  }

  LearnCard forkCard({Object? attribution, String? deckId, CommunityFork copyOrigin = origin}) {
    final json = loadFixture('card.json');
    return LearnCard.fromJson({
      ...json,
      'deck_id': ?deckId,
      'content': const ContentMetadata(
        publication: 'published',
        provenance: ContentProvenance(attribution: 'Editable name'),
      ).toJson(),
      'attributes': {
        'community_attribution': attribution ?? sourcedAttribution().toJson(),
        'community_origin': copyOrigin.toJson(),
        'anki': {'guid': 'private-import-guid'},
        'system.requirements': 'triangles',
        'field': 'geometry',
        'my_rating': 3,
      },
    });
  }

  void expectFilteredAttributes() {
    for (final key in [
      'community_attribution',
      'community_origin',
      'public_author_id',
      'public_deck_id',
      'anki:',
      'private-import-guid',
    ]) {
      expect(find.textContaining(key), findsNothing);
    }
    expect(find.text('system.requirements: triangles'), findsOneWidget);
    expect(find.text('field: geometry'), findsOneWidget);
    expect(find.text('my_rating: 3'), findsOneWidget);
  }

  testWidgets('a fork in the learning feed and reader shows tappable credit and hides system attributes', (
    tester,
  ) async {
    final fixture = loadFixture('mixed-feed-page.json');
    final items = fixture['items'] as List<dynamic>;
    final learning = items.first as Map<String, dynamic>;
    final card = forkCard();
    items[0] = {...learning, 'card': card.toJson()};
    feed = _Feed([CommunityFeedPage(MixedFeedPage.fromJson(fixture))]);

    await show(tester, const FeedScreen());
    expectFilteredAttributes();
    final credit = find.text('Paper Kite · CC BY-SA 4.0 · Version 2');
    expect(credit.hitTestable(), findsOneWidget);
    await tester.tap(credit);
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    for (final text in [
      'Community attribution',
      'Contributors and credits',
      'Paper Kite',
      'Sources',
      'Original lesson',
      'Rights statement',
      'Original text and examples',
      'Modifications',
      'Added a table',
    ]) {
      expect(find.descendant(of: sheet, matching: find.text(text, findRichText: true)), findsOneWidget);
    }
    expectFilteredAttributes();
    await tester.scrollUntilVisible(
      find.text('Open share page'),
      120,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)).first,
    );
    await tester.tap(find.text('Open share page'));
    await tester.pumpAndSettle();
    expect(openedLinks, [Uri.parse('https://example.com/instance/c/public-deck-7')]);
    expect(feed.exports, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await show(tester, ReaderScreen(card: card), locale: 'zh');
    final reader = find.byKey(const ValueKey('reader-scroll'));
    final zhCredit = find.text('Paper Kite · CC BY-SA 4.0 · 版本 2');
    await tester.scrollUntilVisible(
      zhCredit,
      220,
      scrollable: find.descendant(of: reader, matching: find.byType(Scrollable)).first,
    );
    expectFilteredAttributes();
    await tester.ensureVisible(zhCredit);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.text('署名')), matchesSemantics(label: '署名', isHeader: true));
    await tester.tap(zhCredit);
    await tester.pumpAndSettle();
    for (final text in ['社区作品署名', '来源', '权利声明', '打开分享页']) {
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('a digest-backed fork reuses its verified author when offline', (tester) async {
    repo.own = true;
    feed.notice = CommunityDeckNotice(origin: origin, attribution: sourcedAttribution());
    final card = forkCard(attribution: digest);
    await show(
      tester,
      Scaffold(
        body: Column(
          children: [
            CardCommunityCredit(card: card),
            CardCommunityCredit(
              card: forkCard(attribution: digest, deckId: 'another-deck'),
            ),
          ],
        ),
      ),
    );
    expect(find.textContaining(digest), findsNothing);
    expect(find.textContaining('Editable name'), findsNothing);
    expect(feed.exports, isEmpty);
    final neutral = find.widgetWithText(TextButton, 'Credits');
    expect(neutral, findsNWidgets(2));
    await tester.tap(neutral.first);
    await tester.pumpAndSettle();
    expect(feed.exports, [card.deckId]);
    expect(find.text('Original lesson', findRichText: true), findsOneWidget);
    expect(find.text('Open share page'), findsOneWidget);

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    feed.offline = true;
    final verified = find.widgetWithText(TextButton, 'Paper Kite · CC BY-SA 4.0 · Version 2');
    expect(verified.hitTestable(), findsOneWidget);
    expect(neutral, findsOneWidget);
    await tester.tap(verified);
    await tester.pumpAndSettle();
    expect(feed.exports, [card.deckId]);
    expect(find.text('Original lesson', findRichText: true), findsOneWidget);
  });

  testWidgets('an offline reader shows the fallback for uncached digest credit', (tester) async {
    feed.offline = true;
    final card = forkCard(attribution: digest);
    await show(tester, ReaderScreen(card: card));
    final reader = find.byKey(const ValueKey('reader-scroll'));
    final credit = find.widgetWithText(TextButton, 'Credits');
    await tester.scrollUntilVisible(
      credit,
      220,
      scrollable: find.descendant(of: reader, matching: find.byType(Scrollable)).first,
    );
    await tester.ensureVisible(credit);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.text('Attribution')), matchesSemantics(label: 'Attribution', isHeader: true));
    expect(feed.exports, isEmpty);
    await tester.tap(credit);
    await tester.pumpAndSettle();
    expect(feed.exports, [card.deckId]);
    expect(find.text('The full attribution is currently unavailable.'), findsOneWidget);
    for (final text in [digest, 'Editable name', 'Paper Kite', 'Open share page']) {
      expect(find.textContaining(text), findsNothing);
    }
    expect(openedLinks, isEmpty);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(credit.hitTestable(), findsOneWidget);
  });

  for (final (id, version, wrongDigest) in [
    ('other-deck', 2, false),
    ('public-deck-7', 3, false),
    ('public-deck-7', 2, true),
  ]) {
    testWidgets('a mismatched notice cannot supply a byline or share link ($id, $version, $wrongDigest)', (
      tester,
    ) async {
      feed.notice = CommunityDeckNotice(
        origin: CommunityFork(publicDeckId: id, publicVersion: version),
        attribution: sourcedAttribution(pseudonym: wrongDigest ? 'Different author' : null),
      );
      await show(
        tester,
        Scaffold(
          body: CardCommunityCredit(card: forkCard(attribution: digest)),
        ),
      );
      await tester.tap(find.widgetWithText(TextButton, 'Credits'));
      await tester.pumpAndSettle();
      expect(find.text('The full attribution is currently unavailable.'), findsOneWidget);
      for (final text in ['Editable name', 'Different author', 'Paper Kite', 'Open share page']) {
        expect(find.textContaining(text), findsNothing);
      }
      expect(openedLinks, isEmpty);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextButton, 'Credits'), findsOneWidget);
    });
  }

  testWidgets('a cold digest-backed fork has a neutral Chinese credit button', (tester) async {
    await show(
      tester,
      Scaffold(
        body: CardCommunityCredit(card: forkCard(attribution: digest)),
      ),
      locale: 'zh',
    );
    expect(find.widgetWithText(TextButton, '署名'), findsOneWidget);
    expect(feed.exports, isEmpty);
  });

  for (final (label, url) in [
    ('A-to-B import', 'https://source.example.com/instance/c/public-deck-7'),
    ('different mount', 'https://example.com/other/c/public-deck-7'),
    ('unknown instance', null),
    ('wrong deck path', 'https://example.com/instance/c/other-deck'),
  ]) {
    testWidgets('$label keeps credit without a share link', (tester) async {
      final card = forkCard(attribution: sourcedAttribution(url: url).toJson());
      await show(tester, Scaffold(body: CardCommunityCredit(card: card)));
      await tester.tap(find.text('Paper Kite · CC BY-SA 4.0 · Version 2'));
      await tester.pumpAndSettle();
      expect(find.text('Original lesson', findRichText: true), findsOneWidget);
      expect(find.text('Open share page'), findsNothing);
      expect(openedLinks, isEmpty);
    });
  }

  testWidgets('Deep Explain filters old heuristic metadata and shows the community credit button', (tester) async {
    final card = forkCard();
    feed.explanation = CardExplanation.fromJson({
      ...loadFixture('card-explanation.json'),
      'key_points': [
        'Domain metadata: anki={"guid":"private-import-guid"}, community_attribution=public_author_id, '
            'community_origin=public_deck_id, system.requirements=triangles',
        'Teacher note: use anki= in the example',
      ],
    });
    await show(tester, Scaffold(body: DeepExplainDrawer(card: card)));
    final credit = find.text('Paper Kite · CC BY-SA 4.0 · Version 2');
    expect(credit, findsOneWidget);
    final safePoint = find.text('Domain metadata: system.requirements=triangles, field=geometry, my_rating=3');
    await tester.scrollUntilVisible(
      safePoint,
      150,
      scrollable: find.descendant(of: find.byType(DeepExplainDrawer), matching: find.byType(Scrollable)).first,
    );
    expect(safePoint, findsOneWidget);
    expect(find.text('Teacher note: use anki= in the example'), findsOneWidget);
    for (final text in ['community_origin', 'community_attribution', 'private-import-guid']) {
      expect(find.textContaining(text), findsNothing);
    }
    await tester.ensureVisible(credit);
    await tester.tap(credit);
    await tester.pumpAndSettle();
    expect(find.text('Community attribution'), findsOneWidget);
  });

  testWidgets('credit sheet scrolls and labels its controls at 200% text size', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await show(tester, Scaffold(body: CardCommunityCredit(card: forkCard())), textScale: 2);
    final credit = find.text('Paper Kite · CC BY-SA 4.0 · Version 2');
    expect(tester.getSemantics(credit).label, 'Paper Kite · CC BY-SA 4.0 · Version 2');
    await tester.tap(credit);
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    final heading = find.descendant(of: sheet, matching: find.text('Community attribution'));
    expect(tester.getSemantics(heading), matchesSemantics(label: 'Community attribution', isHeader: true));
    final close = find.descendant(of: sheet, matching: find.byTooltip('Close'));
    expect(close.hitTestable(), findsOneWidget);
    expect(tester.getSemantics(close).getSemanticsData().tooltip, 'Close');
    final share = find.descendant(of: sheet, matching: find.text('Open share page'));
    final scrollable = find.descendant(of: sheet, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(share, 200, scrollable: scrollable);
    expect(share.hitTestable(), findsOneWidget);
    expect(tester.getSemantics(share).label, 'Open share page');
    await tester.tap(share);
    await tester.pumpAndSettle();
    expect(openedLinks, [Uri.parse(source)]);
    await tester.scrollUntilVisible(close, -200, scrollable: scrollable);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid attribution stays hidden without suppressing user attributes', (tester) async {
    final card = forkCard(attribution: {'author': 'invalid'});
    await show(tester, ReaderScreen(card: card));
    final reader = find.byKey(const ValueKey('reader-scroll'));
    await tester.scrollUntilVisible(
      find.text('my_rating: 3'),
      220,
      scrollable: find.descendant(of: reader, matching: find.byType(Scrollable)).first,
    );
    expectFilteredAttributes();
    expect(find.byType(TextButton), findsNothing);
    expect(find.text('Attribution'), findsNothing);
    expect(feed.exports, isEmpty);
  });

  testWidgets('phone-width feed exposes the own-only switch through Settings', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await show(tester, const FeedScreen());
    await tester.tap(find.widgetWithText(NavigationDestination, 'My space'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    final setting = find.widgetWithText(SwitchListTile, 'Only my own knowledge');
    await tester.scrollUntilVisible(setting, 150);
    expect(setting.hitTestable(), findsOneWidget);
    expect(find.text('Hide community previews from your learning feed.'), findsOneWidget);
    await tester.tap(setting);
    await tester.pumpAndSettle();
    expect(repo.own, isTrue);
  });

  testWidgets('320 dp feed opens the community catalog and publish sheet at 200%', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await show(tester, const FeedScreen(), textScale: 2);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Community'));
    await tester.pumpAndSettle();
    expect(find.byType(CommunityCatalogScreen), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'My space'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Publish a deck'));
    await tester.tap(find.text('Publish a deck').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(PublishSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(PublishSheet))).pop();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final (locale, label, byline) in [
    ('en', 'Community', 'Paper Kite · Version 2 · CC BY-SA 4.0'),
    ('zh', '社区', 'Paper Kite · 版本 2 · CC BY-SA 4.0'),
  ]) {
    testWidgets('mixed feed labels previews in $locale', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await show(
        tester,
        const RepaintBoundary(
          key: ValueKey('mixed-feed-golden'),
          child: Material(child: FeedScreen()),
        ),
        locale: locale,
      );
      final preview = find.byType(CommunityPreviewCard).hitTestable();
      expect(preview, findsNothing);
      expect(find.widgetWithText(NavigationDestination, label).hitTestable(), findsOneWidget);
      await tester.fling(find.byType(PageView), const Offset(0, -550), 1800);
      await tester.pumpAndSettle();
      expect(preview, findsOneWidget);
      for (final text in [label, byline]) {
        expect(find.descendant(of: preview, matching: find.text(text)).hitTestable(), findsOneWidget);
      }
      if (locale == 'en') {
        final brand = find.descendant(of: find.byType(FeedHeader), matching: find.byType(Image));
        await tester.runAsync(() async {
          await precacheImage(tester.widget<Image>(brand).image, tester.element(brand));
        });
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('mixed-feed-golden')),
          matchesGoldenFile('goldens/community_preview.png'),
        );
      }
    });
  }

  testWidgets('empty following and filtered catalog show the relevant message', (tester) async {
    repo.followed = false;
    repo.emptyCatalog = true;
    await show(tester, const CommunityCatalogScreen());
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(find.text('You haven’t followed any community decks yet.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Following'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'geometry');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('No matching decks.'), findsOneWidget);
  });

  Finder tab(String label) => find.widgetWithText(NavigationDestination, label);
  MainDestination destination(WidgetTester tester) =>
      tester.widget<MainNavigation>(find.byType(MainNavigation)).selected;

  for (final guest in [false, true]) {
    testWidgets('Android system Back handles all tab roots, guest=$guest', (tester) async {
      final platformCalls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        platformCalls.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await show(tester, guest ? const RootGate() : const FeedScreen(), guest: guest);
      final start = guest ? MainDestination.community : MainDestination.study;
      expect(destination(tester), start);
      for (final label in [guest ? 'Study' : 'Community', 'My space']) {
        await tester.tap(tab(label));
        await tester.pumpAndSettle();
        expect(destination(tester), isNot(start));
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
        expect(destination(tester), start);
        expect(platformCalls, isNot(contains('SystemNavigator.pop')));
      }
      expect(await tester.binding.handlePopRoute(), isFalse);
      await tester.pumpAndSettle();
      expect(platformCalls.where((method) => method == 'SystemNavigator.pop'), hasLength(1));
    });

    testWidgets('preview narration stops when its tab is hidden, guest=$guest', (tester) async {
      const speech = MethodChannel('com.memoswish.app/community-speech');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(speech, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(speech, null));
      expect(defaultTargetPlatform, TargetPlatform.android);
      final c = await show(tester, guest ? const RootGate() : const FeedScreen(), guest: guest);
      if (!guest) {
        await tester.fling(find.byType(PageView), const Offset(0, -450), 1800);
        await tester.pumpAndSettle();
      }
      final read = find.byTooltip('Read aloud on this device').hitTestable();
      final returnTab = guest ? 'Community' : 'Study';
      for (final other in [guest ? 'Study' : 'Community', 'My space']) {
        await tester.tap(read);
        await tester.pumpAndSettle();
        expect(calls, isNotEmpty, reason: guest ? null : c.read(feedControllerProvider).lifecycle.toString());
        expect(calls.last, 'speak');
        await tester.tap(tab(other));
        await tester.pumpAndSettle();
        expect(calls.last, 'stop');
        expect(read, findsNothing);
        await tester.tap(tab(returnTab));
        await tester.pumpAndSettle();
        expect(read, findsOneWidget);
      }
      expect(calls, ['speak', 'stop', 'speak', 'stop']);
    });
  }

  testWidgets('guest preview scrolls at 800 × 360 and 200% with all actions reachable', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final original = AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first;
    final text = List.generate(32, (i) => 'Line of preview text $i.').join('\\n');
    final snapshot = original.snapshot.toJson();
    final card = original.snapshot.cards[original.cardIndex];
    repo.guestPreview = CommunityPreview.fromJson({
      ...original.toJson(),
      'snapshot': {
        ...snapshot,
        'cards': [
          for (final (i, value) in original.snapshot.cards.indexed)
            if (i == original.cardIndex)
              {
                ...card.toJson(),
                'front': [TextBlock(text: text).toJson()],
              }
            else
              value.toJson(),
        ],
      },
    });
    await show(tester, const RootGate(), guest: true, textScale: 2);
    final semantics = tester.ensureSemantics();
    try {
      final body = find.byKey(const ValueKey('community-preview-body')).hitTestable();
      final scroll = find.descendant(of: body, matching: find.byType(Scrollable)).first;
      final position = tester.state<ScrollableState>(scroll).position;
      expect(position.maxScrollExtent, greaterThan(0));
      await tester.drag(body, const Offset(0, -220));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
      for (final finder in [
        find.widgetWithText(TextButton, 'Show answer'),
        find.widgetWithText(FilledButton, 'Add to my learning'),
        ...[
          'Read aloud on this device',
          'Previous card',
          'Next card',
          'Save to my learning',
          'Follow deck',
          'Preview deck',
        ].map(find.byTooltip),
      ]) {
        final target = finder.hitTestable();
        expect(target, findsOneWidget);
        expect(tester.getSize(target).shortestSide, greaterThanOrEqualTo(48), reason: finder.toString());
        expect(tester.getRect(target).bottom, lessThanOrEqualTo(tester.getTopLeft(find.byType(NavigationBar)).dy));
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('dismissing a study update survives rebuilds and only suppresses that source version', (tester) async {
    repo.followed = false;
    const older = CommunityFork(publicDeckId: 'public-deck-7', publicVersion: 1);
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    final olderPage = FeedPage.fromJson({
      ...page.toJson(),
      'items': [
        for (final (i, item) in page.items.indexed)
          {...item.toJson(), if (i == 0) 'card': forkCard(copyOrigin: older).toJson()},
      ],
    });
    feed = _Feed(List.filled(6, olderPage));
    final container = await show(tester, const FeedScreen());
    final update = find.byKey(const ValueKey('community-source-update'));
    final dismiss = find.byKey(const ValueKey('dismiss-community-update'));
    expect(update.hitTestable(), findsOneWidget);
    await tester.tap(dismiss);
    await tester.pumpAndSettle();
    expect(update, findsNothing);

    await tester.tap(tab('Community'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'New version · Update'), findsOneWidget);
    await tester.tap(tab('Study'));
    await tester.pumpAndSettle();
    container.invalidate(communityVersionNoticesProvider);
    container.invalidate(publicSourceProvider(older.publicDeckId));
    await tester.pumpAndSettle();
    expect(update, findsNothing);
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);

    repo.deck = PublicDeckDetail.fromJson({...repo.deck.toJson(), 'public_version': 3});
    container.invalidate(publicSourceProvider(older.publicDeckId));
    await tester.pumpAndSettle();
    expect(update.hitTestable(), findsOneWidget);
  });

  testWidgets('an unfollowed older copy offers a newer version, with confirmation before forking', (tester) async {
    repo.followed = false;
    const older = CommunityFork(publicDeckId: 'public-deck-7', publicVersion: 1);
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    final olderPage = FeedPage.fromJson({
      ...page.toJson(),
      'items': [
        for (final (i, item) in page.items.indexed)
          {...item.toJson(), if (i == 0) 'card': forkCard(copyOrigin: older).toJson()},
      ],
    });
    feed = _Feed(List.filled(6, olderPage));
    final c = await show(tester, const FeedScreen());
    final update = find.byKey(const ValueKey('community-source-update'));
    await tester.pumpAndSettle();
    expect(
      update,
      findsOneWidget,
      reason: [
        repo.calls,
        c.read(communityVisibleProvider),
        c.read(feedControllerProvider).entries.length,
        c.read(feedControllerProvider).items.firstOrNull?.card.attributes,
        c.read(subscriptionsProvider),
      ].toString(),
    );
    expect(repo.calls, contains('detail:public-deck-7'));
    await tester.tap(tab('Community'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New version · Update'));
    await tester.pumpAndSettle();
    expect(find.textContaining('earlier deck and its review history'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
    await tester.tap(tab('Study'));
    await tester.pumpAndSettle();
    await tester.tap(update);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add new version'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:public-deck-7:2']);
    expect(update, findsNothing);
    expect(c.read(feedControllerProvider).items.first.card.id, olderPage.items.first.card.id);
    await tester.tap(tab('Community'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Joined · Keep studying'));
    await tester.pumpAndSettle();
    expect(destination(tester), MainDestination.study);
    expect(c.read(feedControllerProvider).selectedDeckId, 'copy');
  });

  testWidgets('My space shows identity, learning counts and account routes', (tester) async {
    await show(tester, const FeedScreen());
    await tester.tap(tab('My space'));
    await tester.pumpAndSettle();
    expect(find.text(session.user!.displayName), findsOneWidget);
    expect(find.textContaining('public server'), findsOneWidget);
    expect(find.text(session.baseUrl), findsNothing);
    expect(find.textContaining(RegExp(r'^Due [0-9]+$')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Studied [0-9]+$')), findsOneWidget);
    expect(find.text('Review history and favorites'), findsOneWidget);
    expect(find.text('Create and edit decks'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Manage access'), findsOneWidget);
    final mcp = find.widgetWithText(ListTile, 'AI agents / MCP');
    final settings = find.widgetWithText(ListTile, 'Settings');
    expect(tester.getTopLeft(settings).dy, greaterThan(tester.getTopLeft(mcp).dy));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.textContaining(session.baseUrl), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(destination(tester), MainDestination.profile);
  });

  testWidgets('first run restores guest position locally and gates a fork at public sign-in', (tester) async {
    final c = await show(tester, const RootGate(), guest: true);
    expect(find.widgetWithText(NavigationDestination, 'Community'), findsOneWidget);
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
    await tester.tap(find.widgetWithText(FilterChip, '中文'));
    await tester.pumpAndSettle();
    expect(find.text('Squares'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'English'));
    await tester.pumpAndSettle();
    final filters = find.byKey(const ValueKey('catalog-filters'));
    final geometry = find.widgetWithText(FilterChip, '#geometry');
    await tester.ensureVisible(geometry);
    await tester.tap(geometry);
    await tester.pumpAndSettle();
    expect(tester.getRect(geometry).top, tester.getRect(find.widgetWithText(FilterChip, 'English')).top);
    expect(tester.widget<SingleChildScrollView>(filters).scrollDirection, Axis.horizontal);
    await tester.pumpAndSettle();
    expect(repo.calls, contains('catalog:null:geometry'));
    expect(tester.widget<FilterChip>(geometry).selected, isTrue);
    await tester.ensureVisible(geometry);
    await tester.tap(geometry);
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'catalog:null:null');
    expect(find.textContaining('New version'), findsOneWidget);
    await tester.tap(find.byTooltip('Preview deck: Squares').hitTestable());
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
  testWidgets('catalog actions distinguish shortened titles and include authors for identical titles', (tester) async {
    final semantics = tester.ensureSemantics();
    final fixture = PublicCatalogPage.fromJson(loadFixture('public-catalog-page.json')).items.first.toJson();
    final decks = [
      ('one', '容器 (Containers)', 'Paper Kite', '容器 (Containers) · Paper Kite'),
      ('two', '容器 (Containers)', 'Blue Finch', '容器 (Containers) · Blue Finch'),
      ('three', '容器 (Container Basics)', 'Paper Kite', '容器 (Container Basics)'),
      ('four', '容器 (Containers)', 'Paper Kite', '容器 (Containers) · Paper Kite (2)'),
    ];
    repo.catalogPage = PublicCatalogPage(
      items: [
        for (final (id, title, author, _) in decks)
          PublicDeckSummary.fromJson({
            ...fixture,
            'public_deck_id': id,
            'title': title,
            'author': {'public_author_id': id, 'pseudonym': author},
          }),
      ],
    );
    await show(tester, const CommunityCatalogScreen(), locale: 'zh');
    final list = find.byKey(const PageStorageKey('community-catalog-list'));
    final scrollable = find.descendant(of: list, matching: find.byType(Scrollable)).first;
    for (final (id, _, _, name) in decks) {
      final card = find.byKey(ValueKey('catalog-deck-$id'));
      await tester.scrollUntilVisible(card, 120, scrollable: scrollable);
      expect(find.descendant(of: card, matching: find.text('容器')), findsOneWidget);
      expect(find.bySemanticsLabel('加入学习：$name'), findsOneWidget);
      expect(find.bySemanticsLabel('预览卡组：$name'), findsOneWidget);
    }
    semantics.dispose();
  });

  testWidgets('debounced catalog search finds a later page and joins its displayed version', (tester) async {
    repo.nextCatalogPage = const PublicCatalogPage(
      items: [
        PublicDeckSummary(
          publicDeckId: 'walk',
          publicVersion: 4,
          title: '林间漫步 (Woodland walk)',
          description: 'Learn to describe a trail.',
          language: 'en-GB',
          tags: ['outdoors'],
          cardCount: 6,
          addedByCount: 0,
          author: PublicAuthor(publicAuthorId: 'author', pseudonym: 'Author'),
        ),
      ],
    );
    final container = await show(tester, const CommunityCatalogScreen());
    final scheduler = container.read(schedulerProvider) as ManualScheduler;
    expect(find.text('Squares'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'woodland');
    scheduler.advance(const Duration(milliseconds: 299));
    await tester.pumpAndSettle();
    expect(repo.catalogCursors, [null]);
    expect(find.text('Squares'), findsOneWidget);
    scheduler.advance(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(repo.catalogCursors, [null, 'catalog-next']);
    expect(find.text('Squares'), findsNothing);
    expect(find.text('Woodland walk'), findsOneWidget);
    expect(find.text('6 cards · English'), findsOneWidget);
    expect(find.textContaining('en-GB'), findsNothing);
    final join = find.widgetWithText(FilledButton, 'Add to study');
    await tester.ensureVisible(join);
    await tester.tap(join);
    await tester.pumpAndSettle();
    expect(repo.calls, contains('fork:walk:4'));
  });

  testWidgets('pending agent proposal shows the client and approves its stored digest', (tester) async {
    final proposal = repo.proposal;
    repo.pendingProposals.add(proposal);
    await show(tester, const Scaffold(body: PublishSheet()));
    await tester.tap(find.widgetWithText(ListTile, proposal.snapshot.title));
    await tester.pumpAndSettle();
    expect(find.text(proposal.clientLabel!), findsOneWidget);
    final approve = find.widgetWithText(FilledButton, 'Agree and publish this version');
    await tester.scrollUntilVisible(approve, 150);
    expect(tester.widget<FilledButton>(approve).onPressed, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(approve);
    await tester.pumpAndSettle();
    expect(repo.calls, ['approve:${proposal.receipt.proposalId}:${proposal.receipt.snapshotDigest.value}']);
  });
  testWidgets('publishing remembers the author and approves only after explicit review of the staged snapshot', (
    tester,
  ) async {
    await show(tester, const Scaffold(body: PublishSheet()));
    expect(find.text('Paper Kite'), findsOneWidget);
    await tester.tap(find.byTooltip('Save public pseudonym'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['remember:Paper Kite']);
    final stage = find.widgetWithText(FilledButton, 'Review public snapshot');
    await tester.scrollUntilVisible(stage, 150, scrollable: find.byType(Scrollable).first);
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
