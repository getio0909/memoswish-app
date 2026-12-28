import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/data/ai/byo_ai_service.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/domain/repositories/content_repository.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/community/catalog_screen.dart';
import 'package:memoswish/presentation/community/community_common.dart';
import 'package:memoswish/presentation/community/community_providers.dart';
import 'package:memoswish/presentation/community/deck_preview_screen.dart';
import 'package:memoswish/presentation/community/deck_sample_cards.dart';
import 'package:memoswish/presentation/community/preference_tile.dart';
import 'package:memoswish/presentation/community/preview_card.dart';
import 'package:memoswish/presentation/community/publish_screen.dart';
import 'package:memoswish/presentation/community/shared_decks_screen.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/content/content_providers.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/feed/widgets/card_metadata.dart';
import 'package:memoswish/presentation/feed/widgets/code_block.dart';
import 'package:memoswish/presentation/feed/widgets/deep_explain_drawer.dart';
import 'package:memoswish/presentation/feed/widgets/feed_end_card.dart';
import 'package:memoswish/presentation/feed/widgets/feed_header.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/app_sheet.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/library/library_screen.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/library_fakes.dart';
import '../support/session_fakes.dart';
import '../support/theme.dart';

class _ReportDiscoveryApi extends SessionApi {
  _ReportDiscoveryApi(this.info, {required super.baseUrl, super.mode, super.accessToken}) : super(SessionNetwork());

  final ServerInfo info;
  static bool inStudyList = true;
  static final studyCommands = <StudyDeckCommand>[];
  static Completer<void>? saving;

  @override
  Future<ServerInfo> serverInfo() async => info;

  @override
  Future<StudyList> studyList() async => StudyList(
    decks: [
      StudyDeck(
        deckId: _deck.id,
        title: _deck.title,
        inStudyList: inStudyList,
        revision: studyCommands.length,
        totalCards: 12,
        dueCards: 3,
        newCards: 8,
      ),
    ],
  );

  @override
  Future<StudyDeckControl> setStudyDeck(String id, StudyDeckCommand command) async {
    studyCommands.add(command);
    await saving?.future;
    inStudyList = command.inStudyList;
    return StudyDeckControl(deckId: id, revision: studyCommands.length, inStudyList: inStudyList);
  }
}

class _RetainedLibrary extends LibraryFake {
  _RetainedLibrary(this.card);

  final LearnCard card;
  final filters = <bool?>[];

  @override
  Future<LibraryPage> library(LibraryQuery q) async {
    filters.add(q.starred);
    return LibraryPage.fromJson({
      'items': [
        {
          'card': card.toJson(),
          'favorite': {'card_id': card.id, 'starred': true, 'revision': 1},
        },
      ],
    });
  }
}

class _ExistingContent extends Fake implements ContentRepository {
  final opened = <String>[];

  @override
  Future<List<Deck>> decks() async => [
    Deck.fromJson({...loadFixture('deck.json'), 'id': 'existing'}),
  ];

  @override
  Future<List<LearnCard>> cards(String deckId, {int offset = 0, String query = ''}) async {
    opened.add(deckId);
    return [LearnCard.fromJson(loadFixture('card.json'))];
  }
}

class _Community extends Fake implements CommunityRepository {
  bool own = false;
  bool followed = true;
  bool emptyCatalog = false;
  Object? catalogError;
  CommunityReport? reportCommand;
  bool guestHasNext = false;
  CommunityForkReceipt? copy, alternateCopy;
  final copies = <String, CommunityForkReceipt>{};
  Object? forkError;
  final forkErrors = <String, Object>{};
  final overlapping = <String>{};
  Completer<void>? forkGate;
  ApiException? updateError;
  CommunityForkOverlap? overlap;
  CommunityForkUpdate? updateCommand;
  @override
  Future<CommunityForkOverlap> forkOverlap(CommunityFork command) async {
    calls.add(['overlap', command.publicDeckId, command.publicVersion].join(':'));
    if (overlapping.contains(command.publicDeckId)) {
      return const CommunityForkOverlap(2, [CommunityOverlapDeck('mine', 'My deck', 1, false)], false, false);
    }
    return overlap ?? const CommunityForkOverlap(2, [], false, false);
  }

  @override
  Future<CommunityForkDiff> forkDiff(CommunityForkUpdate command, {String? cursor}) async {
    calls.add(['diff', command.deckId, command.publicVersion, cursor ?? 'null'].join(':'));
    final fixture = loadFixture('community-fork-diff.json');
    return CommunityForkDiff.fromJson({
      ...fixture,
      'entries': cursor == null
          ? fixture['entries']
          : [
              {'kind': 'archived', 'title': 'Old card', 'changes': []},
              {'kind': 'kept_local', 'title': 'My card', 'changes': []},
            ],
      'next_cursor': cursor == null ? 'next' : null,
    });
  }

  CommunityPreview? guestPreview;
  PublicCatalogPage? catalogPage;
  PublicCatalogPage? nextCatalogPage;
  final catalogSorts = <CatalogSort?>[];
  final catalogCursors = <String?>[];
  final searches = <({PublicCatalogQuery query, CancelToken? token})>[];
  Future<PublicCatalogPage> Function(PublicCatalogQuery)? searchResponse;
  final calls = <String>[];
  final pendingProposals = <CommunityProposalPreview>[];
  final proposal = CommunityProposalPreview.fromJson(loadFixture('community-proposal-preview.json'));
  PublicDeckDetail deck = PublicDeckDetail.fromJson(loadFixture('public-deck-detail.json'));
  Future<PublicDeckDetail>? pendingDetail;
  Object? detailError;
  Future<void>? pendingModeration;
  final guestLanguages = <String?>[];
  final guestCursors = <String?>[];
  bool rejectGuestLanguage = false;
  @override
  Future<AnonymousCommunityFeed> anonymousFeed({String? cursor, String? preferredLanguage}) async {
    calls.add('guest');
    guestLanguages.add(preferredLanguage);
    guestCursors.add(cursor);
    if (rejectGuestLanguage && preferredLanguage != null) {
      throw const ApiException(statusCode: 400, code: 'invalid', message: 'unknown field');
    }
    final p = guestPreview ?? AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first;
    return AnonymousCommunityFeed(items: [p, p], nextCursor: guestHasNext && cursor == null ? 'next-page' : null);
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
  Future<PublicCatalogPage> catalog(PublicCatalogQuery query, {CancelToken? cancelToken}) async {
    calls.add('catalog:${query.language}:${query.tag}');
    catalogSorts.add(query.sort);
    catalogCursors.add(query.cursor);
    if (catalogError case final error?) throw error;
    if (query.cursor != null) return nextCatalogPage ?? const PublicCatalogPage(items: []);
    if (emptyCatalog) return const PublicCatalogPage(items: []);
    return catalogPage ?? PublicCatalogPage.fromJson(loadFixture('public-catalog-page.json'));
  }

  @override
  Future<PublicCatalogPage> search(
    String q, {
    String? language,
    String? tag,
    String? difficulty,
    String? cursor,
    int? limit,
    CancelToken? cancelToken,
  }) async {
    final query = PublicCatalogQuery(
      q: q,
      language: language,
      tag: tag,
      difficulty: difficulty,
      cursor: cursor,
      limit: limit,
    );
    searches.add((query: query, token: cancelToken));
    if (catalogError case final error?) throw error;
    if (searchResponse case final respond?) return respond(query);
    if (emptyCatalog || q != 'squares') return const PublicCatalogPage(items: []);
    final deck = PublicCatalogPage.fromJson(loadFixture('public-catalog-page.json')).items.first;
    return PublicCatalogPage(
      items: [
        PublicDeckSummary.fromJson({
          ...deck.toJson(),
          'search_match': {
            'matching_card_count': 1,
            'snippets': ['Practise squares.'],
          },
        }),
      ],
    );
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
    if (detailError case final error?) throw error;
    final pending = pendingDetail;
    return pending == null ? deck : await pending;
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
  Future<void> report(CommunityReport command) async {
    reportCommand = command;
  }

  @override
  Future<void> hide(CommunityHide command) async {
    calls.add('hide:${command.publicDeckId}');
    if (pendingModeration case final pending?) return pending;
    throw const ApiException(statusCode: 501, code: 'not_available', message: 'Unavailable');
  }

  @override
  Future<void> block(CommunityBlock command) async {
    calls.add('block:${command.publicAuthorId}');
    return pendingModeration!;
  }

  @override
  Future<CommunityForkReceipt> fork(CommunityFork command) async {
    calls.add('fork:${command.publicDeckId}:${command.publicVersion}');
    await forkGate?.future;
    if (forkErrors[command.publicDeckId] ?? forkError case final error?) throw error;
    return copies[command.publicDeckId] = copy = CommunityForkReceipt(
      publicDeckId: command.publicDeckId,
      publicVersion: command.publicVersion,
      deckId: 'copy',
    );
  }

  @override
  Future<CommunityForkReceipt?> currentFork(String id, {String? deckId}) async {
    calls.add('lookup:$id:$deckId');
    final selected = deckId == null ? alternateCopy ?? copy : (copy?.deckId == deckId ? copy : null);
    return selected?.publicDeckId == id ? selected : (deckId == null ? copies[id] : null);
  }

  @override
  Future<CommunityForkUpdateReceipt> updateFork(CommunityForkUpdate command) async {
    updateCommand = command;
    calls.add('update:${command.deckId}:${command.publicDeckId}:${command.publicVersion}');
    if (updateError case final error?) throw error;
    final result = copy = CommunityForkReceipt(
      deckId: command.deckId,
      publicDeckId: command.publicDeckId,
      publicVersion: command.publicVersion,
    );
    return CommunityForkUpdateReceipt(copy: result, updated: 2, added: 3, archived: 1, keptLocal: 4);
  }

  String? savedName = 'Paper Kite';

  /// 目录里的卡组是否由当前账号公开。
  bool ownsDecks = false;
  @override
  Future<CommunityAuthorProfile> profile() async => CommunityAuthorProfile(
    author: savedName == null
        ? null
        : PublicAuthor(
            publicAuthorId: ownsDecks ? proposal.snapshot.attribution.author.publicAuthorId : 'someone-else',
            pseudonym: savedName!,
          ),
  );
  @override
  Future<void> rememberAuthor(String pseudonym) async {
    calls.add('remember:$pseudonym');
    savedName = pseudonym;
  }

  @override
  Future<List<CommunityProposalPreview>> pending() async => pendingProposals;
  List<PublishedDeck> publishedDecks = [];
  CommunityProposalRequest? proposed;
  Object? proposeError;
  @override
  Future<List<PublishedDeck>> published() async => publishedDecks;
  @override
  Future<void> discardProposal(String proposalId) async {
    calls.add('discard:$proposalId');
    pendingProposals.removeWhere((proposal) => proposal.receipt.proposalId == proposalId);
  }

  @override
  Future<CommunityProposalPreview> propose(CommunityProposalRequest request) async {
    proposed = request;
    if (proposeError case final error?) throw error;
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
  _Sessions(this.initial, this.workspaceGate);
  final Session? initial;
  final Completer<void>? workspaceGate;
  @override
  Session? build() => initial;
  @override
  Future<List<MembershipSummary>> memberships() async => [
    MembershipSummary(tenantId: 'one', name: 'Workspace', role: initial?.user?.role ?? 'owner'),
    if (workspaceGate != null) const MembershipSummary(tenantId: 'two', name: 'Other workspace', role: 'owner'),
  ];

  @override
  Future<void> selectWorkspace(String tenantId) async {
    final gate = workspaceGate;
    if (gate == null) return super.selectWorkspace(tenantId);
    final old = state!;
    final prior = old.workspaceCredentials!.response;
    state = null;
    await gate.future;
    final next = SessionResponse.fromJson({
      ...prior.toJson(),
      'workspace': {...prior.workspace!.toJson(), 'tenant_id': tenantId},
    });
    state = old.withCredentials(workspace: SessionCredential.issue(next, DateTime.utc(2026)));
  }
}

class _OwnContent extends Fake implements ContentRepository {
  _OwnContent(this.mine);
  final List<Deck> mine;
  int reads = 0;
  @override
  Future<List<Deck>> decks() async {
    reads++;
    return mine;
  }
}

final _deck = Deck.fromJson({...loadFixture('deck.json'), 'revision': 2});

class _Feed extends FakeFeedRepository {
  _Feed(super.pages) : super(decks: [_deck]);
  bool offline = false;
  CommunityDeckNotice? notice;
  CardExplanation? explanation;
  Future<void>? continuationGate;

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    if (cursor != null) await continuationGate;
    return super.fetchPage(sessionId: sessionId, cursor: cursor, requestId: requestId, limit: limit, deckId: deckId);
  }

  @override
  Future<RepositoryResult<CardExplanation>> explainCard(
    LearnCard card, {
    String? question,
    String? locale,
    String? requestId,
    ExplainTask? task,
  }) async {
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
  setUpAll(() async {
    final loader = FontLoader('Community Phone SC')
      ..addFont(File('test/support/fonts/sans.otf').readAsBytes().then(ByteData.sublistView));
    await loader.load();
  });

  late SharedPreferences prefs;
  late _Community repo;
  late Session session;
  late _Feed feed;
  late List<(String, Uri)> shared;
  late List<Uri> openedLinks;
  late List<Uri> contentLinks;
  final clock = FakeClock();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    repo = _Community();
    shared = [];
    openedLinks = [];
    contentLinks = [];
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
  void useWorkspace(String protocol, String role, {bool library = false}) {
    final credential = session.workspaceCredentials!.response;
    session = Session(
      mode: session.mode,
      baseUrl: session.baseUrl,
      serverInfo: ServerInfo.fromJson({
        ...session.serverInfo.toJson(),
        'protocol_version': protocol,
        if (library) 'features': [...session.serverInfo.features, 'personal-library-v1'],
      }),
      accountCredentials: session.accountCredentials,
      workspaceCredentials: SessionCredential.issue(
        SessionResponse.fromJson({
          ...credential.toJson(),
          'workspace': {...credential.workspace!.toJson(), 'role': role},
        }),
        clock.nowUtc(),
      ),
    );
  }

  Future<ProviderContainer> show(
    WidgetTester tester,
    Widget home, {
    bool guest = false,
    String? guestProtocol,
    bool useBuildDefault = false,
    GuestIntent? intent,
    String? previousServer,
    String locale = 'en',
    double textScale = 1,
    LibraryFake? library,
    ContentRepository? content,
    Completer<void>? workspaceGate,
    bool reduceMotion = false,
    bool withPhoneInsets = false,
    bool? cardReports,
  }) async {
    final players = FakePlayerFactory();
    final c = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(() => _Sessions(guest ? null : session, workspaceGate)),
        sessionRestorationProvider.overrideWith((ref) async {}),
        if (!useBuildDefault) publicServerUrlProvider.overrideWithValue('https://example.com/instance'),
        guestRepositoryProvider.overrideWithValue(repo),
        if (guestProtocol != null)
          guestServerInfoProvider.overrideWith(
            (ref) async => ServerInfo.fromJson({...session.serverInfo.toJson(), 'protocol_version': guestProtocol}),
          ),
        communityRepositoryProvider.overrideWithValue(repo),
        offlineStudyProvider.overrideWithValue(null),
        policyLauncherProvider.overrideWithValue((uri) async {
          contentLinks.add(uri);
          return true;
        }),
        communityLinkSharerProvider.overrideWithValue((_, title, link) async => shared.add((title, link))),
        communityShareLauncherProvider.overrideWithValue((uri) async {
          openedLinks.add(uri);
          return true;
        }),
        sessionStoreProvider.overrideWithValue(
          MemorySessionStore(
            session: guest ? null : session,
            settings: AppSettings(locale: locale),
          ),
        ),
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) => _ReportDiscoveryApi(
            ServerInfo.fromJson({
              ...session.serverInfo.toJson(),
              'registration_open': true,
              'community_card_reports': cardReports,
            }),
            baseUrl: url,
            mode: mode,
            accessToken: accessToken,
          ),
        ),
        feedRepositoryProvider.overrideWithValue(feed),
        byoAiSettingsProvider.overrideWith((ref) async => const ByoAiSettings()),
        serverAiConsentProvider.overrideWith((ref) async => true),
        if (library != null) libraryRepositoryProvider.overrideWithValue(library),
        if (content != null) contentRepositoryProvider.overrideWithValue(content),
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
    final theme = buildMemoswishTheme(brightness: Brightness.light);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          locale: Locale(locale),
          theme: withPhoneInsets ? withFont(theme, 'Community Phone SC') : null,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
              padding: withPhoneInsets ? const EdgeInsets.symmetric(vertical: 24) : null,
            ),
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

  for (final tab in ['All cards', 'Saved']) {
    testWidgets('a 2.25 reader opens retained v1 credits from $tab after a v2 update', (tester) async {
      useWorkspace('2.25.0', 'owner', library: true);
      feed.notice = CommunityDeckNotice(
        origin: origin,
        attribution: sourcedAttribution(pseudonym: 'New author'),
      );
      const older = CommunityFork(publicDeckId: 'public-deck-7', publicVersion: 1);
      final retained = forkCard(copyOrigin: older);
      final library = _RetainedLibrary(retained);
      await show(tester, const LibraryScreen(), library: library);
      if (tab == 'Saved') {
        await tester.tap(find.widgetWithText(ChoiceChip, tab));
        await tester.pumpAndSettle();
      }
      expect(library.filters, [null, if (tab == 'Saved') true]);
      await tester.tap(find.widgetWithText(ListTile, retained.front.title));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      final credit = find.text('Paper Kite · CC BY-SA 4.0 · Version 1');
      await tester.scrollUntilVisible(credit, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      expect(credit.hitTestable(), findsOneWidget);
      await tester.tap(credit);
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      for (final text in ['Paper Kite', 'CC BY-SA 4.0', 'Original lesson']) {
        expect(find.descendant(of: sheet, matching: find.textContaining(text, findRichText: true)), findsWidgets);
      }
      expect(find.textContaining('New author'), findsNothing);
      await tester.tap(find.text('Open share page'));
      await tester.pumpAndSettle();
      expect(openedLinks, [Uri.parse(source)]);
      expect(feed.exports, isEmpty);
    });
  }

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
    await tester.ensureVisible(close);
    await tester.pumpAndSettle();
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
    final setting = find.widgetWithText(SwitchListTile, 'Show the community');
    await tester.scrollUntilVisible(setting, 150);
    expect(setting.hitTestable(), findsOneWidget);
    expect(find.text('Turn this off to see only your own cards. Decks you added stay'), findsOneWidget);
    await tester.tap(setting);
    await tester.pumpAndSettle();
    expect(repo.own, isTrue);
  });

  testWidgets('320 dp feed opens the community catalog and publishing at 200%', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await show(tester, const FeedScreen(), textScale: 2);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Community'));
    await tester.pumpAndSettle();
    expect(find.byType(CommunityCatalogScreen), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'My space'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Shared decks'));
    await tester.tap(find.text('Shared decks').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(SharedDecksScreen), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('publish-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-new')));
    await tester.pumpAndSettle();
    expect(find.byType(PublishScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(PublishScreen))).popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final (locale, label, byline) in [
    ('en', 'Community', 'Paper Kite · CC BY-SA 4.0 · Version 2'),
    ('zh', '社区', 'Paper Kite · CC BY-SA 4.0 · 版本 2'),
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
      final entry = tester.widget<CommunityPreviewCard>(preview).preview;
      for (final text in [
        [label, entry.snapshot.title].join(' · '),
        byline,
      ]) {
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

  testWidgets('Join on a signed-in feed preview forks the displayed deck version', (tester) async {
    final c = await show(tester, const FeedScreen());
    await tester.fling(find.byType(PageView), const Offset(0, -500), 1800);
    await tester.pumpAndSettle();
    final preview = tester.widget<CommunityPreviewCard>(find.byType(CommunityPreviewCard).hitTestable()).preview;
    await tester.tap(find.byKey(const ValueKey('join-preview-deck')).hitTestable());
    await tester.pumpAndSettle();
    expect(repo.calls.where((call) => call.startsWith('fork:')), [
      'fork:${preview.publicDeckId}:${preview.publicVersion}',
    ]);
    expect(c.read(communityCopiesProvider)[preview.publicDeckId]?.version, preview.publicVersion);
    expect(find.byType(ConnectScreen), findsNothing);
  });

  for (final hasUpdate in [false, true]) {
    testWidgets('Study preview primary handles an existing copy with update=$hasUpdate', (tester) async {
      useWorkspace('2.34.0', 'owner');
      final item = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json')).items
          .whereType<MixedCommunityPreview>()
          .single;
      final preview = item.preview;
      repo.copy = CommunityForkReceipt(
        publicDeckId: preview.publicDeckId,
        publicVersion: preview.publicVersion - (hasUpdate ? 1 : 0),
        deckId: 'copy',
      );
      final container = await show(tester, const FeedScreen());
      await tester.fling(find.byType(PageView), const Offset(0, -500), 1800);
      await tester.pumpAndSettle();
      final label = hasUpdate ? 'New version · Update' : 'Resume';
      final primary = find.byTooltip(label).hitTestable();
      expect(primary, findsOneWidget);
      await tester.tap(primary);
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
      if (hasUpdate) {
        expect(find.text('What’s changing'), findsOneWidget);
        expect(repo.calls, contains('diff:copy:${preview.publicVersion}:null'));
      } else {
        expect(container.read(feedControllerProvider).selectedDeckId, 'copy');
      }
    });
  }

  for (final (locale, label, studyTab) in [('en', 'Resume', 'Study'), ('zh', '继续', '学习')]) {
    testWidgets('joined preview keeps its visible label in its accessible name at 360 dp and 200% in $locale', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final semantics = tester.ensureSemantics();
      try {
        useWorkspace('2.34.0', 'owner');
        final preview = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json')).items
            .whereType<MixedCommunityPreview>()
            .single
            .preview;
        repo.copy = CommunityForkReceipt(
          publicDeckId: preview.publicDeckId,
          publicVersion: preview.publicVersion,
          deckId: 'copy',
        );
        await show(tester, const FeedScreen(), locale: locale, textScale: 2, withPhoneInsets: true);
        final viewport = tester.getRect(find.byType(PageView));
        await tester.flingFrom(
          Offset(viewport.left + 8, viewport.top + viewport.height * .8),
          Offset(0, -viewport.height * .65),
          1800,
        );
        await tester.pumpAndSettle();

        final pill = find.byKey(const ValueKey('join-preview-deck')).hitTestable();
        final button = find.descendant(of: pill, matching: find.byType(TextButton));
        final visibleLabel = find.descendant(of: button, matching: find.byType(Text));
        final wording = tester.widget<Text>(visibleLabel).data!;
        expect(wording, label);
        expect(tester.getSemantics(button).label, contains(wording));
        expect(find.widgetWithText(NavigationDestination, studyTab).hitTestable(), findsOneWidget);
        expect(wording, isNot(studyTab));
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: visibleLabel, matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(paragraph.size.width + .01));
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('empty following and filtered catalog show the relevant message', (tester) async {
    repo.followed = false;
    repo.emptyCatalog = true;
    await show(tester, const CommunityCatalogScreen());
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(find.text('Decks you follow are listed here, and you’ll see when there’s a new version.'), findsOneWidget);
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'geometry');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('No matching decks.'), findsOneWidget);
  });

  testWidgets('the catalog starts with popular decks and can show the newest', (tester) async {
    await show(tester, const CommunityCatalogScreen());
    expect(repo.catalogSorts, [CatalogSort.popular]);
    await tester.tap(find.byKey(const ValueKey('catalog-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    expect(repo.catalogSorts, [CatalogSort.popular, CatalogSort.newest]);
    expect(find.widgetWithText(ActionChip, 'Newest'), findsOneWidget);
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('catalog-sort')), findsNothing);
  });

  testWidgets('an older server keeps its own catalog order', (tester) async {
    session = Session(
      mode: session.mode,
      baseUrl: session.baseUrl,
      serverInfo: ServerInfo.fromJson({...session.serverInfo.toJson(), 'protocol_version': '2.39.0'}),
      accountCredentials: session.accountCredentials,
      workspaceCredentials: session.workspaceCredentials,
    );
    await show(tester, const CommunityCatalogScreen());
    expect(repo.catalogSorts, [null]);
    expect(find.byKey(const ValueKey('catalog-sort')), findsNothing);
  });

  testWidgets('a deck of mine can be taken down but not hidden, blocked or reported', (tester) async {
    repo.ownsDecks = true;
    await show(tester, const CommunityDeckScreen(id: 'public-deck-7'));
    await tester.tap(find.byKey(const ValueKey('deck-more')));
    await tester.pumpAndSettle();
    expect(find.text('Stop sharing'), findsOneWidget);
    for (final other in ['Hide deck', 'Block author', 'Report this deck']) {
      expect(find.text(other), findsNothing);
    }
  });

  testWidgets('a deck is shared with its title and link', (tester) async {
    await show(tester, const CommunityDeckScreen(id: 'public-deck-7'));
    await tester.tap(find.byKey(const ValueKey('share-deck')));
    await tester.pumpAndSettle();
    expect(shared.single.$1, isNotEmpty);
    expect(shared.single.$2, repo.shareLink('public-deck-7'));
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
      Completer<void>? utterance;
      messenger.setMockMethodCallHandler(speech, (call) async {
        calls.add(call.method);
        if (call.method == 'speak') {
          final pending = utterance = Completer<void>();
          await pending.future;
        } else if (call.method == 'stop') {
          utterance?.complete();
          utterance = null;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(speech, null));
      expect(defaultTargetPlatform, TargetPlatform.android);
      final c = await show(tester, guest ? const RootGate() : const FeedScreen(), guest: guest);
      if (!guest) {
        await tester.fling(find.byType(PageView), const Offset(0, -450), 1800);
        await tester.pumpAndSettle();
      }
      final read = find.byTooltip('Speak: Multiply side by side.').hitTestable();
      final returnTab = guest ? 'Community' : 'Study';
      await tester.tap(find.byTooltip('Flip').hitTestable());
      await tester.pumpAndSettle();
      final answer = find.text('Multiply side by side.');
      expect(answer.hitTestable(), findsOneWidget);
      for (final other in [guest ? 'Study' : 'Community', 'My space']) {
        await tester.tap(read);
        await tester.pump(const Duration(milliseconds: 350));
        expect(calls, isNotEmpty, reason: guest ? null : c.read(feedControllerProvider).lifecycle.toString());
        expect(calls.last, 'speak');
        await tester.tap(tab(other));
        await tester.pumpAndSettle();
        expect(calls.last, 'stop');
        expect(find.byTooltip('More actions').hitTestable(), findsNothing);
        await tester.tap(tab(returnTab));
        await tester.pumpAndSettle();
        expect(find.byTooltip('More actions').hitTestable(), findsOneWidget);
        expect(answer.hitTestable(), findsOneWidget);
      }
      expect(calls, ['speak', 'stop', 'speak', 'stop']);
    });
  }

  testWidgets('guest preview shares the light flick rule without learning feedback', (tester) async {
    final container = await show(tester, const RootGate(), guest: true);
    final viewport = find.byType(PageView);
    final pages = tester.widget<PageView>(viewport).controller!;
    await tester.fling(viewport, const Offset(0, -20), 450);
    await tester.pumpAndSettle();
    expect(pages.page, 0);
    await tester.fling(viewport, const Offset(0, -32), 450);
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    expect(feed.requests, isEmpty);
    expect(container.read(feedbackUploaderProvider).pending, isEmpty);
    expect((container.read(feedbackRepositoryProvider) as FakeFeedbackRepository).batches, isEmpty);
  });

  testWidgets('guest preview semantics scroll actions settle on one adjacent card', (tester) async {
    await show(tester, const RootGate(), guest: true);
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    final pagerSemantics = find.semantics.scrollable(axis: Axis.vertical);
    tester.semantics.scrollUp(scrollable: pagerSemantics);
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    tester.semantics.scrollDown(scrollable: pagerSemantics);
    await tester.pumpAndSettle();
    expect(pages.page, 0);
  });

  for (final locale in ['en', 'zh']) {
    testWidgets('guest feed sends the $locale interface language without waiting for server-info', (tester) async {
      // 新用户首屏应先看到界面语言的卡组，且首个请求不因探测协议而延后。
      await show(tester, const RootGate(), guest: true, locale: locale);
      expect(repo.guestLanguages, isNotEmpty);
      expect(repo.guestLanguages.toSet(), {locale});
      expect(find.byType(CommunityPreviewCard), findsWidgets);
    });
  }

  for (final (saved, resumes) in [
    ({'cursor': 'saved', 'index': 1, 'language': 'en'}, true),
    ({'cursor': 'saved', 'index': 1, 'language': 'zh'}, false),
    ({'cursor': 'saved', 'index': 1}, false),
  ]) {
    testWidgets('guest feed resumes a saved position only in the same language: $saved', (tester) async {
      // 游标绑定加载时的语言；旧版本保存的位置或换了语言都从头加载。
      await prefs.setString('.community.position.https://example.com/instance', jsonEncode(saved));
      await show(tester, const RootGate(), guest: true);
      expect(repo.guestCursors.first, resumes ? 'saved' : isNull);
      expect(repo.guestLanguages.first, 'en');
    });
  }

  testWidgets('switching the interface language reloads the guest feed from the start', (tester) async {
    final c = await show(tester, const RootGate(), guest: true);
    final before = repo.guestLanguages.length;
    await c.read(settingsProvider.notifier).setLocale('zh');
    await tester.pumpAndSettle();
    expect(repo.guestLanguages.skip(before), contains('zh'));
    final index = repo.guestLanguages.indexOf('zh', before);
    expect(repo.guestCursors[index], isNull);
    final saved = jsonDecode(prefs.getString('.community.position.https://example.com/instance')!) as Map;
    expect(saved['language'], 'zh');
  });

  testWidgets('guest feed falls back once when an older server rejects the language', (tester) async {
    // 2.35 服务端拒绝未知参数：本次会话改为不带语言重试，卡片照常显示。
    repo.rejectGuestLanguage = true;
    repo.guestHasNext = true;
    await show(tester, const RootGate(), guest: true);
    expect(repo.guestLanguages.take(2), ['en', null]);
    expect(find.byType(CommunityPreviewCard), findsWidgets);
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    pages.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(repo.guestLanguages.skip(2), everyElement(isNull));
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('guest preview uses the study dock with equal buttons on a phone at ${scale}x text', (tester) async {
      // 新用户未登录首屏：加入 / 翻面 / 更多三键等宽，关注不再是右侧单独的宽按钮。
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await show(tester, const RootGate(), guest: true, textScale: scale);
      final dock = find.byKey(const ValueKey('study-action-dock'));
      expect(dock, findsOneWidget);
      expect(find.byTooltip('Follow deck'), findsNothing);
      final join = find.descendant(of: dock, matching: find.byKey(const ValueKey('join-preview-deck')));
      final flip = find.descendant(of: dock, matching: find.byTooltip('Flip'));
      final more = find.descendant(of: dock, matching: find.byTooltip('More actions'));
      final widths = [
        for (final f in [join, flip, more]) tester.getSize(f.hitTestable()).width,
      ];
      expect(widths.toSet(), hasLength(1), reason: '$widths');
      final tops = [
        for (final f in [join, flip, more]) tester.getTopLeft(f).dy,
      ];
      expect(tops.toSet(), hasLength(1), reason: '$tops');
      expect(tester.takeException(), isNull);
      await tester.tap(more.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Follow deck').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('guest preview pages at 800 × 360 and 200% and its deck details scroll', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final original = AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first;
    final text = List.generate(32, (i) => 'Line of preview text $i.').join('\n');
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
      final viewport = find.byType(PageView);
      final pages = tester.widget<PageView>(viewport).controller!;
      // 长卡先在卡内滚到末尾再翻页，与学习页一致。
      for (var i = 0; i < 20 && pages.page != 1; i++) {
        await tester.drag(viewport, const Offset(0, -180));
        await tester.pumpAndSettle();
      }
      expect(pages.page, 1);
      // 横屏紧凑布局保留侧栏，但与学习页一样只放加入 / 翻面 / 更多；关注位于“更多”中。
      expect(find.byTooltip('Follow deck'), findsNothing);
      for (final finder in [
        find.byTooltip('Flip'),
        find.byTooltip('More actions'),
        find.byKey(const ValueKey('join-preview-deck')),
      ]) {
        final target = finder.hitTestable();
        expect(target, findsOneWidget, reason: finder.toString());
        expect(tester.getSize(target).shortestSide, greaterThanOrEqualTo(48), reason: finder.toString());
        expect(tester.getRect(target).bottom, lessThanOrEqualTo(tester.getTopLeft(find.byType(NavigationBar)).dy));
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.tap(find.byTooltip('More actions').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Follow deck').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Preview deck').hitTestable());
      await tester.pumpAndSettle();
      final detail = find.byType(CommunityDeckScreen);
      expect(find.descendant(of: detail, matching: find.text('Deck')), findsOneWidget);
      final list = find.byKey(const ValueKey('community-deck-preview'));
      final scroll = find.descendant(of: list, matching: find.byType(Scrollable)).first;
      final position = tester.state<ScrollableState>(scroll).position;
      expect(position.maxScrollExtent, greaterThan(0));
      await tester.dragFrom(tester.getTopLeft(scroll) + const Offset(4, 160), const Offset(0, -130));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
      expect(pages.page, 1);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('dismissing a study update survives rebuilds and only suppresses that source version', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    repo.followed = false;
    final source = Completer<PublicDeckDetail>();
    repo.pendingDetail = source.future;
    const older = CommunityFork(publicDeckId: 'public-deck-7', publicVersion: 1);
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    final olderPage = FeedPage.fromJson({
      ...page.toJson(),
      'items': [
        for (final (i, item) in page.items.indexed)
          {...item.toJson(), if (i == 0) 'card': forkCard(copyOrigin: older).toJson()},
      ],
    });
    repo.copy = CommunityForkReceipt(
      deckId: olderPage.items.first.card.deckId,
      publicDeckId: older.publicDeckId,
      publicVersion: older.publicVersion,
    );
    feed = _Feed(List.filled(6, olderPage));
    final container = await show(tester, const FeedScreen());
    final update = find.byKey(const ValueKey('community-source-update'));
    final dismiss = find.byKey(const ValueKey('dismiss-community-update'));
    final viewport = find.byKey(const ValueKey('tiktok-viewport'));
    final before = tester.getRect(viewport);
    expect(update, findsNothing);
    source.complete(repo.deck);
    repo.pendingDetail = null;
    await tester.pumpAndSettle();
    expect(update.hitTestable(), findsOneWidget);
    expect(tester.getRect(viewport), before);
    await tester.tap(dismiss);
    await tester.pumpAndSettle();
    expect(update, findsNothing);
    expect(tester.getRect(viewport), before);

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

  testWidgets('an unfollowed older copy updates in place after confirmation and displays the counts', (tester) async {
    useWorkspace('2.28.0', 'owner');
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
    repo.copy = CommunityForkReceipt(
      deckId: olderPage.items.first.card.deckId,
      publicDeckId: older.publicDeckId,
      publicVersion: older.publicVersion,
    );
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
    expect(find.textContaining('keeps its review history'), findsOneWidget);
    expect(find.textContaining('removed by the author leave your study feed'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
    repo.alternateCopy = const CommunityForkReceipt(
      deckId: 'other-copy',
      publicDeckId: 'public-deck-7',
      publicVersion: 2,
    );
    await tester.tap(tab('Study'));
    await tester.pumpAndSettle();
    await tester.tap(update);
    await tester.pumpAndSettle();
    final privateDeck = olderPage.items.first.card.deckId;
    repo.updateError = const ApiException(statusCode: 429, code: 'quota_exceeded', message: 'Capacity reached');
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Update')),
    );
    await tester.pumpAndSettle();
    expect(update, findsOneWidget);
    expect(repo.copy!.publicVersion, 1);
    repo.updateError = null;
    ScaffoldMessenger.of(tester.element(update)).clearSnackBars();
    await tester.tap(update);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Update')),
    );
    await tester.pumpAndSettle();
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
    expect(
      repo.calls.where((call) => call.startsWith('update:')),
      List.filled(2, 'update:$privateDeck:public-deck-7:2'),
    );
    expect(find.text('Updated 2, added 3, removed 1, kept 4 you edited.'), findsOneWidget);
    expect(update, findsNothing);
    expect(c.read(feedControllerProvider).items.first.card.id, olderPage.items.first.card.id);
    repo.alternateCopy = null;
    c.invalidate(currentCommunityForkProvider((publicDeckId: older.publicDeckId, deckId: null)));
    await tester.tap(tab('Community'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Joined · Keep studying'));
    await tester.pumpAndSettle();
    expect(destination(tester), MainDestination.study);
    expect(c.read(feedControllerProvider).selectedDeckId, privateDeck);
  });

  testWidgets('update confirmation reads and pages the diff at 200 percent before applying', (tester) async {
    useWorkspace('2.29.0', 'owner');
    repo.copy = const CommunityForkReceipt(publicDeckId: 'public-deck-7', publicVersion: 1, deckId: 'copy');
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    await show(tester, const CommunityDeckScreen(id: 'public-deck-7'), textScale: 2);
    final update = find.widgetWithText(FilledButton, 'Update');
    final preview = find.byKey(const ValueKey('community-deck-preview'));
    await tester.dragFrom(tester.getTopLeft(preview) + const Offset(4, 160), const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.ensureVisible(update);
    await tester.pumpAndSettle();
    await tester.tap(update.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('What’s changing'), findsOneWidget);
    expect(find.text('Unchanged: 1'), findsOneWidget);
    expect(find.text('Edited · Review history is kept'), findsOneWidget);
    expect(tester.widget<Text>(find.text('find . -type f')).style?.fontFamily, 'monospace');
    expect(repo.updateCommand, isNull);
    final more = find.text('Load more changes');
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Removed · Leaves Study, review history is kept'), findsOneWidget);
    expect(find.text('Your version is kept, with its review history'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final confirm = find.widgetWithText(FilledButton, 'Update').hitTestable();
    expect(tester.getSize(confirm).height, greaterThanOrEqualTo(48));
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(repo.updateCommand?.previewToken, loadFixture('community-fork-diff.json')['preview_token']);
    expect(repo.calls.where((call) => call.startsWith('diff:')), ['diff:copy:2:null', 'diff:copy:2:next']);
    semantics.dispose();
  });

  for (final choice in ['Cancel', 'Join anyway', 'Open Existing shell deck']) {
    testWidgets('catalog join checks overlap before choosing $choice', (tester) async {
      useWorkspace('2.29.0', 'owner');
      final content = _ExistingContent();
      repo.overlap = const CommunityForkOverlap(
        4,
        [CommunityOverlapDeck('existing', 'Existing shell deck', 3, true)],
        false,
        false,
      );
      await show(tester, const CommunityCatalogScreen(), content: content, textScale: 2);
      final join = find.widgetWithText(FilledButton, 'Add to study').first;
      await tester.ensureVisible(join);
      await tester.tap(join.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('You may already have these cards'), findsOneWidget);
      expect(find.text('3 of 4 cards overlap'), findsOneWidget);
      expect(find.text('From the same Community deck'), findsOneWidget);
      expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
      await tester.tap(find.text(choice).hitTestable());
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('overlap:')).length, 1);
      expect(repo.calls.where((call) => call.startsWith('fork:')).length, choice == 'Join anyway' ? 1 : 0);
      expect(content.opened, choice.startsWith('Open') ? ['existing'] : isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('opening an overlapping deck can start studying that existing deck', (tester) async {
    useWorkspace('2.29.0', 'owner');
    repo.overlap = const CommunityForkOverlap(
      4,
      [CommunityOverlapDeck('existing', 'Existing shell deck', 3, true)],
      false,
      false,
    );
    final c = await show(tester, const FeedScreen(), content: _ExistingContent());
    await tester.tap(tab('Community'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add to study').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Existing shell deck').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deck-study')));
    await tester.pumpAndSettle();
    expect(destination(tester), MainDestination.study);
    expect(c.read(feedControllerProvider).selectedDeckId, 'existing');
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
  });

  testWidgets('joining into another workspace still checks overlap after the original route goes away', (tester) async {
    useWorkspace('2.29.0', 'owner');
    final workspaceGate = Completer<void>();
    repo.overlap = const CommunityForkOverlap(
      4,
      [CommunityOverlapDeck('existing', 'Private shell deck', 2, false)],
      false,
      false,
    );
    final c = await show(
      tester,
      Consumer(
        builder: (context, ref, child) {
          final tenant = ref.watch(sessionProvider)?.user?.tenantId;
          return tenant == 'one' ? const CommunityCatalogScreen() : const Scaffold(body: Text('New scope'));
        },
      ),
      workspaceGate: workspaceGate,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add to study').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other workspace'));
    await tester.pumpAndSettle();
    expect(find.byType(CommunityCatalogScreen), findsNothing);
    expect(repo.calls.where((call) => call.startsWith('overlap:')), isEmpty);
    workspaceGate.complete();
    await tester.pumpAndSettle();
    expect(c.read(sessionProvider)?.user?.tenantId, 'two');
    expect(find.text('You may already have these cards'), findsOneWidget);
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
    await tester.tap(find.text('Join anyway'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((call) => call.startsWith('fork:')).length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('resumed guest join runs overlap before the original displayed version is copied', (tester) async {
    useWorkspace('2.29.0', 'owner');
    repo.overlap = const CommunityForkOverlap(
      4,
      [CommunityOverlapDeck('existing', 'Previous edition', 1, true)],
      false,
      false,
    );
    await show(
      tester,
      const FeedScreen(),
      intent: (server: session.baseUrl, action: CommunityAction.add, deckId: 'public-deck-7', version: 1, cardId: null),
    );
    expect(find.text('You may already have these cards'), findsOneWidget);
    expect(repo.calls, contains('overlap:public-deck-7:1'));
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
    await tester.tap(find.text('Join anyway'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('fork:public-deck-7:1'));
  });

  for (final protocol in ['2.25.0', '2.26.0']) {
    for (final role in ['owner', 'admin', 'editor', 'learner']) {
      for (final entry in ['Study', 'catalog', 'detail']) {
        testWidgets('$protocol $role confirms the permitted action from $entry', (tester) async {
          useWorkspace(protocol, role);
          const older = CommunityFork(publicDeckId: 'public-deck-7', publicVersion: 1);
          final page = FeedPage.fromJson(loadFixture('feed-page.json'));
          final olderPage = FeedPage.fromJson({
            ...page.toJson(),
            'items': [
              for (final (index, item) in page.items.indexed)
                {...item.toJson(), if (index == 0) 'card': forkCard(copyOrigin: older).toJson()},
            ],
          });
          final privateDeck = olderPage.items.first.card.deckId;
          repo.copy = CommunityForkReceipt(
            publicDeckId: older.publicDeckId,
            publicVersion: older.publicVersion,
            deckId: privateDeck,
          );
          if (entry == 'detail') repo.followed = false;
          feed = _Feed(List.filled(6, olderPage));
          await show(tester, const FeedScreen());
          final Finder action;
          if (entry == 'Study') {
            action = find.byKey(const ValueKey('community-source-update'));
          } else {
            await tester.tap(tab('Community'));
            await tester.pumpAndSettle();
            if (entry == 'detail') {
              await tester.tap(find.text('Squares').hitTestable());
              await tester.pumpAndSettle();
              action = find.widgetWithText(FilledButton, 'Update');
            } else {
              action = find.widgetWithText(FilledButton, 'New version · Update');
            }
          }
          expect(action.hitTestable(), findsOneWidget);
          final inPlace = protocol == '2.26.0' && role == 'owner';
          await tester.tap(action);
          await tester.pumpAndSettle();
          expect(
            find.textContaining(inPlace ? 'keeps its review history' : 'added as a separate deck'),
            findsOneWidget,
          );
          await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
          await tester.pumpAndSettle();
          bool isWrite(String call) => call.startsWith('fork:') || call.startsWith('update:');
          expect(repo.calls.where(isWrite), isEmpty);
          await tester.tap(action);
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.widgetWithText(FilledButton, inPlace ? 'Update' : 'Add new version'),
            ),
          );
          await tester.pumpAndSettle();
          expect(repo.calls.where(isWrite), [
            if (inPlace) 'update:$privateDeck:public-deck-7:2' else if (role != 'learner') 'fork:public-deck-7:2',
          ]);
          expect(repo.calls.any((call) => call.startsWith('lookup:')), protocol == '2.26.0');
        });
      }
    }
  }

  testWidgets('My space shows identity, learning counts and account routes', (tester) async {
    await show(tester, const FeedScreen());
    await tester.tap(tab('My space'));
    await tester.pumpAndSettle();
    expect(find.text(session.user!.displayName), findsOneWidget);
    expect(find.textContaining('public server'), findsOneWidget);
    expect(find.text(session.baseUrl), findsNothing);
    expect(find.bySemanticsLabel(RegExp(r'^Due [0-9]+$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Studied [0-9]+$')), findsOneWidget);
    expect(find.text('All your cards, saved ones and your history'), findsOneWidget);
    expect(find.text('Create and edit decks'), findsOneWidget);
    // 技术性的入口不在“我的”和设置首页，都在“高级”里。
    expect(find.textContaining('MCP'), findsNothing);
    final settings = find.widgetWithText(ListTile, 'Settings');
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.textContaining('MCP'), findsNothing);
    expect(find.textContaining(session.baseUrl), findsNothing);
    final advanced = find.byKey(const ValueKey('advanced-settings'));
    await tester.scrollUntilVisible(advanced, 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(advanced);
    await tester.pumpAndSettle();
    await tester.tap(advanced);
    await tester.pumpAndSettle();
    for (final entry in ['byo-ai-settings', 'mcp-help', 'connected-apps', 'server-info', 'plan-usage']) {
      expect(find.byKey(ValueKey(entry)), findsOneWidget, reason: entry);
    }
    expect(find.textContaining(session.baseUrl), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(destination(tester), MainDestination.profile);
  });

  testWidgets('first launch routes from the build-time server setting', (tester) async {
    await show(tester, const RootGate(), guest: true, useBuildDefault: true);
    const configured = String.fromEnvironment('MEMOSWISH_DEFAULT_SERVER_URL');
    if (parsePublicServerUrl(configured) == null) {
      final input = find.byKey(const ValueKey('server-url-field'));
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(repo.calls, isEmpty);
    } else {
      expect(find.byType(PageView), findsOneWidget);
      expect(find.byType(ConnectScreen), findsNothing);
      expect(repo.calls, ['guest']);
    }
  });

  testWidgets('first run restores guest position locally and gates a fork at public sign-in', (tester) async {
    final c = await show(tester, const RootGate(), guest: true);
    expect(find.widgetWithText(NavigationDestination, 'Community'), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.byType(ConnectScreen), findsNothing);
    await tester.fling(find.byType(PageView), const Offset(0, -550), 1400);
    await tester.pumpAndSettle();
    expect(prefs.containsKey('.community.position.https://example.com/instance'), isTrue);
    expect(c.read(feedbackUploaderProvider.exists), isFalse);
    await tester.tap(find.byKey(const ValueKey('join-preview-deck')).hitTestable());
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
      intent: (server: session.baseUrl, action: CommunityAction.agent, deckId: null, version: null, cardId: null),
    );
    expect(find.text('Connect an AI assistant (MCP)'), findsOneWidget);
    expect(find.text('https://example.com/instance/mcp'), findsOneWidget);
  });
  for (final sameServer in [true, false]) {
    testWidgets('guest intent is consumed only on its original instance: same=$sameServer', (tester) async {
      final c = await show(
        tester,
        const FeedScreen(),
        intent: (
          server: sameServer ? session.baseUrl : 'https://example.com/another',
          cardId: null,
          action: CommunityAction.follow,
          deckId: 'deck',
          version: 2,
        ),
      );
      expect(repo.calls.contains('subscribe:deck:true'), sameServer);
      expect(c.read(pendingCommunityIntentProvider), isNull);
    });
  }
  testWidgets('mixed feed settles every swipe during narration and explicit audio pause', (tester) async {
    final fixture = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json'));
    final own = fixture.items.whereType<MixedLearningItem>().single.learning;
    final community = fixture.items.whereType<MixedCommunityPreview>().single;
    feed = _Feed([
      CommunityFeedPage(
        MixedFeedPage(
          sessionId: fixture.sessionId,
          items: [MixedLearningItem(own), community, community],
          nextCursor: fixture.nextCursor,
          prefetch: fixture.prefetch,
          generatedAt: fixture.generatedAt,
        ),
      ),
      FeedPage(
        sessionId: fixture.sessionId,
        items: [FeedItem(slot: own.slot + 1, reason: own.reason, card: own.card)],
        nextCursor: fixture.nextCursor,
        prefetch: fixture.prefetch,
        generatedAt: fixture.generatedAt,
      ),
    ]);
    const speech = MethodChannel('com.memoswish.app/community-speech');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    Completer<void>? utterance;
    messenger.setMockMethodCallHandler(speech, (call) async {
      calls.add(call.method);
      if (call.method == 'speak') {
        final pending = utterance = Completer<void>();
        await pending.future;
      } else if (call.method == 'stop') {
        utterance?.complete();
        utterance = null;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(speech, null));
    final c = await show(tester, const FeedScreen());
    final controller = c.read(feedControllerProvider.notifier);
    final viewport = find.byType(PageView);
    final original = tester.widget<PageView>(viewport);
    expect(c.read(feedControllerProvider).speaking, isTrue);
    controller.dispatch(const SpeechLoopCompleted(0));
    await tester.pump();
    expect(tester.widget<PageView>(viewport), same(original));
    controller.dispatch(const SpeechStarted(0));

    Future<void> swipe(int index, {bool forward = true}) async {
      final height = tester.getSize(viewport).height;
      await tester.fling(viewport, Offset(0, height * (forward ? -.7 : .7)), 1800);
      final frames = await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(frames, lessThanOrEqualTo(60), reason: 'Settle one page at a 16 ms widget-test cadence');
      expect(original.controller!.page, index);
      expect(c.read(feedControllerProvider).currentIndex, index);
    }

    clock.advance(const Duration(seconds: 1));
    await swipe(1);
    expect(c.read(feedControllerProvider).lifecycle, isA<FeedPaused>());
    expect(c.read(feedControllerProvider).emittedFeedback, 1);
    expect(find.text('Resume audio').hitTestable(), findsNothing);
    await tester.tap(find.byTooltip('Speak: How do we find the area?').hitTestable());
    await tester.pump(const Duration(milliseconds: 350));
    expect(calls, ['speak']);
    await swipe(2);
    expect(calls, ['speak', 'stop']);
    controller.onAppPaused();
    await swipe(3);
    expect(c.read(feedControllerProvider).lifecycle, isA<FeedPaused>());
    expect(c.read(feedControllerProvider).emittedFeedback, 1);
    controller.onAppResumed();
    await tester.pumpAndSettle();
    expect(c.read(feedControllerProvider).lifecycle, isA<FeedPlaying>());
    await swipe(4);
    expect(find.byType(FeedEndCard).hitTestable(), findsOneWidget);
    await swipe(3, forward: false);
    expect(find.byType(CommunityPreviewCard).hitTestable(), findsNothing);
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
  });

  testWidgets('backgrounding Study on the end card uploads both queued exposures once', (tester) async {
    // 旧服务端没有学习终点，答案留到转入后台时才上传。
    final page = FeedPage.fromJson({...loadFixture('feed-page.json'), 'next_cursor': '', 'progress': null});
    feed = _Feed([page]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final c = await show(tester, const FeedScreen());
    final viewport = find.byType(PageView);
    final uploader = c.read(feedbackUploaderProvider);
    final feedback = c.read(feedbackRepositoryProvider) as FakeFeedbackRepository;

    for (final index in [1, 2]) {
      clock.advance(const Duration(seconds: 1));
      await tester.fling(viewport, Offset(0, -tester.getSize(viewport).height * .8), 1800);
      await tester.pumpAndSettle();
      expect(c.read(feedControllerProvider).currentIndex, index);
    }
    expect(c.read(feedControllerProvider).lifecycle, isA<FeedEnd>());
    expect(find.byType(FeedEndCard).hitTestable(), findsOneWidget);
    final queued = uploader.pending.map((entry) => entry.event).toList();
    expect(queued.map((event) => event.slot), page.items.map((item) => item.slot));
    expect(feedback.batches, isEmpty);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(feedback.batches, hasLength(1));
    expect(feedback.batches.single.sessionId, page.sessionId);
    expect(feedback.batches.single.events, queued);
    expect(uploader.pending, isEmpty);
  });

  for (final (name, dragDistance, settledIndex) in [
    ('while idle', null, 2),
    ('during a drag to the previous page', .8, 1),
    ('during a drag that snaps back to the tail', .15, 2),
  ]) {
    testWidgets('late continuation $name starts an exposure only when its card settles', (tester) async {
      final fixture = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json'));
      final own = fixture.items.whereType<MixedLearningItem>().single.learning;
      final next = FeedPage(
        sessionId: fixture.sessionId,
        items: [FeedItem(slot: own.slot + 1, reason: own.reason, card: own.card)],
        nextCursor: fixture.nextCursor,
        prefetch: fixture.prefetch,
        generatedAt: fixture.generatedAt,
      );
      final gate = Completer<void>();
      feed = _Feed([CommunityFeedPage(fixture), next])..continuationGate = gate.future;
      final c = await show(tester, const FeedScreen());
      final viewport = find.byType(PageView);
      final pages = tester.widget<PageView>(viewport).controller!;
      Future<void> nextPage() async {
        await tester.fling(viewport, Offset(0, -tester.getSize(viewport).height * .8), 1800);
        await tester.pumpAndSettle();
      }

      await nextPage();
      expect(pages.page, 1);
      expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
      await nextPage();
      expect(pages.page, 2);
      expect(c.read(feedControllerProvider).lifecycle, isA<FeedEnd>());
      expect(tester.widget<FeedEndCard>(find.byType(FeedEndCard).hitTestable()).loading, isTrue);
      final controller = c.read(feedControllerProvider.notifier);
      final uploader = c.read(feedbackUploaderProvider);
      final feedbackBefore = uploader.pending.toList();
      expect(controller.tracker.isActive, isFalse);

      final gesture = dragDistance == null ? null : await tester.startGesture(tester.getCenter(viewport));
      if (gesture != null) {
        final height = tester.getSize(viewport).height;
        await gesture.moveBy(const Offset(0, 24));
        await gesture.moveBy(Offset(0, height * dragDistance! - 24));
        await tester.pump();
        expect(pages.page, allOf(greaterThan(1), lessThan(2)));
      }
      gate.complete();
      await tester.pumpAndSettle();
      expect(c.read(feedControllerProvider).entries, hasLength(3));
      if (gesture != null) {
        expect(controller.tracker.isActive, isFalse);
        expect(c.read(feedControllerProvider).currentIndex, 2);
        await gesture.up();
        await tester.pumpAndSettle();
      }

      expect(pages.page, settledIndex);
      expect(c.read(feedControllerProvider).currentIndex, settledIndex);
      expect(controller.tracker.isActive, settledIndex == 2);
      expect(uploader.pending, feedbackBefore);
      if (settledIndex == 2) {
        expect(c.read(feedControllerProvider).lifecycle, isA<FeedPlaying>());
        expect(find.text('serendipity').hitTestable(), findsOneWidget);
      } else {
        expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
      }
    });
  }

  for (final scenario in ['interrupted snap', 'Profile to Content', 'return to Study', 'return from a covered route']) {
    testWidgets('late continuation waits for the visible idle Study page: $scenario', (tester) async {
      final fixture = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json'));
      final own = fixture.items.whereType<MixedLearningItem>().single.learning;
      final next = FeedPage(
        sessionId: fixture.sessionId,
        items: [FeedItem(slot: own.slot + 1, reason: own.reason, card: own.card)],
        nextCursor: fixture.nextCursor,
        prefetch: fixture.prefetch,
        generatedAt: fixture.generatedAt,
      );
      final gate = Completer<void>();
      feed = _Feed([CommunityFeedPage(fixture), next])..continuationGate = gate.future;
      final c = await show(tester, const FeedScreen());
      final viewport = find.byType(PageView);
      final pages = tester.widget<PageView>(viewport).controller!;
      final controller = c.read(feedControllerProvider.notifier);
      final uploader = c.read(feedbackUploaderProvider);
      final feedback = c.read(feedbackRepositoryProvider) as FakeFeedbackRepository;

      for (final index in [1, 2]) {
        await tester.fling(viewport, Offset(0, -tester.getSize(viewport).height * .8), 1800);
        await tester.pumpAndSettle();
        expect(pages.page, index);
      }
      expect(c.read(feedControllerProvider).lifecycle, isA<FeedEnd>());
      expect(controller.tracker.isActive, isFalse);
      final pendingBefore = uploader.pending.toList();
      final emittedBefore = c.read(feedControllerProvider).emittedFeedback;
      final batchesBefore = feedback.batches.length;

      void expectNoExposure() {
        expect(controller.tracker.isActive, isFalse);
        expect(uploader.pending, pendingBefore);
        expect(c.read(feedControllerProvider).emittedFeedback, emittedBefore);
        expect(feedback.batches, hasLength(batchesBefore));
      }

      if (scenario == 'interrupted snap') {
        final height = tester.getSize(viewport).height;
        await tester.fling(viewport, Offset(0, height * .25), 1800);
        expect(pages.page, allOf(greaterThan(1.5), lessThan(2)));
        gate.complete();
        await tester.pump();
        expect(c.read(feedControllerProvider).entries, hasLength(3));

        final heldPage = pages.page;
        final secondTouch = await tester.startGesture(tester.getTopLeft(viewport) + const Offset(32, 32));
        await tester.pump(const Duration(milliseconds: 300));
        expect(pages.page, heldPage);
        expect(c.read(feedControllerProvider).currentIndex, 2);
        expectNoExposure();
        clock.advance(const Duration(seconds: 3));
        await secondTouch.moveBy(const Offset(0, 24));
        await secondTouch.moveBy(Offset(0, height * .7));
        await secondTouch.up();
        await tester.pumpAndSettle();
        expect(pages.page, 1);
        expect(c.read(feedControllerProvider).currentIndex, 1);
        expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
        expectNoExposure();
        return;
      }

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      if (scenario == 'return from a covered route') {
        unawaited(navigator.push<void>(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Cover')))));
      } else {
        await tester.tap(tab('My space'));
      }
      await tester.pumpAndSettle();
      gate.complete();
      await tester.pumpAndSettle();
      expect(c.read(feedControllerProvider).entries, hasLength(3));
      expectNoExposure();
      clock.advance(const Duration(seconds: 3));

      if (scenario == 'Profile to Content') {
        final content = find.widgetWithText(ListTile, 'My content');
        await tester.ensureVisible(content);
        await tester.tap(content);
        await tester.pumpAndSettle();
        expect(c.read(feedControllerProvider).lifecycle, isA<FeedIdle>());
        expectNoExposure();
        return;
      }

      final shownAt = clock.nowUtc();
      if (scenario == 'return from a covered route') {
        navigator.pop();
      } else {
        await tester.tap(tab('Study'));
      }
      await tester.pumpAndSettle();
      expect(pages.page, 2);
      expect(controller.tracker.currentSlot, own.slot + 1);
      expect(controller.tracker.currentDwellMs(), 0);
      // 往回翻只有看过答案才算学过这张卡片。
      controller.onFlipped(2, toBack: true);
      clock.advance(const Duration(seconds: 1));
      await tester.fling(viewport, Offset(0, tester.getSize(viewport).height * .8), 1800);
      await tester.pumpAndSettle();
      expect(pages.page, 1);
      final events = [
        for (final queued in uploader.pending) queued.event,
        for (final batch in feedback.batches.skip(batchesBefore)) ...batch.events,
      ];
      final event = events.singleWhere((event) => event.slot == own.slot + 1);
      expect(event.slot, own.slot + 1);
      expect(event.shownAt, shownAt);
      expect(event.dwellTimeMs, 1000);
    });
  }

  testWidgets('vertical swipes page from preview copy controls and horizontal content', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final original = AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first;
    repo.guestPreview = CommunityPreview.fromJson({
      ...original.toJson(),
      'snapshot': {
        ...original.snapshot.toJson(),
        'cards': [
          for (final (i, card) in original.snapshot.cards.indexed)
            {
              ...card.toJson(),
              if (i == original.cardIndex)
                'front': [
                  const CodeBlock(language: 'shell', source: 'printf hello').toJson(),
                  const TableBlock(header: ['First', 'Second', 'Third'], rows: []).toJson(),
                ],
            },
        ],
      },
    });
    await show(tester, const RootGate(), guest: true);
    final viewport = find.byType(PageView);
    final pages = tester.widget<PageView>(viewport).controller!;
    final copy = find.byIcon(Icons.content_copy).hitTestable();
    expect(copy, findsOneWidget);
    await tester.flingFrom(tester.getCenter(copy), Offset(0, -tester.getSize(viewport).height * .7), 1800);
    await tester.pumpAndSettle();
    expect(pages.page, 1);

    final table = find.byType(Table).hitTestable();
    final horizontalScroll = find.ancestor(of: table, matching: find.byType(Scrollable)).first;
    final position = tester.state<ScrollableState>(horizontalScroll).position;
    expect(position.axis, Axis.horizontal);
    await tester.dragFrom(tester.getCenter(table), const Offset(-95, 0));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(pages.page, 1);
    await tester.flingFrom(tester.getCenter(table), Offset(0, -tester.getSize(viewport).height * .7), 1800);
    await tester.pumpAndSettle();
    expect(pages.page, 2);
    expect(find.byType(FeedEndCard).hitTestable(), findsOneWidget);
  });

  testWidgets('guest pages through a second response and the end card without signing in', (tester) async {
    repo.guestHasNext = true;
    final c = await show(tester, const RootGate(), guest: true);
    final viewport = find.byType(PageView);
    final pages = tester.widget<PageView>(viewport).controller!;
    for (final index in [1, 2, 3, 4, 3]) {
      final height = tester.getSize(viewport).height;
      await tester.fling(viewport, Offset(0, height * (index == 3 && pages.page == 4 ? .7 : -.7)), 1800);
      final frames = await tester.pumpAndSettle(const Duration(milliseconds: 8));
      expect(frames, lessThanOrEqualTo(120), reason: 'Settle one page at an 8 ms widget-test cadence');
      expect(pages.page, index);
      expect(find.byType(FeedEndCard).hitTestable(), index == 4 ? findsOneWidget : findsNothing);
      expect(find.byType(ConnectScreen), findsNothing);
    }
    for (final (arrow, index) in [(LogicalKeyboardKey.arrowDown, 4), (LogicalKeyboardKey.arrowUp, 3)]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(arrow);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(pages.page, index);
      expect(find.byType(FeedEndCard).hitTestable(), index == 4 ? findsOneWidget : findsNothing);
    }
    expect(repo.calls, ['guest', 'guest']);
    expect(c.read(pendingCommunityIntentProvider), isNull);
  });

  testWidgets('mixed preview has no outbox event and a confirmed own-only setting clears the viewport', (tester) async {
    final c = await show(tester, const FeedScreen());
    final before = c.read(feedControllerProvider);
    expect(
      find.byType(PageView),
      findsOneWidget,
      reason: '${before.lifecycle} ${before.error} ${feed.requests} ${repo.calls}',
    );
    clock.advance(const Duration(seconds: 1));
    await tester.fling(find.byType(PageView), const Offset(0, -550), 1800);
    await tester.pumpAndSettle();
    expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
    expect(c.read(feedControllerProvider.notifier).tracker.isActive, isFalse);
    expect(c.read(feedControllerProvider).emittedFeedback, 1);
    await tester.tap(find.byTooltip('Flip').hitTestable());
    await tester.pump();
    await c.read(communityPreferenceProvider.notifier).save(true);
    await tester.pumpAndSettle();
    expect(find.byType(CommunityPreviewCard), findsNothing);
    expect(c.read(communityVisibleProvider), isFalse);
    expect(c.read(feedControllerProvider).emittedFeedback, 1);
    expect(repo.calls, contains('patch'));
  });
  FeedPage emptyPage() {
    final page = testPage(1);
    return FeedPage(
      sessionId: page.sessionId,
      items: const [],
      nextCursor: page.nextCursor,
      prefetch: page.prefetch,
      generatedAt: page.generatedAt,
    );
  }

  FeedPage previewPage() {
    final page = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json'));
    return CommunityFeedPage(
      MixedFeedPage(
        mode: 'discover',
        sessionId: page.sessionId,
        items: [...page.items.whereType<MixedCommunityPreview>()],
        nextCursor: page.nextCursor,
        prefetch: page.prefetch,
        generatedAt: page.generatedAt,
      ),
    );
  }

  testWidgets('an empty study list leads to community browsing, which never records a review', (tester) async {
    feed = _Feed([emptyPage()])..discoverPages = [previewPage()];
    final c = await show(tester, const FeedScreen());
    expect(find.byType(CommunityPreviewCard), findsNothing);
    expect(find.textContaining('Add a deck you like from the community'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Browse community cards'));
    await tester.pumpAndSettle();
    expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
    expect(feed.requests, hasLength(1));
    expect(feed.discoverRequests.first.cursor, isNull);
    expect(c.read(feedControllerProvider).discovering, isTrue);
    clock.advance(const Duration(seconds: 5));
    await tester.fling(find.byType(PageView), const Offset(0, -550), 1800);
    await tester.pumpAndSettle();
    expect(c.read(feedControllerProvider).emittedFeedback, 0);
    await c.read(communityPreferenceProvider.notifier).save(true);
    await tester.pumpAndSettle();
    expect(c.read(feedControllerProvider).discovering, isFalse);
    expect(find.byType(CommunityPreviewCard), findsNothing);
    expect(find.text('Browse community cards'), findsNothing);
  });

  testWidgets('older servers open the community catalog instead of card browsing', (tester) async {
    useWorkspace('2.37.0', 'owner');
    feed = _Feed([emptyPage()]);
    await show(tester, const FeedScreen());
    await tester.tap(find.widgetWithText(FilledButton, 'Browse community cards'));
    await tester.pumpAndSettle();
    expect(find.byType(CommunityCatalogScreen), findsOneWidget);
    expect(find.byTooltip('Browse community cards'), findsNothing);
    expect(feed.discoverRequests, isEmpty);
  });

  testWidgets('the community tab opens card browsing', (tester) async {
    feed.discoverPages = [previewPage()];
    final c = await show(tester, const FeedScreen());
    await tester.tap(find.widgetWithText(NavigationDestination, 'Community'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('community-menu')).hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Swipe through single cards'));
    await tester.pumpAndSettle();
    expect(c.read(feedControllerProvider).discovering, isTrue);
    expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
  });

  testWidgets('a deck can leave All decks and come back without being deselected', (tester) async {
    _ReportDiscoveryApi.inStudyList = true;
    _ReportDiscoveryApi.studyCommands.clear();
    await show(tester, const FeedScreen());
    final requests = feed.requests.length;
    await tester.tap(find.byKey(const ValueKey('deck-filter-button')).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('3 due · 8 new'), findsOneWidget);
    final toggle = find.byKey(ValueKey('deck-in-all-${_deck.id}'));
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(_ReportDiscoveryApi.studyCommands.single.toJson(), {'expected_revision': 0, 'in_study_list': false});
    expect(find.text('Not in All decks · 3 due · 8 new'), findsOneWidget);
    expect(find.byTooltip('Include in All decks'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('deck-picker-close')));
    await tester.pumpAndSettle();
    expect(feed.requests.length, greaterThan(requests));
    expect(feed.requests.last.deckId, isNull);
  });

  testWidgets('leaving a deck out takes effect after the picker closes and drops saved pages', (tester) async {
    _ReportDiscoveryApi.inStudyList = true;
    _ReportDiscoveryApi.studyCommands.clear();
    final saving = _ReportDiscoveryApi.saving = Completer<void>();
    addTearDown(() => _ReportDiscoveryApi.saving = null);
    final c = await show(tester, const FeedScreen());
    final snapshots = c.read(feedSnapshotStoreProvider);
    await snapshots.saveCachedFeedPage(testPage(1), acquiredAt: clock.nowUtc());
    expect(snapshots.loadCachedFeedPage(), isNotNull);
    await tester.tap(find.byKey(const ValueKey('deck-filter-button')).hitTestable());
    await tester.pumpAndSettle();
    final toggle = find.byKey(ValueKey('deck-in-all-${_deck.id}'));
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('deck-picker-close')));
    await tester.pumpAndSettle();
    final requests = feed.requests.length;
    saving.complete();
    await tester.pumpAndSettle();
    expect(feed.requests.length, greaterThan(requests));
    expect(feed.requests.last.deckId, isNull);
    expect(snapshots.loadCachedFeedPage(), isNull);
  });

  testWidgets('a second client reads the account setting and writes its next value', (tester) async {
    repo.own = true;
    await show(tester, const Scaffold(body: CommunityPreferenceTile()));
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(repo.own, isFalse);
    expect(repo.calls, ['get', 'patch']);
  });
  group('community list keeps its place', () {
    final scrollable = find.descendant(
      of: find.byKey(const PageStorageKey('community-catalog-list')),
      matching: find.byType(Scrollable),
    );
    List<PublicDeckSummary> summaries(int from, int count, {bool searched = false}) {
      final deck = PublicCatalogPage.fromJson(loadFixture('public-catalog-page.json')).items.first;
      return [
        for (var i = from; i < from + count; i++)
          PublicDeckSummary.fromJson({
            ...deck.toJson(),
            'public_deck_id': 'deck-$i',
            'title': 'Deck number $i',
            if (searched)
              'search_match': {
                'matching_card_count': 1,
                'snippets': ['Practise squares.'],
              },
          }),
      ];
    }

    double offset(WidgetTester tester) => tester.state<ScrollableState>(scrollable).position.pixels;

    Finder button(int i, String label) => find.descendant(
      of: find.byKey(ValueKey('catalog-deck-deck-$i')),
      matching: find.widgetWithText(FilledButton, label),
    );

    /// 读完两页共 60 个卡组，停在接近末尾的位置。
    Future<ProviderContainer> openDeep(
      WidgetTester tester, {
      Widget home = const CommunityCatalogScreen(),
      double textScale = 1,
      String locale = 'en',
    }) async {
      useWorkspace('2.29.0', 'owner');
      repo
        ..followed = false
        ..catalogPage = PublicCatalogPage(items: summaries(0, 30), nextCursor: 'two')
        ..nextCatalogPage = PublicCatalogPage(items: summaries(30, 30));
      final c = await show(tester, home, textScale: textScale, locale: locale);
      if (home is FeedScreen) {
        await tester.tap(tab('Community'));
        await tester.pumpAndSettle();
      }
      await tester.scrollUntilVisible(find.text('Load more'), 600, scrollable: scrollable);
      await tester.ensureVisible(find.text('Load more'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(button(55, 'Add to study'), 400, scrollable: scrollable);
      await tester.ensureVisible(find.byKey(const ValueKey('catalog-deck-deck-55')));
      await tester.pumpAndSettle();
      repo
        ..calls.clear()
        ..catalogCursors.clear();
      return c;
    }

    testWidgets('adding a deck deep in a paged list changes only that deck', (tester) async {
      await openDeep(tester);
      final before = offset(tester);
      expect(before, greaterThan(2000));
      final top = tester.getTopLeft(find.byKey(const ValueKey('catalog-deck-deck-55')));
      repo.forkGate = Completer();
      await tester.tap(button(55, 'Add to study'));
      await tester.pump();
      // 保存还没完成，按钮已经显示结果，其他卡组仍可加入。
      expect(button(55, 'Added'), findsOneWidget);
      expect(tester.widget<FilledButton>(button(55, 'Added')).onPressed, isNull);
      expect(tester.widget<FilledButton>(button(56, 'Add to study')).onPressed, isNotNull);
      await tester.tap(button(56, 'Add to study'));
      await tester.pump();
      expect(button(56, 'Added'), findsOneWidget);
      expect(repo.calls.where((call) => call.startsWith('fork:')), hasLength(1));

      repo.forkGate!.complete();
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:deck-55:2', 'fork:deck-56:2']);
      expect(button(55, 'Added'), findsOneWidget);
      expect(button(56, 'Added'), findsOneWidget);
      expect(offset(tester), before);
      expect(tester.getTopLeft(find.byKey(const ValueKey('catalog-deck-deck-55'))), top);
      expect(repo.catalogCursors, isEmpty);
      // 只重新读取加入的两个卡组的状态。
      expect(repo.calls.where((call) => call.startsWith('lookup:')).toSet(), {
        'lookup:deck-55:null',
        'lookup:deck-56:null',
      });
    });

    testWidgets('a failed add puts the button back and says why, without moving the list', (tester) async {
      await openDeep(tester);
      final before = offset(tester);
      repo.forkError = const NetworkException('offline');
      await tester.tap(button(55, 'Add to study'));
      await tester.pumpAndSettle();
      expect(button(55, 'Add to study'), findsOneWidget);
      expect(tester.widget<FilledButton>(button(55, 'Add to study')).onPressed, isNotNull);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(offset(tester), before);
      expect(repo.catalogCursors, isEmpty);
    });

    testWidgets('adding from search results keeps the search and the position', (tester) async {
      useWorkspace('2.32.0', 'owner');
      repo
        ..followed = false
        ..searchResponse = (_) async => PublicCatalogPage(items: summaries(0, 40, searched: true));
      final c = await show(tester, const CommunityCatalogScreen());
      await tester.enterText(find.byType(TextField), 'squares');
      (c.read(schedulerProvider) as ManualScheduler).advance(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(button(35, 'Add to study'), 400, scrollable: scrollable);
      await tester.ensureVisible(button(35, 'Add to study'));
      await tester.pumpAndSettle();
      final before = offset(tester);
      final searches = repo.searches.length;
      await tester.tap(button(35, 'Add to study'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('fork:deck-35:2'));
      expect(offset(tester), before);
      expect(repo.searches, hasLength(searches));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'squares');
    });

    testWidgets('opening a deck and coming back keeps the pages and the position', (tester) async {
      await openDeep(tester);
      final before = offset(tester);
      await tester.tap(find.text('Deck number 55').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(CommunityDeckScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(offset(tester), before);
      expect(button(55, 'Add to study'), findsOneWidget);
      expect(repo.catalogCursors, isEmpty);
    });

    testWidgets('hiding a deck removes it in place and refreshes both pages behind it', (tester) async {
      final c = await openDeep(tester);
      final before = offset(tester);
      c.read(communityRemovalsProvider.notifier).deck('deck-3');
      c.read(communityRevisionProvider.notifier).changed();
      repo
        ..catalogPage = PublicCatalogPage(items: [...summaries(0, 3), ...summaries(4, 26)], nextCursor: 'two')
        ..nextCatalogPage = PublicCatalogPage(items: summaries(30, 30));
      await tester.pumpAndSettle();
      expect(repo.catalogCursors, [null, 'two']);
      expect(offset(tester), closeTo(before, 1));
      expect(find.byKey(const ValueKey('catalog-deck-deck-55'), skipOffstage: false), findsOneWidget);
      expect(find.byKey(const ValueKey('catalog-deck-deck-3'), skipOffstage: false), findsNothing);
      // 刷新失败时保留已显示的内容。
      repo.catalogError = const NetworkException('offline');
      c.read(communityRevisionProvider.notifier).changed();
      await tester.pumpAndSettle();
      expect(offset(tester), closeTo(before, 1));
      expect(find.byKey(const ValueKey('catalog-error')), findsNothing);
    });

    Finder card(int i) => find.byKey(ValueKey('catalog-deck-deck-$i'));
    bool? ticked(WidgetTester tester, int i) =>
        tester.widget<Checkbox>(find.descendant(of: card(i), matching: find.byType(Checkbox))).value;

    testWidgets('several decks are added in one go and failures stay selected with a reason', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1000);
      addTearDown(tester.view.reset);
      await openDeep(tester, home: const FeedScreen());
      final before = offset(tester);
      final requests = feed.requests.length;
      await tester.longPress(find.text('Deck number 55').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      expect(offset(tester), before);
      for (final i in [56, 57, 58]) {
        await tester.tap(find.text('Deck number $i').hitTestable());
        await tester.pumpAndSettle();
      }
      expect(find.byType(CommunityDeckScreen), findsNothing);
      await tester.tap(find.text('Deck number 58').hitTestable());
      await tester.pumpAndSettle();
      expect(ticked(tester, 58), isFalse);
      expect(find.text('3 selected'), findsOneWidget);

      repo
        ..overlapping.add('deck-56')
        ..forkErrors['deck-57'] = const ApiException(statusCode: 409, code: 'conflict', message: 'busy');
      await tester.tap(find.text('Add 3 decks'));
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:deck-55:2', 'fork:deck-57:2']);
      expect(find.text('Added 1 of 3. The others are still selected.'), findsOneWidget);
      expect(find.text('2 selected'), findsOneWidget);
      expect(find.descendant(of: card(56), matching: find.textContaining('cards you already have')), findsOneWidget);
      expect(ticked(tester, 56), isTrue);
      expect(ticked(tester, 57), isTrue);
      expect(find.descendant(of: card(55), matching: find.byType(Checkbox)), findsNothing);
      expect(offset(tester), before);
      expect(repo.catalogCursors, isEmpty);

      // 重试只提交剩下的，全部成功后退出选择。
      repo
        ..calls.clear()
        ..overlapping.clear()
        ..forkErrors.clear();
      await tester.tap(find.text('Add 2 decks'));
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:deck-56:2', 'fork:deck-57:2']);
      expect(find.byKey(const ValueKey('catalog-add-selected')), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(offset(tester), before);
      expect(feed.requests, hasLength(requests));
      await tester.tap(tab('Study'));
      await tester.pumpAndSettle();
      expect(feed.requests, hasLength(requests + 1));
    });

    testWidgets('a lost connection stops the batch and back leaves selection before the page', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1000);
      addTearDown(tester.view.reset);
      await openDeep(tester, home: const FeedScreen());
      await tester.tap(find.byKey(const ValueKey('community-menu')).hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick several to add'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('catalog-add-selected'))).onPressed, isNull);
      for (final i in [55, 56, 57]) {
        await tester.tap(find.text('Deck number $i').hitTestable());
        await tester.pumpAndSettle();
      }
      repo.forkErrors['deck-55'] = const NetworkException('offline');
      await tester.tap(find.text('Add 3 decks'));
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:deck-55:2']);
      expect(find.text('No decks were added. They’re still selected.'), findsOneWidget);
      expect(find.text('3 selected'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsNothing);
      expect(destination(tester), MainDestination.community);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(destination(tester), MainDestination.study);
    });

    testWidgets('a deck selected while others are being added stays selected', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1000);
      addTearDown(tester.view.reset);
      final c = await openDeep(tester);
      c.read(catalogSelectionProvider.notifier).start(summaries(55, 1).single);
      await tester.pumpAndSettle();
      final gate = repo.forkGate = Completer();
      await tester.tap(find.text('Add 1 deck'));
      await tester.pump();
      await tester.tap(find.text('Deck number 56').hitTestable());
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Added 1 deck to your learning'), findsOneWidget);
      expect(c.read(catalogSelectionProvider)!.keys, ['deck-56']);
      await tester.tap(find.text('Add 1 deck'));
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:deck-55:2', 'fork:deck-56:2']);
      expect(c.read(catalogSelectionProvider), isNull);
    });

    testWidgets('leaving the catalog still saves every deck already shown as added', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1200);
      addTearDown(tester.view.reset);
      useWorkspace('2.29.0', 'owner');
      repo.catalogPage = PublicCatalogPage(items: summaries(0, 4));
      await show(tester, const Scaffold(body: Text('home')));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      Future<void> openCatalog() async {
        unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const CommunityCatalogScreen())));
        await tester.pumpAndSettle();
      }

      await openCatalog();
      final gate = repo.forkGate = Completer();
      await tester.tap(button(0, 'Add to study'));
      await tester.pump();
      await tester.tap(button(1, 'Add to study'));
      await tester.pump();
      expect(button(1, 'Added'), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:deck-0:2', 'fork:deck-1:2']);

      // 连续加入只提示一次，不会排队。
      expect(find.text('Added to your learning'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);

      // 多选也一样，没能加入的回来后仍在选择中。
      await openCatalog();
      repo
        ..calls.clear()
        ..forkGate = Completer()
        ..forkErrors['deck-3'] = const ApiException(statusCode: 409, code: 'conflict', message: 'busy');
      await tester.longPress(find.text('Deck number 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deck number 3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add 2 decks'));
      await tester.pump();
      navigator.pop();
      await tester.pumpAndSettle();
      repo.forkGate!.complete();
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:deck-2:2', 'fork:deck-3:2']);
      expect(find.text('Added 1 of 2. The others are still selected.'), findsOneWidget);
      await openCatalog();
      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('selecting several decks fits 320 dp at 200%', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 800);
      addTearDown(tester.view.reset);
      useWorkspace('2.29.0', 'owner');
      repo.catalogPage = PublicCatalogPage(items: summaries(0, 3));
      final c = await show(tester, const CommunityCatalogScreen(), textScale: 2);
      await tester.tap(find.byKey(const ValueKey('community-menu')).hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick several to add'));
      await tester.pumpAndSettle();
      for (final deck in summaries(0, 2)) {
        c.read(catalogSelectionProvider.notifier).toggle(deck);
      }
      repo.overlapping.add('deck-1');
      await tester.pumpAndSettle();
      final add = find.byKey(const ValueKey('catalog-add-selected'));
      expect(tester.getSize(add).height, greaterThanOrEqualTo(48));
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Added 1 of 2. The others are still selected.').hitTestable(), findsOneWidget);
      expect(add.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('selection stops at the limit and reads as checkboxes', (tester) async {
      final c = await openDeep(tester);
      final selection = c.read(catalogSelectionProvider.notifier)..start();
      for (final deck in summaries(0, 20)) {
        selection.toggle(deck);
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deck number 55').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('You can add up to 20 decks at a time.'), findsOneWidget);
      expect(c.read(catalogSelectionProvider), hasLength(20));
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('Select.*Deck number 55'))),
        isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true),
      );
    });

    testWidgets('decks added one after another reach study in a single refresh on return', (tester) async {
      await openDeep(tester, home: const FeedScreen());
      final requests = feed.requests.length;
      for (final i in [55, 56]) {
        await tester.tap(button(i, 'Add to study'));
        await tester.pumpAndSettle();
      }
      expect(feed.requests, hasLength(requests));
      final before = offset(tester);
      await tester.tap(tab('Study'));
      await tester.pumpAndSettle();
      expect(feed.requests, hasLength(requests + 1));
      await tester.tap(tab('Community'));
      await tester.pumpAndSettle();
      expect(offset(tester), before);
      await tester.tap(tab('Study'));
      await tester.pumpAndSettle();
      expect(feed.requests, hasLength(requests + 1));
    });

    testWidgets('adding while swiping community cards stays on the same card', (tester) async {
      useWorkspace('2.39.0', 'owner');
      feed = _Feed([emptyPage()])..discoverPages = [previewPage()];
      final c = await show(tester, const FeedScreen());
      await tester.tap(find.widgetWithText(FilledButton, 'Browse community cards'));
      await tester.pumpAndSettle();
      final requests = feed.discoverRequests.length;
      final index = c.read(feedControllerProvider).currentIndex;
      await tester.tap(find.text('Add').hitTestable());
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith('fork:')), hasLength(1));
      expect(feed.discoverRequests, hasLength(requests));
      expect(c.read(feedControllerProvider).discovering, isTrue);
      expect(c.read(feedControllerProvider).currentIndex, index);
      expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
    });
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
    expect(find.widgetWithText(FilledButton, 'Add to study'), findsOneWidget);
    await tester.tap(find.text('Squares').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unfollow deck'));
    await tester.pumpAndSettle();
    expect(repo.followed, isFalse);
    await tester.tap(find.text('Add to study'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('fork:public-deck-7:2'));
    expect(find.text('Added to your learning'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide deck').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('This feature is unavailable on this server.'), findsOneWidget);
  });
  testWidgets('catalog error stays below the tabs, search and filters at 200%', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    repo.catalogError = const NetworkException('Offline');
    await show(tester, const CommunityCatalogScreen(), textScale: 2, withPhoneInsets: true);
    final tabs = find.byKey(const ValueKey('catalog-tabs'));
    final search = find.byType(TextField);
    final filters = find.byKey(const ValueKey('catalog-filters'));
    final error = find.byKey(const ValueKey('catalog-error'));
    final retry = find.descendant(of: error, matching: find.text('Retry'));
    const tabLabels = ['Discover', 'Following'];
    final tabTargets = [for (final label in tabLabels) find.widgetWithText(TextButton, label)];
    for (final control in [...tabTargets, search, filters, retry]) {
      expect(control.hitTestable(), findsOneWidget);
    }
    expect(tester.getRect(tabTargets.last).left - tester.getRect(tabTargets.first).right, greaterThanOrEqualTo(8));
    expect(tester.getRect(tabs).bottom, lessThan(tester.getRect(filters).top));
    expect(tester.getRect(search).bottom, lessThan(tester.getRect(filters).top));
    expect(tester.getRect(filters).bottom, lessThan(tester.getRect(error).top));
    expect(find.widgetWithText(FilterChip, 'Following'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    final english = find.widgetWithText(FilterChip, 'English');
    await tester.ensureVisible(english);
    await tester.pumpAndSettle();
    await tester.tap(english.hitTestable());
    await tester.enterText(search, 'squares');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    repo.catalogError = null;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Squares').hitTestable(), findsOneWidget);
    expect(tester.widget<TextField>(search).controller!.text, 'squares');
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'English')).selected, isTrue);
    expect(tester.takeException(), isNull);
  });

  const exampleCommand = 'find . -type f  \n';
  const rights = 'Attribution required. Preserve this entire licence notice, including the final line.';
  const extraRights = 'Upstream licence notice kept in the full deck description.';
  const originalSource = 'https://example.com/long/original/source';
  const shareSource = 'https://example.com/instance/c/public-deck-7';
  const longTitle = 'Linux 速记 · 文件与目录 · 识别文件类型、列出目录并查找文件 · 递归查找普通文件';
  const longEnglishTitle =
      'A practical guide to recognising file types, listing directories and finding files on Linux';
  const longAuthor = 'Paper Kite, Blue Finch and the Open Learning Contributors';
  const licenceName = 'CC BY-SA 4.0';
  final licenceUri = Uri.parse('https://creativecommons.org/licenses/by-sa/4.0/');

  PublicDeckDetail linuxDeck({
    String description = '识别文件类型、列出目录并查找文件。\n$extraRights',
    String title = 'Linux 速记 · 文件与目录',
    String? author,
    String? license,
  }) {
    final original = repo.deck.toJson();
    final snapshot = repo.deck.snapshot.toJson();
    return PublicDeckDetail.fromJson({
      ...original,
      'snapshot': {
        ...snapshot,
        'title': title,
        'description': description,
        'language': 'zh-CN',
        'cards': [
          for (var i = 1; i <= 84; i++)
            {
              'front': [TextBlock(text: '如何查找文件？ $i').toJson()],
              'back': [
                const CodeBlock(source: exampleCommand, language: 'bash').toJson(),
                const TextBlock(text: '递归查找普通文件。').toJson(),
              ],
            },
        ],
        'attribution': {
          ...repo.deck.snapshot.attribution.toJson(),
          if (author != null) 'author': {...repo.deck.snapshot.attribution.author.toJson(), 'pseudonym': author},
          'license': ?license,
          'rights_statement': rights,
          'sources': [originalSource, 'Original lesson'],
          'source_url': shareSource,
        },
      },
    });
  }

  for (final (locale, scale) in [('zh', 1.0), ('zh', 2.0), ('en', 1.0), ('en', 2.0)]) {
    testWidgets('Long preview stays above the fold at 360 × 800 ($locale, $scale)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final title = locale == 'zh' ? longTitle : longEnglishTitle;
      repo.deck = linuxDeck(title: title, author: longAuthor);
      await show(
        tester,
        const CommunityDeckScreen(id: 'public-deck-7'),
        locale: locale,
        textScale: scale,
        withPhoneInsets: true,
      );
      final semantics = tester.ensureSemantics();
      try {
        final detail = find.byType(CommunityDeckScreen);
        final s = AppLocalizations.of(tester.element(detail));
        final visible = [
          find.text(title),
          find.text(s.previewTryCards(3)),
          find.text('如何查找文件？ 1'),
          find.widgetWithText(FilledButton, s.catalogJoin),
          find.widgetWithText(OutlinedButton, s.previewViewAll(84)),
        ];
        final geometry = [
          for (final target in [...visible, find.byKey(const ValueKey('deck-sample-pages'))])
            if (target.evaluate().isNotEmpty) '${target.toString()}: ${tester.getRect(target)}',
        ];
        for (final finder in visible) {
          expect(finder.hitTestable(), findsOneWidget, reason: geometry.join('\n'));
          expect(tester.getRect(finder).bottom, lessThanOrEqualTo(776), reason: finder.toString());
        }
        expect(find.bySemanticsLabel(title), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(RegExp.escape(longAuthor))), findsOneWidget);
        expect(tester.widget<Text>(find.text(title)).maxLines, 2);
        expect(tester.widget<Text>(find.textContaining(longAuthor)).maxLines, 1);
        expect(find.textContaining(rights), findsNothing);
        expect(find.textContaining(originalSource), findsNothing);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('trial swipes, flips and copies without learning state, including after joining', (tester) async {
    repo.deck = linuxDeck();
    final c = await show(tester, const CommunityDeckScreen(id: 'public-deck-7'), reduceMotion: true);
    final clipboard = <String>[];
    final binaryMessenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    binaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => binaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final uploader = c.read(feedbackUploaderProvider);
    final feedback = c.read(feedbackRepositoryProvider) as FakeFeedbackRepository;
    final pages = find.byKey(const ValueKey('deck-sample-pages'));
    await tester.tap(find.text('如何查找文件？ 1').hitTestable());
    await tester.pump();
    expect(find.text('Answer'), findsOneWidget);
    expect(find.text('Explanation'), findsOneWidget);
    final code = find.byType(CodeBlockView).hitTestable();
    expect(code, findsOneWidget);
    final copy = find.descendant(of: code, matching: find.byType(IconButton)).hitTestable();
    await tester.tap(copy);
    expect(clipboard, [exampleCommand]);
    await tester.drag(pages, const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('如何查找文件？ 2').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Next card').hitTestable());
    await tester.pump();
    expect(find.text('如何查找文件？ 3').hitTestable(), findsOneWidget);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.arrow_forward)).onPressed, isNull);
    await tester.tap(find.text('Reveal answer').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Show prompt'), findsOneWidget);
    expect(repo.calls.where((call) => call.startsWith('fork:')), isEmpty);
    expect(feed.requests, isEmpty);
    expect(uploader.pending, isEmpty);
    expect(feedback.batches, isEmpty);
    await tester.tap(find.text('Add to study').hitTestable());
    await tester.pumpAndSettle();
    expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:public-deck-7:2']);
    expect(uploader.pending, isEmpty);
    expect(feedback.batches, isEmpty);
  });

  testWidgets('source section preserves the authored licence, credits and all sources', (tester) async {
    repo.deck = linuxDeck();
    await show(tester, const CommunityDeckScreen(id: 'public-deck-7'), textScale: 2, reduceMotion: true);
    final section = find.text('Source & license');
    expect(find.text(rights), findsNothing);
    final scroll = find
        .descendant(of: find.byKey(const ValueKey('community-deck-preview')), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(section, 150, scrollable: scroll);
    await tester.pumpAndSettle();
    await tester.tap(section.hitTestable());
    await tester.pumpAndSettle();
    for (final credit in [
      licenceName,
      'Paper Kite',
      rights,
      'Added a table',
      '识别文件类型、列出目录并查找文件。\n$extraRights',
      originalSource,
      shareSource,
      'Original lesson',
    ]) {
      final field = find.text(credit).first;
      await tester.scrollUntilVisible(field, 160, scrollable: scroll);
      await tester.pumpAndSettle();
      expect(field.hitTestable(), findsOneWidget, reason: credit);
      if (credit == licenceName) {
        await tester.tap(find.widgetWithText(TextButton, licenceName).hitTestable());
        expect(contentLinks, [licenceUri]);
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown licence identifiers keep the published snapshot readable as plain text', (tester) async {
    const unknown = 'LicenseRef-Unknown';
    repo.deck = linuxDeck(license: unknown);
    expect(repo.deck.snapshot.attribution.toJson()['license'], unknown);
    await show(tester, const CommunityDeckScreen(id: 'public-deck-7'));
    final section = find.text('Source & license');
    final scroll = find
        .descendant(of: find.byKey(const ValueKey('community-deck-preview')), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(section, 150, scrollable: scroll);
    await tester.pumpAndSettle();
    await tester.tap(section.hitTestable());
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SelectableText, unknown), findsOneWidget);
    expect(find.widgetWithText(TextButton, unknown), findsNothing);
    expect(contentLinks, isEmpty);
  });

  testWidgets('catalog preview announces the summary and learner count while tags stay visible', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, const CommunityCatalogScreen());
    final preview = find.bySemanticsLabel(RegExp(r'^Preview deck.*Squares$'));
    expect(preview, findsOneWidget);
    final data = tester.getSemantics(preview).getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    for (final field in ['A short geometry lesson', '1 card', 'English', '3 learners']) {
      expect(data.hint, contains(field));
    }
    expect(data.hint, isNot(contains('#geometry')));
    final card = find.ancestor(of: preview, matching: find.byType(Card));
    expect(find.descendant(of: card, matching: find.text('#geometry')), findsOneWidget);
    semantics.dispose();
  });

  for (final timeout in [false, true]) {
    testWidgets(
      'Study uses the displayed snapshot when detail would ${timeout ? 'time out' : 'return a newer version'}',
      (tester) async {
        if (timeout) {
          repo.detailError = const NetworkException('Timed out');
        } else {
          repo.deck = PublicDeckDetail.fromJson({
            ...repo.deck.toJson(),
            'public_version': 3,
            'snapshot': {...repo.deck.snapshot.toJson(), 'title': 'New publication'},
          });
        }
        final container = await show(tester, const FeedScreen());
        clock.advance(const Duration(seconds: 1));
        await tester.fling(find.byType(PageView), const Offset(0, -550), 1800);
        await tester.pumpAndSettle();
        expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
        await tester.tap(find.byTooltip('More actions').hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(find.text('Preview deck').hitTestable());
        await tester.pumpAndSettle();
        final detail = find.byType(CommunityDeckScreen);
        expect(find.descendant(of: detail, matching: find.text('Squares')).hitTestable(), findsOneWidget);
        expect(
          find.descendant(of: detail, matching: find.text('How do we find the area?')).hitTestable(),
          findsOneWidget,
        );
        expect(find.text('New publication'), findsNothing);
        expect(repo.calls.where((call) => call.startsWith('detail:')), isEmpty);
        await tester.tap(find.text('Add to study').hitTestable());
        await tester.pumpAndSettle();
        expect(repo.calls.where((call) => call.startsWith('fork:')), ['fork:public-deck-7:2']);
        await container.read(communityPreferenceProvider.notifier).save(true);
        await tester.pumpAndSettle();
        expect(find.descendant(of: detail, matching: find.text('Squares')), findsNothing);
      },
    );
  }

  for (final block in [false, true]) {
    final action = block ? 'Block author' : 'Hide deck';
    testWidgets('$action disables navigation while pending and removes only the preview route', (tester) async {
      repo.deck = linuxDeck();
      final pending = Completer<void>();
      repo.pendingModeration = pending.future;
      await show(tester, const CommunityCatalogScreen(), cardReports: true);
      await tester.tap(find.text('Squares').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action).hitTestable());
      await tester.pumpAndSettle();

      final all = find.widgetWithText(OutlinedButton, 'View all 84 cards');
      expect(tester.widget<OutlinedButton>(all).onPressed, isNull);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add to study')).onPressed, isNull);
      final deckMore = find.descendant(
        of: find.byType(AppBar),
        matching: find.widgetWithIcon(IconButton, Icons.more_horiz),
      );
      expect(tester.widget<IconButton>(deckMore).onPressed, isNull);
      expect(tester.widget<IconButton>(find.byKey(const ValueKey('deck-sample-report'))).onPressed, isNull);
      await tester.tap(all);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('all-deck-cards')), findsNothing);
      expect(find.byType(CommunityDeckScreen), findsOneWidget);

      if (block) {
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        unawaited(navigator.push<void>(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Other route')))));
        await tester.pumpAndSettle();
      }
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CommunityDeckScreen, skipOffstage: false), findsNothing);
      if (block) {
        expect(find.text('Other route'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(find.byType(CommunityCatalogScreen), findsOneWidget);
      expect(repo.calls, contains(block ? 'block:author-8c9' : 'hide:public-deck-7'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('all cards use the snapshot order and reports still send the displayed version and reason', (
    tester,
  ) async {
    repo.deck = linuxDeck(description: '');
    await show(tester, const CommunityDeckScreen(id: 'public-deck-7'));
    expect(find.text('Try a card to see what you’ll learn.'), findsOneWidget);
    await tester.tap(find.text('View all 84 cards').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('如何查找文件？ 1').hitTestable(), findsOneWidget);
    final list = find.byKey(const ValueKey('all-deck-cards'));
    await tester.scrollUntilVisible(
      find.text('如何查找文件？ 4'),
      350,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('如何查找文件？ 4').hitTestable(), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report this deck').hitTestable());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'other: example');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send report'));
    await tester.pumpAndSettle();
    expect(repo.reportCommand?.toJson(), {
      'public_deck_id': 'public-deck-7',
      'public_version': 2,
      'reason': 'other: example',
    });
  });

  testWidgets('guest opens the sample session before authentication then Start learning records join intent', (
    tester,
  ) async {
    final deck = linuxDeck();
    repo.guestPreview = CommunityPreview.fromJson({
      ...AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first.toJson(),
      'snapshot': deck.snapshot.toJson(),
      'public_deck_id': deck.publicDeckId,
      'public_version': deck.publicVersion,
      'card_index': 0,
    });
    final c = await show(tester, const RootGate(), guest: true);
    await tester.tap(find.byTooltip('More actions').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview deck').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(CommunityDeckScreen), findsOneWidget);
    expect(c.read(pendingCommunityIntentProvider), isNull);
    await tester.tap(find.text('Reveal answer').hitTestable());
    await tester.tap(find.byTooltip('Next card').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('如何查找文件？ 2').hitTestable(), findsOneWidget);
    expect(c.read(sessionProvider), isNull);
    expect(repo.calls, ['guest']);
    final section = find.text('Source & license');
    final scroll = find
        .descendant(of: find.byKey(const ValueKey('community-deck-preview')), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(section, 150, scrollable: scroll);
    await tester.pumpAndSettle();
    await tester.tap(section.hitTestable());
    await tester.pumpAndSettle();
    final licence = find.widgetWithText(TextButton, licenceName);
    await tester.scrollUntilVisible(licence, 150, scrollable: scroll);
    await tester.pumpAndSettle();
    await tester.tap(licence.hitTestable());
    expect(contentLinks, [licenceUri]);
    final start = find.widgetWithText(FilledButton, 'Add to study');
    await tester.tap(start.hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(ConnectScreen), findsOneWidget);
    expect(c.read(pendingCommunityIntentProvider)?.action, CommunityAction.add);
    expect(c.read(pendingCommunityIntentProvider)?.deckId, deck.publicDeckId);
    expect(c.read(pendingCommunityIntentProvider)?.version, deck.publicVersion);
    expect(repo.calls, ['guest']);
  });

  testWidgets('UX5 reports the selected sample with an accessible reason and a note', (tester) async {
    useWorkspace('2.28.0', 'owner');
    repo.deck = linuxDeck();
    await show(tester, const CommunityDeckScreen(id: 'public-deck-7'), textScale: 2, cardReports: true);
    await tester.ensureVisible(find.byTooltip('Next card'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next card').hitTestable());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('deck-sample-report')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deck-sample-report')).hitTestable());
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, 'Send report');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    final reason = find.widgetWithText(ChoiceChip, 'Incorrect content');
    expect(tester.getSize(reason).height, greaterThanOrEqualTo(48));
    await tester.tap(reason);
    await tester.enterText(find.byType(TextField), '  The command fails  ');
    await tester.pumpAndSettle();
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(repo.reportCommand?.toJson(), {
      'public_deck_id': 'public-deck-7',
      'public_version': 2,
      'card_id': 'card-2',
      'reason': 'incorrect_content',
      'note': 'The command fails',
    });
    expect(find.text('Report sent.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Study reports the source version of a copied card', (tester) async {
    useWorkspace('2.28.0', 'owner');
    final base = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json'));
    final item = base.items.whereType<MixedLearningItem>().single.toJson();
    final target = CommunityCardTarget.atIndex('origin', 3, 4);
    feed = _Feed([
      CommunityFeedPage(
        MixedFeedPage.fromJson({
          ...base.toJson(),
          'items': [
            {
              ...item,
              'community_report_target': target.toJson(),
              'card': {
                ...asJsonMap(item['card']),
                'attributes': {'community_report_target': CommunityCardTarget.atIndex('spoof', 1, 0).toJson()},
              },
            },
          ],
        }),
      ),
    ]);
    await show(tester, const FeedScreen(), locale: 'zh', cardReports: true);
    await tester.tap(find.byTooltip('更多操作').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('报告此卡问题').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '表述不清'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '提交报告').hitTestable());
    await tester.pumpAndSettle();
    expect(repo.reportCommand?.toJson(), {...target.toJson(), 'reason': 'unclear'});
    expect(find.text('报告已提交。'), findsOneWidget);
  });

  for (final fromSample in [false, true]) {
    testWidgets('guest reporting resumes the exact card after sign-in, sample=$fromSample', (tester) async {
      useWorkspace('2.28.0', 'owner');
      final deck = linuxDeck();
      repo.guestPreview = CommunityPreview.fromJson({
        ...AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first.toJson(),
        'snapshot': deck.snapshot.toJson(),
        'public_deck_id': deck.publicDeckId,
        'public_version': deck.publicVersion,
        'card_index': 4,
      });
      final guest = await show(tester, const RootGate(), guest: true, cardReports: true);
      await tester.tap(find.byTooltip('More actions').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Report a problem with this card'), findsOneWidget);
      if (fromSample) {
        await tester.tap(find.text('Preview deck').hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Next card').hitTestable());
        await tester.pumpAndSettle();
      }
      final cardId = fromSample ? 'card-2' : 'card-5';
      await tester.tap(
        (fromSample ? find.byKey(const ValueKey('deck-sample-report')) : find.text('Report a problem with this card'))
            .hitTestable(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in to send a report about this card.'), findsOneWidget);
      expect(repo.reportCommand, isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      final intent = guest.read(pendingCommunityIntentProvider);
      expect(find.byType(ConnectScreen), findsOneWidget);
      expect(intent?.cardId, cardId);
      expect(intent?.action, CommunityAction.reportCard);
      expect(repo.reportCommand, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await show(tester, const FeedScreen(), intent: intent, cardReports: true);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Unclear'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Send report'));
      await tester.pumpAndSettle();
      expect(repo.reportCommand?.toJson(), {
        'public_deck_id': deck.publicDeckId,
        'public_version': deck.publicVersion,
        'card_id': cardId,
        'reason': 'unclear',
      });
    });
  }

  for (final (protocol, capability) in [('2.27.0', null), ('2.28.0', false)]) {
    testWidgets('guest feed and sample hide card reports on $protocol with capability $capability', (tester) async {
      useWorkspace(protocol, 'owner');
      final deck = linuxDeck();
      repo.guestPreview = CommunityPreview.fromJson({
        ...AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first.toJson(),
        'snapshot': deck.snapshot.toJson(),
        'public_deck_id': deck.publicDeckId,
        'public_version': deck.publicVersion,
      });
      final guest = await show(tester, const RootGate(), guest: true, cardReports: capability);
      await tester.tap(find.byTooltip('More actions').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Report a problem with this card'), findsNothing);
      await tester.tap(find.text('Preview deck').hitTestable());
      await tester.pumpAndSettle();
      expect(tester.widget<DeckSampleCards>(find.byType(DeckSampleCards)).onReport, isNull);
      expect(guest.read(pendingCommunityIntentProvider), isNull);
    });

    testWidgets('Study and signed-in sample hide card reports on $protocol with capability $capability', (
      tester,
    ) async {
      useWorkspace(protocol, 'owner');
      await show(tester, const FeedScreen(), cardReports: capability);
      await tester.tap(find.byTooltip('More actions').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Report a problem with this card'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      repo.deck = linuxDeck();
      await show(tester, const CommunityDeckScreen(id: 'public-deck-7'), cardReports: capability);
      expect(tester.widget<DeckSampleCards>(find.byType(DeckSampleCards)).onReport, isNull);
    });

    testWidgets('pending guest report shows an explanation on $protocol with capability $capability', (tester) async {
      useWorkspace(protocol, 'owner');
      final connected = await show(
        tester,
        const FeedScreen(),
        cardReports: capability,
        intent: (
          server: session.baseUrl,
          action: CommunityAction.reportCard,
          deckId: 'public-deck-7',
          version: 2,
          cardId: 'card-2',
        ),
      );
      expect(find.text('This server does not support card reports.'), findsOneWidget);
      expect(find.text('Send report'), findsNothing);
      expect(connected.read(pendingCommunityIntentProvider), isNull);
      expect(repo.reportCommand, isNull);
    });
  }

  testWidgets('Study ignores the user-defined report target attribute even when the server supports reports', (
    tester,
  ) async {
    useWorkspace('2.28.0', 'owner');
    final base = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json'));
    final item = base.items.whereType<MixedLearningItem>().single.toJson()..remove('community_report_target');
    final card = asJsonMap(item['card']);
    card['attributes'] = {'community_report_target': CommunityCardTarget.atIndex('spoof', 1, 0).toJson()};
    feed = _Feed([
      CommunityFeedPage(
        MixedFeedPage.fromJson({
          ...base.toJson(),
          'items': [item],
        }),
      ),
    ]);
    await show(tester, const FeedScreen(), cardReports: true);
    await tester.tap(find.byTooltip('More actions').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Report a problem with this card'), findsNothing);
    expect(repo.reportCommand, isNull);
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

  PublicDeckSummary searchResult({
    String id = 'public-deck-7',
    int version = 2,
    String title = 'Shell exercises',
    String language = 'en-GB',
    int count = 12,
    List<String> snippets = const ['Find files with find . -type f', 'Use -name after find', 'cmd:find'],
  }) => PublicDeckSummary(
    publicDeckId: id,
    publicVersion: version,
    title: title,
    description: 'Practise on the command line.',
    language: language,
    difficulty: 'introductory',
    tags: const ['shell'],
    author: const PublicAuthor(publicAuthorId: 'author', pseudonym: 'Author'),
    cardCount: 15,
    addedByCount: 0,
    searchMatch: PublicCatalogMatch(matchingCardCount: count, snippets: snippets),
  );

  Future<void> submitSearch(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  testWidgets('the search box keeps the keyboard when the list gets short', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(360, 720);
    addTearDown(tester.view.reset);
    await show(tester, const CommunityCatalogScreen());
    final box = find.byType(EditableText);
    final top = tester.getTopLeft(box);
    await tester.tap(box);
    await tester.pump();
    // 键盘弹出后高度不足 420，筛选区改为随列表滚动。
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(box).focusNode.hasFocus, isTrue);
    expect(tester.getTopLeft(box), top);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(box).focusNode.hasFocus, isTrue);
    expect(tester.getTopLeft(box), top);
  });

  testWidgets('concept search waits 300 ms, uses single-character queries and cancels stale requests', (tester) async {
    useWorkspace('2.27.0', 'owner');
    final stale = Completer<PublicCatalogPage>();
    repo.searchResponse = (query) => query.q == 'f'
        ? stale.future
        : Future.value(
            PublicCatalogPage(
              items: [searchResult(title: 'File practice', id: 'files', version: 4)],
            ),
          );
    final c = await show(tester, const CommunityCatalogScreen(), reduceMotion: true);
    final scheduler = c.read(schedulerProvider) as ManualScheduler;
    final search = find.byType(TextField);
    final browse = find.byKey(const ValueKey('catalog-deck-public-deck-7'));
    expect(browse, findsOneWidget);
    for (final edit in [' ', '  ', '   ', '\u00a0', '']) {
      await tester.enterText(search, edit);
      scheduler.advance(const Duration(milliseconds: 300));
      await tester.pump();
      expect(browse, findsOneWidget);
      expect(repo.catalogCursors, [null]);
      expect(repo.searches, isEmpty);
    }
    await tester.enterText(search, List.filled(121, '查').join());
    await tester.pumpAndSettle();
    expect(find.text('Enter up to 120 characters without control characters.'), findsOneWidget);
    expect(repo.searches, isEmpty);
    await tester.enterText(search, 'f');
    scheduler.advance(const Duration(milliseconds: 299));
    await tester.pump();
    expect(repo.searches, isEmpty);
    await tester.enterText(search, ' f ');
    scheduler.advance(const Duration(milliseconds: 1));
    await tester.pump();
    expect(repo.searches.single.query.q, 'f');
    expect(find.text(AppLocalizations.of(tester.element(search)).loading), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.enterText(search, ' find  ');
    expect(repo.searches.single.token!.isCancelled, isTrue);
    stale.complete(PublicCatalogPage(items: [searchResult(title: 'Stale result')]));
    await tester.pump();
    expect(find.text('Stale result'), findsNothing);
    scheduler.advance(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(repo.searches.map((request) => request.query.q), ['f', 'find']);
    expect(find.text('File practice'), findsOneWidget);
    expect(find.text('12 cards practice find'), findsOneWidget);
    for (final edit in ['find', '  find', '  find  ']) {
      await tester.enterText(search, edit);
      scheduler.advance(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('File practice'), findsOneWidget);
      expect(repo.searches, hasLength(2));
      expect(repo.catalogCursors, [null]);
    }
    final join = find.widgetWithText(FilledButton, 'Add to study');
    await tester.ensureVisible(join);
    await tester.tap(join);
    await tester.pumpAndSettle();
    expect(repo.calls, contains('fork:files:4'));
    final beforeClear = repo.catalogCursors.length;
    final beforeClearSearches = repo.searches.length;
    await tester.enterText(search, ' ');
    scheduler.advance(const Duration(milliseconds: 299));
    await tester.pump();
    expect(repo.catalogCursors, hasLength(beforeClear));
    scheduler.advance(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(repo.catalogCursors, hasLength(beforeClear + 1));
    expect(repo.searches, hasLength(beforeClearSearches));
    expect(browse, findsOneWidget);
  });

  for (final protocol in ['2.23.0', '2.24.0', '2.25.0', '2.26.0']) {
    testWidgets('local metadata search reuses catalog pages on $protocol', (tester) async {
      useWorkspace(protocol, 'owner');
      final first = searchResult(id: 'initial', title: 'First page').toJson()..remove('search_match');
      final next = searchResult(id: 'later', title: 'Second page').toJson()
        ..remove('search_match')
        ..['description'] = 'Learn to find files';
      repo.catalogPage = PublicCatalogPage(items: [PublicDeckSummary.fromJson(first)], nextCursor: 'next-page');
      repo.nextCatalogPage = PublicCatalogPage(items: [PublicDeckSummary.fromJson(next)]);
      final c = await show(tester, const CommunityCatalogScreen());
      final scheduler = c.read(schedulerProvider) as ManualScheduler;
      await tester.enterText(find.byType(TextField), ' FIND  files ');
      scheduler.advance(const Duration(milliseconds: 299));
      await tester.pump();
      expect(find.text('First page'), findsOneWidget);
      expect(repo.catalogCursors, [null]);
      scheduler.advance(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('First page'), findsNothing);
      expect(find.text('Second page'), findsOneWidget);
      expect(repo.catalogCursors, [null, 'next-page']);
      expect(repo.searches, isEmpty);
      await submitSearch(tester, 'find files');
      expect(repo.catalogCursors, [null, 'next-page']);
      expect(repo.searches, isEmpty);
      await submitSearch(tester, '');
      expect(find.text('First page'), findsOneWidget);
      expect(find.text('Second page'), findsOneWidget);
      expect(repo.catalogCursors, [null, 'next-page']);
      expect(repo.searches, isEmpty);
    });
  }

  testWidgets('a late concept response after disposal is ignored', (tester) async {
    final pending = Completer<PublicCatalogPage>();
    repo.searchResponse = (_) => pending.future;
    await show(tester, const CommunityCatalogScreen(), reduceMotion: true);
    await submitSearch(tester, 'find');
    final request = repo.searches.single;
    expect(request.token!.isCancelled, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(request.token!.isCancelled, isTrue);
    pending.complete(PublicCatalogPage(items: [searchResult(title: 'Late result')]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repo.searches, hasLength(1));
    expect(repo.catalogCursors, [null]);
  });

  testWidgets('search waits for an IME composition to commit even when its text is unchanged', (tester) async {
    final c = await show(tester, const CommunityCatalogScreen());
    final scheduler = c.read(schedulerProvider) as ManualScheduler;
    await tester.showKeyboard(find.byType(TextField));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '找',
        composing: TextRange(start: 0, end: 1),
        selection: TextSelection.collapsed(offset: 1),
      ),
    );
    scheduler.advance(const Duration(milliseconds: 300));
    expect(repo.searches, isEmpty);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(text: '找', selection: TextSelection.collapsed(offset: 1)),
    );
    scheduler.advance(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(repo.searches.single.query.q, '找');
  });

  for (final committed in ['找', 'find']) {
    testWidgets('IME pauses a pending search until committing "$committed"', (tester) async {
      final c = await show(tester, const CommunityCatalogScreen());
      final scheduler = c.read(schedulerProvider) as ManualScheduler;
      await tester.enterText(find.byType(TextField), 'find');
      scheduler.advance(const Duration(milliseconds: 299));
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'find',
          composing: TextRange(start: 0, end: 4),
          selection: TextSelection.collapsed(offset: 4),
        ),
      );
      scheduler.advance(const Duration(milliseconds: 300));
      expect(repo.searches, isEmpty);
      expect(repo.catalogCursors, [null]);

      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: committed,
          selection: TextSelection.collapsed(offset: committed.length),
        ),
      );
      scheduler.advance(const Duration(milliseconds: 299));
      expect(repo.searches, isEmpty);
      scheduler.advance(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(repo.searches.single.query.q, committed);
      expect(repo.catalogCursors, [null]);
    });
  }

  testWidgets('language family, exact filters and cursor compose with ranked results', (tester) async {
    repo.searchResponse = (query) async => PublicCatalogPage(
      items: query.cursor == null
          ? [searchResult(id: 'english', title: 'English shell')]
          : [searchResult(id: 'chinese', title: 'Chinese shell', language: 'zh-CN')],
      nextCursor: query.cursor == null ? 'ranked-page' : null,
    );
    await show(tester, const CommunityCatalogScreen());
    await submitSearch(tester, 'find');
    final language = find.widgetWithText(FilterChip, '中文');
    await tester.ensureVisible(language);
    await tester.tap(language.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('English shell'), findsNothing);
    expect(find.text('Chinese shell'), findsOneWidget);
    final tag = find.widgetWithText(FilterChip, '#shell');
    await tester.ensureVisible(tag);
    await tester.pumpAndSettle();
    await tester.tap(tag.hitTestable());
    await tester.pumpAndSettle();
    final difficulty = find.byTooltip('Difficulty');
    await tester.ensureVisible(difficulty);
    await tester.pumpAndSettle();
    await tester.tap(difficulty.hitTestable());
    await tester.pumpAndSettle();
    final rows = find.byType(SheetRow);
    expect(rows, findsNWidgets(4));
    for (var i = 0; i < 4; i++) {
      expect(tester.getSize(rows.at(i)).height, greaterThanOrEqualTo(48));
    }
    await tester.tap(find.text('Introductory').hitTestable());
    await tester.pumpAndSettle();
    final last = repo.searches.last.query;
    expect(last.toJson(), {'q': 'find', 'tag': 'shell', 'difficulty': 'introductory', 'cursor': 'ranked-page'});
    expect(repo.searches[repo.searches.length - 2].query.cursor, isNull);
    expect(find.text('Chinese shell'), findsOneWidget);
  });

  for (final (locale, query, summary, snippets, highlight) in [
    (
      'en',
      'find . -n',
      '12 cards practice find . -n',
      ['Try FIND . -n in a directory', 'Use find . -n here', 'Compare find . -name with find . -n', 'Fourth snippet'],
      'FIND . -n',
    ),
    ('zh', '查找', '12 张卡练习 查找', ['用命令查找文件。', '在目录中查找', '查找普通文件', '第四条'], '查找'),
  ]) {
    testWidgets('evidence is grouped and visibly marked at 200% ($locale)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final semantics = tester.ensureSemantics();
      try {
        repo.searchResponse = (_) async => PublicCatalogPage(items: [searchResult(snippets: snippets)]);
        await show(tester, const CommunityCatalogScreen(), locale: locale, textScale: 2, withPhoneInsets: true);
        await submitSearch(tester, query);
        expect(find.text(summary), findsOneWidget);
        expect(find.text(snippets[3]), findsNothing);
        final item = find.bySemanticsLabel(RegExp(RegExp.escape([summary, ...snippets.take(3)].join('. '))));
        expect(item, findsOneWidget);
        final node = tester.getSemantics(item);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(node.rect.shortestSide, greaterThanOrEqualTo(48));
        final text = tester.widget<Text>(find.text(snippets[0]));
        final emphasized = (text.textSpan! as TextSpan).children!.whereType<TextSpan>().singleWhere(
          (span) => span.text == highlight,
        );
        expect(emphasized.style?.fontWeight, FontWeight.bold);
        expect(emphasized.style?.decoration, TextDecoration.underline);
        expect(find.bySemanticsLabel(snippets[0]), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }

  for (final (locale, command) in [('en', 'command find'), ('zh', '命令 find')]) {
    testWidgets('command tag evidence is readable in $locale', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        repo.searchResponse = (_) async => PublicCatalogPage(
          items: [
            searchResult(count: 1, snippets: ['CMD:find', 'internal:find']),
          ],
        );
        await show(tester, const CommunityCatalogScreen(), locale: locale);
        await submitSearch(tester, 'find');
        expect(find.text(command), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(RegExp.escape(command))), findsOneWidget);
        expect(find.text('internal:find'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('internal:find')), findsOneWidget);
        final rawTag = RegExp('cmd:', caseSensitive: false);
        expect(find.textContaining(rawTag, findRichText: true), findsNothing);
        expect(find.bySemanticsLabel(rawTag), findsNothing);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('code evidence with colons remains visible and spoken', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      const snippets = ['alpine:3.20', 'localhost:8080', 'user@host:/path'];
      repo.searchResponse = (_) async => PublicCatalogPage(items: [searchResult(snippets: snippets)]);
      await show(tester, const CommunityCatalogScreen());
      await submitSearch(tester, 'alpine');
      for (final snippet in snippets) {
        expect(find.text(snippet), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(RegExp.escape(snippet))), findsOneWidget);
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('Following keeps only followed search results and labels metadata-only evidence', (tester) async {
    repo.searchResponse = (_) async => PublicCatalogPage(
      items: [
        searchResult(id: 'unfollowed', title: 'Unfollowed'),
        searchResult(title: 'Followed', count: 0, snippets: []),
      ],
    );
    await show(tester, const CommunityCatalogScreen());
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    await submitSearch(tester, 'find');
    expect(find.text('Followed'), findsOneWidget);
    expect(find.text('Deck details match find'), findsOneWidget);
    expect(find.text('Unfollowed'), findsNothing);
    expect(find.textContaining('0 cards practise'), findsNothing);
  });

  testWidgets('ranked results prefer matching code and prose samples in the signed-in preview', (tester) async {
    final deck = linuxDeck();
    repo.deck = PublicDeckDetail.fromJson({
      ...deck.toJson(),
      'snapshot': {
        ...deck.snapshot.toJson(),
        'cards': [
          for (final prompt in ['Finding files', 'Second prompt', 'Third prompt', 'Try find yourself'])
            {
              'front': [TextBlock(text: prompt).toJson()],
              'back': <Object>[],
            },
          deck.snapshot.cards.first.toJson(),
        ],
      },
    });
    repo.searchResponse = (_) async => PublicCatalogPage(items: [searchResult()]);
    await show(tester, const CommunityCatalogScreen(), reduceMotion: true);
    await submitSearch(tester, 'find');
    await tester.tap(find.text('Shell exercises'));
    await tester.pumpAndSettle();
    expect(find.byType(CommunityDeckScreen), findsOneWidget);
    expect(find.text('如何查找文件？ 1').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Next card').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Try find yourself').hitTestable(), findsOneWidget);
    expect(find.text('Add to study').hitTestable(), findsOneWidget);
  });

  testWidgets('guest toolbar controls have clearance and older servers receive no search requests', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await show(tester, const RootGate(), guest: true, guestProtocol: '2.26.0', textScale: 2);
    final search = find.byTooltip('Search decks');
    final demo = find.byTooltip('Preview the app offline');
    expect(search.hitTestable(), findsOneWidget);
    expect(demo.hitTestable(), findsOneWidget);
    final searchRect = tester.getRect(search);
    final demoRect = tester.getRect(demo);
    expect(searchRect.shortestSide, greaterThanOrEqualTo(48));
    expect(demoRect.shortestSide, greaterThanOrEqualTo(48));
    expect(demoRect.left - searchRect.right, greaterThanOrEqualTo(8));
    await tester.tap(search);
    await tester.pumpAndSettle();
    await submitSearch(tester, 'find');
    expect(find.text('Concept search is unavailable on this server.'), findsOneWidget);
    expect(repo.catalogCursors, isEmpty);
    expect(repo.searches, isEmpty);
  });

  for (final matchingSnapshot in [true, false]) {
    testWidgets('guest search opens a preview and carries the exact join intent, snapshot=$matchingSnapshot', (
      tester,
    ) async {
      final deck = linuxDeck();
      final version = matchingSnapshot ? deck.publicVersion : deck.publicVersion + 1;
      repo.guestPreview = CommunityPreview(
        publicDeckId: deck.publicDeckId,
        publicVersion: deck.publicVersion,
        cardIndex: 0,
        snapshot: deck.snapshot,
      );
      repo.searchResponse = (_) async => PublicCatalogPage(items: [searchResult(version: version)]);
      final c = await show(tester, const RootGate(), guest: true);
      await tester.tap(find.byTooltip('Search decks'));
      await tester.pumpAndSettle();
      expect(repo.catalogCursors, isEmpty);
      expect(find.text('Search for a concept or command.'), findsOneWidget);
      await submitSearch(tester, 'find');
      await tester.tap(find.text('Shell exercises'));
      await tester.pumpAndSettle();
      expect(c.read(sessionProvider), isNull);
      expect(find.byType(CommunityDeckScreen), findsOneWidget);
      expect(repo.calls.where((call) => call.startsWith('detail:')), isEmpty);
      final s = AppLocalizations.of(tester.element(find.byType(CommunityDeckScreen)));
      final action = find.widgetWithText(FilledButton, matchingSnapshot ? s.catalogJoin : s.communitySignIn);
      expect(find.byKey(const ValueKey('deck-sample-pages')), matchingSnapshot ? findsOneWidget : findsNothing);
      if (!matchingSnapshot) expect(find.text('12 cards practice find'), findsOneWidget);
      await tester.ensureVisible(action);
      await tester.tap(action.hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(ConnectScreen), findsOneWidget);
      expect(find.byType(CommunityCatalogScreen), findsNothing);
      expect(c.read(pendingCommunityIntentProvider)?.deckId, deck.publicDeckId);
      expect(c.read(pendingCommunityIntentProvider)?.version, version);
    });
  }

  for (final cardReports in [true, false]) {
    testWidgets('guest search reports the original index of a ranked sample, capability=$cardReports', (tester) async {
      useWorkspace('2.28.0', 'owner');
      final deck = linuxDeck();
      repo.guestPreview = CommunityPreview.fromJson({
        'public_deck_id': deck.publicDeckId,
        'public_version': deck.publicVersion,
        'card_index': 2,
        'delivery_id': null,
        'snapshot': {
          ...deck.snapshot.toJson(),
          'cards': [
            for (final prompt in ['First prompt', 'Second prompt', 'Third prompt'])
              {
                'front': [TextBlock(text: prompt).toJson()],
                'back': <Object>[],
              },
            deck.snapshot.cards.first.toJson(),
          ],
        },
      });
      repo.searchResponse = (_) async => PublicCatalogPage(items: [searchResult()]);
      final guest = await show(tester, const RootGate(), guest: true, cardReports: cardReports);
      await tester.tap(find.byTooltip('Search decks'));
      await tester.pumpAndSettle();
      await submitSearch(tester, 'find');
      expect(find.text('Find files with find . -type f'), findsOneWidget);
      await tester.tap(find.text('Shell exercises'));
      await tester.pumpAndSettle();
      expect(find.text('如何查找文件？ 1').hitTestable(), findsOneWidget);
      final more = find.byKey(const ValueKey('deck-sample-report')).hitTestable();
      if (!cardReports) {
        expect(more, findsNothing);
        expect(guest.read(pendingCommunityIntentProvider), isNull);
        return;
      }
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(repo.reportCommand, isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(find.byType(ConnectScreen), findsOneWidget);
      expect(find.byType(CommunityCatalogScreen), findsNothing);
      final intent = guest.read(pendingCommunityIntentProvider);
      expect(intent?.action, CommunityAction.reportCard);
      expect(intent?.deckId, deck.publicDeckId);
      expect(intent?.version, deck.publicVersion);
      expect(intent?.cardId, 'card-4');
      expect(repo.reportCommand, isNull);
    });
  }

  testWidgets('429, network failure and empty states stay below the search field and filters', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Object? failure = const ApiException(statusCode: 429, code: 'rate_limited', message: 'Slow down');
    repo.searchResponse = (_) async {
      if (failure case final error?) throw error;
      return const PublicCatalogPage(items: []);
    };
    await show(tester, const CommunityCatalogScreen(), textScale: 2, withPhoneInsets: true);
    await submitSearch(tester, 'find');
    final error = find.byKey(const ValueKey('catalog-error'));
    final filters = find.byKey(const ValueKey('catalog-filters'));
    final retry = find.descendant(of: error, matching: find.widgetWithText(TextButton, 'Retry'));
    expect(find.text('Too many searches. Wait a moment and try again.'), findsOneWidget);
    expect(tester.getRect(filters).bottom, lessThan(tester.getRect(error).top));
    expect(tester.getRect(retry).shortestSide, greaterThanOrEqualTo(48));
    failure = const NetworkException('Offline');
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Too many searches. Wait a moment and try again.'), findsNothing);
    expect(error.hitTestable(), findsOneWidget);
    failure = null;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    final empty = find.text('No matching decks.');
    expect(tester.getRect(filters).bottom, lessThan(tester.getRect(empty).top));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'find');
    expect(repo.searches.every((call) => call.query.q == 'find'), isTrue);
  });

  group('publishing', () {
    PublishedDeck published({int version = 3}) => PublishedDeck(
      sourceDeckId: _deck.id,
      publicDeckId: 'public-deck-7',
      publicVersion: version,
      title: 'Paper folds',
      cardCount: 12,
      addedByCount: 4,
      publishedAt: DateTime.utc(2026),
    );
    void useListedDecks() => session = session.withServerInfo(
      ServerInfo.fromJson({
        ...session.serverInfo.toJson(),
        'features': [...session.serverInfo.features, 'published-decks-v1'],
      }),
    );
    final next = find.byKey(const ValueKey('publish-continue'));
    final approve = find.byKey(const ValueKey('publish-approve'));
    final approved = 'approve:${_Community().proposal.receipt.proposalId}';

    Future<void> tapVisible(WidgetTester tester, Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    testWidgets('own cards need no extra fields: name and source are filled for the server', (tester) async {
      await show(tester, const PublishScreen());
      expect(find.text('Paper Kite'), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('publish-mine')));
      await tapVisible(tester, next);
      expect(repo.proposed!.target, isA<PublishTarget>());
      expect(repo.proposed!.credits, 'Paper Kite');
      expect(repo.proposed!.sources, ['Written by Paper Kite']);
      expect(repo.proposed!.rightsStatement, contains('CC BY-SA 4.0'));
      expect(repo.calls.where((call) => call.startsWith('approve')), isEmpty);

      expect(find.textContaining('Those parts stay private'), findsOneWidget);
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(find.text('Tick this to publish.').hitTestable(), findsOneWidget);
      expect(repo.calls.where((call) => call.startsWith('approve')), isEmpty);

      await tapVisible(tester, find.byKey(const ValueKey('publish-rights')));
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call.startsWith(approved)), hasLength(1));
      expect(find.text('Copy link'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('publish-share')));
      expect(shared, hasLength(1));
    });

    testWidgets('a missing answer is named and scrolled into view instead of a grey button', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await show(tester, const PublishScreen());
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('Pick one so people know where the cards come from.').hitTestable(), findsOneWidget);
      expect(repo.proposed, isNull);

      await tapVisible(tester, find.byKey(const ValueKey('publish-others')));
      expect(find.text('Add at least one source.'), findsNothing);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('Add at least one source.').hitTestable(), findsOneWidget);
      expect(repo.proposed, isNull);

      await tester.enterText(find.byKey(const ValueKey('publish-sources')), 'Old atlas\n\nhttps://example.com/map');
      await tester.pumpAndSettle();
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(repo.proposed!.sources, ['Old atlas', 'https://example.com/map']);
      expect(repo.proposed!.credits, 'Paper Kite');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a deck that is already public is updated, not published twice', (tester) async {
      useListedDecks();
      repo.publishedDecks = [published()];
      await show(tester, const PublishScreen());
      expect(find.text('Update your public deck'), findsOneWidget);
      expect(find.textContaining('already public (version 3)'), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('publish-mine')));
      await tester.ensureVisible(find.byKey(const ValueKey('publish-changes')));
      await tester.enterText(find.byKey(const ValueKey('publish-changes')), 'Two more folds');
      await tapVisible(tester, next);
      final target = repo.proposed!.target as UpdateTarget;
      expect((target.publicDeckId, target.expectedVersion), ('public-deck-7', 3));
      expect(repo.proposed!.modificationNote, 'Two more folds');
    });

    testWidgets('a refusal is explained beside the button and keeps what was entered', (tester) async {
      repo.proposeError = const ApiException(statusCode: 400, code: 'invalid_request', message: 'invalid input');
      await show(tester, const PublishScreen());
      await tapVisible(tester, find.byKey(const ValueKey('publish-mine')));
      await tapVisible(tester, next);
      expect(find.textContaining('The server didn’t accept this deck.').hitTestable(), findsOneWidget);
      expect(find.textContaining('invalid input'), findsNothing);
      repo.proposeError = null;
      await tapVisible(tester, next);
      expect(approve, findsOneWidget);
    });

    testWidgets('previewing again after a change elsewhere reads the deck afresh', (tester) async {
      await show(tester, const PublishScreen());
      final exports = feed.exports.length;
      await tapVisible(tester, find.byKey(const ValueKey('publish-mine')));
      repo.proposeError = const ApiException(statusCode: 409, code: 'conflict', message: 'changed');
      await tapVisible(tester, next);
      expect(approve, findsNothing);
      repo.proposeError = null;
      await tapVisible(tester, next);
      expect(approve, findsOneWidget);
      expect(feed.exports.length, exports + 1);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapVisible(tester, next);
      expect(approve, findsOneWidget);
      expect(feed.exports.length, exports + 2);
    });

    testWidgets('the public name can be set without publishing', (tester) async {
      repo.savedName = null;
      await show(tester, const SharedDecksScreen());
      expect(find.text('Not set yet'), findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('public-name')));
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('public-name-save'))).onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('public-name-field')), ' Mia R. ');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('public-name-save')));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('remember:Mia R.'));
      expect(find.text('Mia R.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('going back from the check returns to the form and leaves nothing waiting', (tester) async {
      await show(tester, const PublishScreen());
      await tapVisible(tester, find.byKey(const ValueKey('publish-mine')));
      await tapVisible(tester, next);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-form')), findsOneWidget);
      expect(repo.calls.last, 'discard:${repo.proposal.receipt.proposalId}');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-form')), findsOneWidget);
    });

    testWidgets('shared decks lists public decks and prepared versions with the client that made them', (tester) async {
      useListedDecks();
      repo
        ..publishedDecks = [published(version: 2)]
        ..pendingProposals.add(repo.proposal);
      await show(tester, const SharedDecksScreen());
      expect(find.text('Paper folds'), findsOneWidget);
      expect(find.text('12 cards · Added by 4 learners · Version 2'), findsOneWidget);
      final proposal = repo.proposal;
      final client = find.text('Prepared by ${proposal.clientLabel}');
      await tapVisible(tester, client);
      expect(client, findsOneWidget);
      await tapVisible(tester, find.byKey(const ValueKey('publish-rights')));
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(repo.calls.where((call) => call != 'get'), [
        'approve:${proposal.receipt.proposalId}:${proposal.receipt.snapshotDigest.value}',
      ]);
    });

    testWidgets('the button on my own deck opens the original and makes no copy', (tester) async {
      useListedDecks();
      repo.publishedDecks = [published()];
      final opened = <String>[];
      await show(tester, CommunityCatalogScreen(onContinue: opened.add), content: _OwnContent([_deck]));
      await tapVisible(tester, find.text('Yours · Study').first);
      expect(opened, [_deck.id]);
      expect(repo.calls.where((call) => call.startsWith('fork')), isEmpty);
    });

    testWidgets('after the original is deleted, my public deck can be added again', (tester) async {
      useListedDecks();
      repo.publishedDecks = [published()];
      final content = _OwnContent([]);
      await show(tester, CommunityCatalogScreen(onContinue: (_) {}), content: content);
      expect(content.reads, isPositive);
      expect(find.text('Yours · Study'), findsNothing);
      expect(find.text('Add to study'), findsWidgets);
    });

    testWidgets('declining a prepared version asks once and removes it', (tester) async {
      repo.pendingProposals.add(repo.proposal);
      await show(tester, const SharedDecksScreen());
      await tapVisible(tester, find.text('Prepared by ${repo.proposal.clientLabel}'));
      await tester.tap(find.byKey(const ValueKey('publish-discard')));
      await tester.pumpAndSettle();
      expect(repo.calls, isEmpty);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      expect(repo.calls, ['discard:${repo.proposal.receipt.proposalId}']);
      expect(find.byType(SharedDecksScreen), findsOneWidget);
      expect(find.text('Waiting for your OK'), findsNothing);
    });

    for (final locale in ['en', 'zh']) {
      testWidgets('publishing fits a small phone at 200% in $locale', (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final semantics = tester.ensureSemantics();
        await show(tester, const PublishScreen(), locale: locale, textScale: 2);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tapVisible(tester, find.byKey(const ValueKey('publish-mine')));
        await tapVisible(tester, next);
        await tapVisible(tester, find.byType(Checkbox));
        await tapVisible(tester, approve);
        expect(find.byKey(const ValueKey('publish-done')), findsOneWidget);
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  });
}
