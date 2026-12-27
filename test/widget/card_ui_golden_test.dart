import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/appearance/card_content_scale.dart';
import 'package:memoswish/presentation/brand_mark.dart';
import 'package:memoswish/presentation/community/community_providers.dart';
import 'package:memoswish/presentation/community/guest_feed.dart';
import 'package:memoswish/presentation/community/preview_card.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/content/content_screen.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/card_action_bar.dart';
import 'package:memoswish/presentation/feed/widgets/card_face_title.dart';
import 'package:memoswish/presentation/feed/widgets/card_metadata.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/feed/widgets/code_block.dart';
import 'package:memoswish/presentation/feed/widgets/command_examples.dart';
import 'package:memoswish/presentation/feed/widgets/feed_header.dart';
import 'package:memoswish/presentation/feed/widgets/stats_starred_sheet.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/library/library_screen.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/advanced_screen.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/card_finders.dart';
import '../support/fakes.dart';
import '../support/session_fakes.dart';
import '../support/theme.dart';

class _Catalog extends Fake implements CommunityRepository {
  _Catalog({this.withUpdate = false, this.longDetail = false});
  final bool withUpdate;
  final bool longDetail;
  @override
  Future<AccountFeedPreferences> preferences() async => const AccountFeedPreferences(onlyOwnKnowledge: false);

  @override
  Future<AnonymousCommunityFeed> anonymousFeed({String? cursor, String? preferredLanguage}) async =>
      AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json'));

  @override
  Future<PublicCatalogPage> catalog(PublicCatalogQuery query, {CancelToken? cancelToken}) async => PublicCatalogPage(
    items: [
      PublicDeckSummary(
        publicDeckId: 'containers',
        publicVersion: withUpdate ? 2 : 1,
        title: deckName,
        description: '用实例学习容器网络与镜像管理。',
        language: 'zh-CN',
        tags: ['linux', 'containers'],
        cardCount: 26,
        addedByCount: 12,
        author: const PublicAuthor(publicAuthorId: 'author', pseudonym: 'Memoswish'),
      ),
      const PublicDeckSummary(
        publicDeckId: 'maps',
        publicVersion: 1,
        title: 'Map reading',
        description: 'Learn to describe a route with two cards.',
        language: 'en-GB',
        tags: ['geography'],
        cardCount: 2,
        addedByCount: 0,
        author: PublicAuthor(publicAuthorId: 'author', pseudonym: 'Memoswish'),
      ),
      const PublicDeckSummary(
        publicDeckId: 'words',
        publicVersion: 1,
        title: '法语用法',
        description: '用实例学习常用语。',
        language: 'fr',
        tags: ['language'],
        cardCount: 30,
        addedByCount: 1,
        author: PublicAuthor(publicAuthorId: 'author', pseudonym: 'Memoswish'),
      ),
      const PublicDeckSummary(
        publicDeckId: 'shell',
        publicVersion: 1,
        title: 'Shell navigation',
        description: '用实例学习如何浏览目录。',
        language: 'zh',
        tags: ['linux', 'shell'],
        cardCount: 24,
        addedByCount: 3,
        author: PublicAuthor(publicAuthorId: 'author', pseudonym: 'Memoswish'),
      ),
    ],
  );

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
    final listing = await catalog(const PublicCatalogQuery());
    return PublicCatalogPage(
      items: [
        PublicDeckSummary.fromJson({
          ...listing.items.first.toJson(),
          'search_match': {
            'matching_card_count': 12,
            'snippets': ['find . -type f', '在容器中用 find 查找文件。', 'cmd:find'],
          },
        }),
      ],
    );
  }

  @override
  Future<CommunityForkReceipt?> currentFork(String id, {String? deckId}) async => withUpdate && id == 'containers'
      ? CommunityForkReceipt(publicDeckId: id, publicVersion: 1, deckId: testCard('card0').deckId)
      : null;

  @override
  Future<PublicDeckDetail> detail(String id) async {
    final fixture = PublicDeckDetail.fromJson(loadFixture('public-deck-detail.json'));
    if (id != 'containers') return fixture;
    return PublicDeckDetail.fromJson({
      ...fixture.toJson(),
      'public_deck_id': id,
      'public_version': withUpdate ? 2 : 1,
      'added_by_count': 12,
      'snapshot': {
        ...fixture.snapshot.toJson(),
        'title': longDetail ? 'Linux 命令 · 容器与镜像 · 用实例学习容器网络与镜像管理 · 容器网络与镜像管理' : deckName,
        if (longDetail)
          'attribution': {
            ...fixture.snapshot.attribution.toJson(),
            'author': {
              ...fixture.snapshot.attribution.author.toJson(),
              'pseudonym': 'Paper Kite, Blue Finch and the Open Learning Contributors',
            },
          },
        'description': '用实例学习容器网络与镜像管理。',
        'language': 'zh-CN',
        'cards': [
          for (var i = 0; i < 26; i++)
            {
              'front': [TextBlock(text: '如何${examples[i % examples.length].$1}？').toJson()],
              'back': [
                CodeBlock(language: 'shell', source: examples[i % examples.length].$2).toJson(),
                TextBlock(text: examples[i % examples.length].$1).toJson(),
              ],
            },
        ],
      },
    });
  }

  @override
  Future<CommunitySubscriptionsPage> subscriptions({String? cursor}) async {
    final decks = (await catalog(const PublicCatalogQuery())).items;
    return CommunitySubscriptionsPage(
      items: [CommunitySubscriptionEntry(deck: decks.first, hasNewVersion: withUpdate)],
    );
  }
}

class _StartupFeed extends FakeFeedRepository {
  _StartupFeed(super.pages, {required super.decks, this.gate});

  final Completer<void>? gate;

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    if (gate != null) await gate!.future;
    return super.fetchPage(sessionId: sessionId, cursor: cursor, requestId: requestId, deckId: deckId, limit: limit);
  }
}

const shortDeckName = 'Linux 命令 · 容器与镜像';
const englishDeckName = 'Containers and images';
const deckName = 'Linux 命令 · 容器与镜像 (Containers and images)';
const command = 'docker container rm';
const examples = [
  ('移除容器', 'docker container rm <容器1 容器2 ...>'),
  ('显示帮助', 'docker container rm --help'),
  ('移除容器以及其文件卷', 'docker container rm -v <容器>'),
  ('强制移除容器', 'docker container rm -f <容器1 容器2 ...>'),
];

const _sampleEnd = 'Read after the final example.';

String _sampleCommand(int index) => 'docker container rm sample-$index  \r\n';

LearnCard _card(bool vocabulary, String frontCommand, {int? exampleCount}) => LearnCard.fromJson({
  ...testCard('card0').toJson(),
  'front': vocabulary ? {'title': 'serendipity', 'subtitle': '不期而遇的美好。'} : {'title': frontCommand, 'subtitle': '移除容器。'},
  'tags': vocabulary ? ['词汇'] : ['linux', 'containers'],
  if (!vocabulary)
    'attributes': {
      'community_origin': {'public_deck_id': 'containers', 'public_version': 1},
      'community_attribution': {
        'author': {'public_author_id': 'author', 'pseudonym': 'Memoswish'},
        'credits': 'Contributors',
        'license': 'CC-BY-SA-4.0',
        'sources': [],
        'modification_note': 'Edited',
        'rights_statement': 'Example',
      },
    },
  'back': vocabulary
      ? {'title': '意外发现'}
      : {
          'title': examples.first.$1,
          'blocks': [
            for (final (i, example) in [
              if (exampleCount == null) ...[
                ...examples,
                ...examples,
                ('最后一个例子', 'docker container rm sample'),
              ] else
                for (var index = 1; index <= exampleCount; index++) ('Example $index', _sampleCommand(index)),
            ].indexed) ...[
              if (i != 0) {'type': 'text', 'text': example.$1},
              {'type': 'code', 'language': 'shell', 'source': example.$2},
            ],
            if (exampleCount != null) {'type': 'text', 'text': _sampleEnd},
          ],
        },
});

Future<void> _pumpStudyPane(
  WidgetTester tester,
  LearnCard card, {
  required double width,
  required double height,
  bool compact = false,
  double scale = 1,
}) async {
  final locale = const Locale('en');
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: LearnCardView(
                item: FeedItem(card: card, slot: 0, reason: FeedReason.new_),
                compact: compact,
                hasNextPage: true,
                isActive: true,
                isFavorite: false,
                muted: false,
                buffering: false,
                onDoubleTap: () {},
                onFlip: (_) {},
                onLongPress: () {},
                onToggleMute: () {},
                onReplay: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byTooltip('Flip').hitTestable());
  await tester.pump(const Duration(milliseconds: 310));
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _feed(
  WidgetTester tester, {
  required double width,
  required double scale,
  required Brightness brightness,
  double height = 800,
  Locale locale = const Locale('zh'),
  bool vocabulary = false,
  String frontCommand = command,
  LearnCard? firstCard,
  int? exampleCount,
  bool withCatalog = false,
  bool withUpdate = false,
  bool withGuest = false,
  bool withSignedPreview = false,
  CommunityPreview? studyPreview,
  bool withCache = false,
  bool disableAnimations = true,
  Future<void> Function(ProviderContainer)? onLoading,
  ValueNotifier<bool>? contrastFont,
  ServerInfo? serverInfoFixture,
}) async {
  const dpr = 2.0;
  tester.view.devicePixelRatio = dpr;
  tester.view.physicalSize = Size(width * dpr, height * dpr);
  tester.view.padding = const FakeViewPadding(top: 24 * dpr, bottom: 24 * dpr);
  addTearDown(tester.view.reset);
  final clock = FakeClock();
  final page = testPage(3);
  final gate = onLoading == null ? null : Completer<void>();
  final normalPage = FeedPage.fromJson({
    ...page.toJson(),
    'items': [
      for (final (i, item) in page.items.indexed)
        {
          ...item.toJson(),
          if (i == 0) 'card': (firstCard ?? _card(vocabulary, frontCommand, exampleCount: exampleCount)).toJson(),
        },
    ],
  });
  final repo = _StartupFeed(
    [
      if (studyPreview != null)
        CommunityFeedPage(
          MixedFeedPage(
            items: [MixedLearningItem(normalPage.items.first), MixedCommunityPreview(studyPreview)],
            mode: normalPage.mode,
            policyVersion: normalPage.policyVersion,
            sessionId: normalPage.sessionId,
            nextCursor: normalPage.nextCursor,
            prefetch: normalPage.prefetch,
            generatedAt: normalPage.generatedAt,
          ),
        )
      else if (withSignedPreview)
        CommunityFeedPage(MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json')))
      else
        normalPage,
    ],
    gate: gate,
    decks: [
      for (var i = 0; i < 10; i++)
        Deck(
          id: i == 0 ? 'deck' : 'other$i',
          title: i == 0 ? deckName : '卡组 $i',
          language: 'zh',
          description: i == 0 ? '学习容器网络。合并 tldr 与其他来源。' : '',
          cardCount: 3,
          createdAt: DateTime.utc(2026),
        ),
    ],
  );
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final signedIn = opaque(clock, account: '示例学习者', workspace: true);
  final fixture =
      serverInfoFixture ?? (withCatalog ? signedIn.serverInfo : ServerInfo.fromJson(loadFixture('server-info.json')));
  final serverInfo = ServerInfo.fromJson({
    ...fixture.toJson(),
    'version': testSettingsServerVersion,
    // 继续覆盖 2.27 的确认弹窗。2.29 差异页由社区组件测试覆盖。
    if (withCatalog) 'protocol_version': withUpdate ? '2.27.0' : '2.34.0',
  });
  final session = withCatalog
      ? Session(
          mode: signedIn.mode,
          baseUrl: 'https://example.com',
          serverInfo: serverInfo,
          accountCredentials: signedIn.accountCredentials,
          workspaceCredentials: signedIn.workspaceCredentials,
        )
      : Session(mode: ConnectionMode.selfHosted, baseUrl: 'https://example.com', serverInfo: serverInfo);
  final sessionStore = MemorySessionStore(
    session: session,
    settings: AppSettings(locale: locale.languageCode),
  );
  if (withCache) {
    final cached = testPage(1, firstSlot: 77);
    await sessionStore.saveCachedFeedPage(cached, scope: AccountScope.fromSession(session), acquiredAt: clock.nowUtc());
  }
  final container = ProviderContainer(
    overrides: [
      studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
      if (withCatalog) ...[
        communityVisibleProvider.overrideWithValue(true),
        communityCardReportsProvider.overrideWithValue(const AsyncData(true)),
        // 截图固定原地更新样式，角色权限由社区组件测试覆盖。
        if (withUpdate) communityForkUpdatesProvider.overrideWithValue(true),
        communityRepositoryProvider.overrideWithValue(_Catalog(withUpdate: withUpdate, longDetail: width == 360)),
      ],
      sharedPreferencesProvider.overrideWithValue(preferences),
      appearanceStoreProvider.overrideWithValue(testAppearanceStore(preferences)),
      if (withGuest || withCatalog) publicServerUrlProvider.overrideWithValue('https://example.com'),
      if (withGuest) ...[
        guestRepositoryProvider.overrideWithValue(_Catalog()),
        guestCardReportsProvider.overrideWithValue(const AsyncData(true)),
      ],
      sessionStoreProvider.overrideWithValue(sessionStore),
      clockProvider.overrideWithValue(clock),
      schedulerProvider.overrideWithValue(ManualScheduler(clock)),
      feedRepositoryProvider.overrideWithValue(repo),
      feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
      feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
      assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
      audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
      audioSessionProvider.overrideWithValue(SilentAudioSession()),
    ],
  );
  addTearDown(container.dispose);
  final theme = buildMemoswishTheme(brightness: brightness);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: ValueListenableBuilder<bool>(
        valueListenable: contrastFont ?? const AlwaysStoppedAnimation(false),
        builder: (context, useSolidGlyphs, _) => MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // Ahem 不含汉字，另备一款把汉字都画成实心方块的测试字体，否则回退到真实字体又会采到笔画边缘。
          theme: useSolidGlyphs
              ? withFont(theme, 'Ahem', fallback: const ['Solid CJK'])
              : withFont(theme, 'Card Golden SC'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale), disableAnimations: disableAnimations),
            child: RepaintBoundary(
              key: const ValueKey('capture'),
              child: ColoredBox(
                color: theme.colorScheme.surface,
                child: Consumer(
                  builder: (_, ref, _) =>
                      CardTextSizeScope(size: ref.watch(appearanceProvider).cardTextSize, child: child!),
                ),
              ),
            ),
          ),
          home: withGuest ? GuestFeed(onConnect: () {}) : FeedScreen(key: ObjectKey(container)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (gate != null) {
    await onLoading!(container);
    gate.complete();
    await tester.pumpAndSettle();
  }
  if (withGuest || withSignedPreview || studyPreview != null) return container;
  await tester.tap(find.byKey(const ValueKey('deck-filter-button')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'images');
  await tester.pumpAndSettle();
  expect(find.text('卡组 1'), findsNothing);
  final displayedDeckName = locale.languageCode == 'en' ? englishDeckName : shortDeckName;
  expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(displayedDeckName)), findsOneWidget);
  expect(find.text('学习容器网络。'), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('deck-option-deck')));
  await tester.pumpAndSettle();
  expect(
    container.read(feedControllerProvider).items,
    isNotEmpty,
    reason: container.read(feedControllerProvider).error.toString(),
  );
  return container;
}

Future<void> _precacheStudyBrand(WidgetTester tester) async {
  final mark = find.descendant(of: find.byType(FeedHeader), matching: find.byType(Image));
  await tester.runAsync(() => precacheImage(tester.widget<Image>(mark).image, tester.element(mark)));
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name, {bool header = false}) async {
  if (find.byType(RawScrollbar).evaluate().isNotEmpty) {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }
  if (header) {
    final brand = find.byType(BrandMark);
    final image = find.descendant(of: brand, matching: find.byType(Image));
    await tester.runAsync(() async {
      await precacheImage(tester.widget<Image>(image).image, tester.element(image));
    });
    await tester.pumpAndSettle();
    final raw = find.descendant(of: image, matching: find.byType(RawImage));
    expect(tester.widget<RawImage>(raw).image, isNotNull);
  }
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('capture')));
  final image = await boundary.toImage(pixelRatio: 2);
  if (header) {
    final height = ((tester.getBottomLeft(find.byType(FeedHeader)).dy + 4) * 2).ceil();
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImage(image, Offset.zero, Paint());
    final picture = recorder.endRecording();
    final crop = await picture.toImage(image.width, height);
    await expectLater(crop, matchesGoldenFile('goldens/cards/$name.png'));
    crop.dispose();
    picture.dispose();
  } else {
    await expectLater(image, matchesGoldenFile('goldens/cards/$name.png'));
  }
  image.dispose();
}

bool _hasFocus(WidgetTester tester, Finder finder) {
  final target = tester.element(finder);
  var focused = FocusManager.instance.primaryFocus?.context == target;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
    focused = focused || element == target;
    return !focused;
  });
  return focused;
}

Future<void> _tabTo(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 30 && !_hasFocus(tester, finder); attempt++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
  }
  expect(_hasFocus(tester, finder), isTrue, reason: 'Keyboard focus must reach $finder');
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

Rect _expectDock(WidgetTester tester, AppLocalizations s, {String? primary}) {
  final dock = find.byKey(const ValueKey('study-action-dock'));
  final bounds = tester.getRect(dock);
  final nav = tester.getRect(find.byType(NavigationBar));
  expect(bounds.bottom, nav.top);
  final actions = [
    primary ?? s.favorite,
    s.flip,
    s.cardMoreActions,
  ].map((label) => find.byTooltip(label).hitTestable()).toList();
  final targets = actions.map(tester.getRect).toList();
  final destinations = find.byType(NavigationDestination).hitTestable();
  for (final destination in tester.widgetList<NavigationDestination>(destinations)) {
    final target = tester.getRect(find.byWidget(destination));
    expect(target.shortestSide, greaterThanOrEqualTo(48));
    expect(target.top - targets[1].bottom, greaterThanOrEqualTo(8));
  }
  expect(targets[1].center.dx, closeTo(bounds.center.dx, .01));
  for (var index = 0; index < actions.length; index++) {
    final action = actions[index];
    final target = targets[index];
    expect(target.shortestSide, greaterThanOrEqualTo(48));
    expect(bounds.inflate(.01).contains(target.topLeft), isTrue);
    expect(bounds.inflate(.01).contains(target.bottomRight), isTrue);
    if (index > 0) expect(target.left - targets[index - 1].right, greaterThanOrEqualTo(8));
    expect(action.hitTestable(at: const Alignment(-.95, .95)), findsOneWidget);
    final text = find.descendant(of: action, matching: find.byType(Text));
    final label = tester.renderObject<RenderParagraph>(find.descendant(of: text, matching: find.byType(RichText)));
    expect(label.didExceedMaxLines, isFalse);
    expect(label.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(label.size.width + .01));
  }
  return bounds;
}

void _expectBackChrome(WidgetTester tester, AppLocalizations s, Rect frontHeader, Rect frontDock, double scale) {
  final backHeader = tester.getRect(find.byKey(const ValueKey('study-back-header')));
  final backDock = _expectDock(tester, s);
  final viewport = tester.getRect(find.byKey(const ValueKey('command-examples')));
  expect(backDock, frontDock);
  expect(backHeader.top, closeTo(frontHeader.top, .01));
  expect(backHeader.bottom, closeTo(frontHeader.bottom, .01));
  expect(viewport.left, 16);
  expect(viewport.right, backDock.right - 16);
  expect(viewport.bottom, closeTo(backDock.top, .01));
  if (scale == 1) {
    expect(backHeader.height, 56);
    expect(backDock.height, 56);
    expect(viewport.top, closeTo(backHeader.bottom, .01));
    if (backDock.width == 360) {
      expect(backHeader.bottom, 80);
      expect(backDock.top, 656);
      expect(viewport.height, 576);
    }
  } else {
    expect(find.byType(SliverAppBar), findsOneWidget);
    expect(backDock.top - backHeader.bottom, greaterThanOrEqualTo(backDock.bottom * .55));
  }
  final color = tester.widget<Container>(find.byKey(const ValueKey('study-action-dock'))).color;
  final scheme = Theme.of(tester.element(find.byType(CardActionBar).hitTestable())).colorScheme;
  expect(color, scheme.surface);
  expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).backgroundColor, scheme.surface);
}

void main() {
  setUpAll(() async {
    for (final (family, name) in [('Card Golden SC', 'sans'), ('monospace', 'mono'), ('Solid CJK', 'solid-cjk')]) {
      final loader = FontLoader(family)
        ..addFont(File('test/support/fonts/$name.otf').readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  testWidgets('Settings About pixels are independent of the server package version in the contract fixture', (
    tester,
  ) async {
    Future<Uint8List> renderAbout(String fixtureServerVersion) async {
      await _feed(
        tester,
        width: 360,
        scale: 1,
        brightness: Brightness.light,
        withCatalog: true,
        withSignedPreview: true,
        serverInfoFixture: ServerInfo.fromJson({
          ...loadFixture('server-info.json'),
          'mode': 'multi_tenant',
          'version': fixtureServerVersion,
        }),
      );
      final navigator = Navigator.of(tester.element(find.byType(FeedScreen)));
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const AdvancedScreen())));
      await tester.pumpAndSettle();
      final server = find.byKey(const ValueKey('server-info'));
      await tester.ensureVisible(server);
      await tester.pumpAndSettle();
      expect(server.hitTestable(), findsOneWidget);
      final capture = find.byKey(const ValueKey('capture'));
      final boundary = tester.renderObject<RenderRepaintBoundary>(capture);
      final bounds = tester.getRect(server).shift(-tester.getTopLeft(capture));
      final layer = boundary.debugLayer! as OffsetLayer;
      final pixels = await tester.runAsync(() async {
        final image = await layer.toImage(bounds, pixelRatio: 2);
        try {
          return (await image.toByteData())!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      return pixels!;
    }

    final development = await renderAbout('1.1.0-dev');
    final release = await renderAbout('1.0.0');
    expect(listEquals(development, release), isTrue, reason: 'The About row must render the fixed test version');
  });

  testWidgets('320 dp header destinations activate at 200% with 8 dp target clearance', (tester) async {
    final container = await _feed(tester, width: 320, height: 568, scale: 2, brightness: Brightness.dark);
    final deck = find.byKey(const ValueKey('deck-filter-button'));
    final profile = find.widgetWithText(NavigationDestination, '我的');
    final stats = find.byKey(const ValueKey('stats-starred-button'));
    final menu = find.byKey(const ValueKey('feed-overflow'));
    final targets = [deck, stats, menu];
    for (var i = 0; i < targets.length; i++) {
      expect(targets[i].hitTestable(), findsOneWidget);
      final rect = tester.getRect(targets[i]);
      expect(rect.shortestSide, greaterThanOrEqualTo(48));
      if (i > 0) expect(rect.left - tester.getRect(targets[i - 1]).right, greaterThanOrEqualTo(8));
    }

    Future<void> activate(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> close(Finder destination) async {
      expect(destination, findsOneWidget);
      Navigator.of(tester.element(destination)).pop();
      await tester.pumpAndSettle();
    }

    await activate(deck);
    await close(find.byType(TextField));
    await activate(profile);
    await tester.ensureVisible(find.text('资料库'));
    await tester.pumpAndSettle();
    await activate(find.text('资料库').hitTestable());
    await close(find.byType(LibraryScreen));
    await activate(find.widgetWithText(NavigationDestination, '学习'));
    await activate(stats);
    await close(find.byType(StatsAndStarredSheet));
    await activate(profile);
    await tester.ensureVisible(find.text('设置'));
    await activate(find.text('设置').hitTestable());
    await close(find.byType(SettingsScreen));
    await tester.ensureVisible(find.byKey(const ValueKey('content-entry')));
    await tester.pumpAndSettle();
    await activate(find.byKey(const ValueKey('content-entry')).hitTestable());
    final content = find.byType(ContentScreen);
    expect(content, findsOneWidget);
    Navigator.of(tester.element(content)).pop('deck');
    await tester.pumpAndSettle();
    expect(deck.hitTestable(), findsOneWidget);
    await activate(menu);
    await activate(find.byKey(const ValueKey('debug-hud-button')).hitTestable());
    expect(container.read(settingsProvider).showDebugHud, isTrue);
    await activate(profile);
    await tester.ensureVisible(find.text('设置'));
    await activate(find.text('设置').hitTestable());
    final language = find.byKey(const ValueKey('interface-language'));
    await tester.scrollUntilVisible(language, 160);
    await activate(language.hitTestable());
    await activate(find.text('English').hitTestable());
    expect(container.read(settingsProvider).locale, 'en');
    expect(tester.takeException(), isNull);
  });

  testWidgets('prose chooses a measured 30, 26 or 22 sp while keeping the full prompt', (tester) async {
    for (final (prompt, expected) in [('词', 30), ('一' * 17, 26), ('一' * 30, 22)]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Ahem'),
          home: Center(
            child: SizedBox(width: 240, child: CardFaceTitle(title: prompt)),
          ),
        ),
      );
      expect(tester.widget<Text>(find.text(prompt)).style!.fontSize, expected);
      expect(tester.widget<Text>(find.text(prompt)).maxLines, isNull);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            child: CardFaceTitle(title: 'ls', command: 'ls'),
          ),
        ),
      ),
    );
    expect(tester.widget<Text>(find.text('ls')).style!.fontSize, 28);
  });

  for (final (prompt, monospace) in [
    ('rpmkeys', true),
    ('zypper', true),
    ('nala', true),
    ('着', false),
    ('fold', false),
  ]) {
    testWidgets('Study prompt keeps its typeface at enlarged card size: $prompt', (tester) async {
      final card = LearnCard.fromJson({
        ..._card(true, command).toJson(),
        'front': {'title': prompt},
        'back': {'title': 'Meaning'},
      });
      await _feed(tester, width: 360, scale: 2, brightness: Brightness.light, firstCard: card);
      final title = find.descendant(of: find.byType(CardFaceTitle).hitTestable(), matching: find.text(prompt));
      final style = tester.widget<Text>(title).style!;
      expect(style.fontFamily == 'monospace', monospace);
      if (!monospace) expect(style.fontSize, inInclusiveRange(48, 64));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the compact catalog selector activates from its padded keyboard focus', (tester) async {
    await _feed(tester, width: 360, brightness: Brightness.light, scale: 1, withCatalog: true);
    final s = lookupAppLocalizations(const Locale('zh'));
    await tester.tap(find.widgetWithText(NavigationDestination, s.communityTitle));
    await tester.pumpAndSettle();
    final tabs = find.byKey(const ValueKey('catalog-tabs'));
    final fourthDeck = find.byKey(const ValueKey('catalog-deck-shell'));
    expect(fourthDeck.hitTestable(), findsOneWidget);
    for (final (label, count) in [(s.communityFollowing, 0), (s.catalogDiscover, 1)]) {
      final segment = find.descendant(of: tabs, matching: find.widgetWithText(TextButton, label));
      final focus = Focus.of(tester.element(segment));
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(focus.hasPrimaryFocus, isTrue);
      expect(focus.rect.height, 48);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(fourthDeck.hitTestable(), findsNWidgets(count));
      // 读屏聚焦的那一项同时带着名称和是否选中。
      for (final other in [s.communityFollowing, s.catalogDiscover]) {
        expect(
          tester.getSemantics(find.descendant(of: tabs, matching: find.widgetWithText(TextButton, other))),
          isSemantics(label: other, isButton: true, isSelected: other == label, hasTapAction: true),
        );
      }
    }
  });

  for (final (locale, systemScale) in [('zh', 1.0), ('zh', 2.0), ('en', 1.0), ('en', 1.2), ('en', 2.0)]) {
    testWidgets('card text setting composes with ${locale}_${systemScale}x system text', (tester) async {
      final s = lookupAppLocalizations(Locale(locale));
      final container = await _feed(
        tester,
        width: 360,
        brightness: Brightness.light,
        scale: systemScale,
        locale: Locale(locale),
        withCatalog: true,
      );
      Future<void> choose(String label) async {
        await tester.tap(find.widgetWithText(NavigationDestination, s.navProfile));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(s.settings));
        await tester.pumpAndSettle();
        await tester.tap(find.text(s.settings).hitTestable());
        await tester.pumpAndSettle();
        final tile = find.byKey(const ValueKey('card-text-size'));
        await tester.ensureVisible(tile);
        await tester.tap(tile.hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, label).hitTestable());
        await tester.pumpAndSettle();
        expect(find.descendant(of: tile, matching: find.text(label)), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(NavigationDestination, s.navStudy));
        await tester.pumpAndSettle();
      }

      double effectiveScale(Finder finder) => MediaQuery.textScalerOf(tester.element(finder)).scale(30) / 30;

      final prompt = find.byWidgetPredicate((widget) => widget is CardFaceTitle && widget.command == command);
      final flip = find.byTooltip(s.flip);
      expect(effectiveScale(prompt), systemScale);
      for (final (label, option, expected) in [
        (s.cardTextSmaller, CardTextSize.smaller, systemScale * .9),
        (s.cardTextLarger, CardTextSize.larger, systemScale == 2 ? 2.0 : systemScale * 1.15),
        (s.cardTextStandard, CardTextSize.standard, systemScale),
      ]) {
        await choose(label);
        expect(container.read(appearanceStoreProvider).read()['cardTextSize'], option.name);
        expect(effectiveScale(prompt), closeTo(expected, .001));
        expect(effectiveScale(flip), systemScale);
        final frontHeader = tester.getRect(find.byKey(const ValueKey('study-front-header')));
        await tester.tap(flip);
        await tester.pumpAndSettle();
        final backHeader = find.byKey(const ValueKey('study-back-header'));
        expect(tester.getTopLeft(backHeader).dy, frontHeader.top);
        expect(tester.getBottomLeft(backHeader).dy, frontHeader.bottom);
        expect(
          find.ancestor(of: backHeader, matching: find.byType(SliverAppBar)),
          systemScale > 1.3 || expected > 1.3 ? findsOneWidget : findsNothing,
        );
        final backPrompt = find.descendant(of: backHeader, matching: find.text(command));
        final promptScaler =
            tester.widget<Text>(backPrompt).textScaler ?? MediaQuery.textScalerOf(tester.element(backPrompt));
        expect(promptScaler.scale(20) / 20, closeTo(expected, .001));
        expect(effectiveScale(find.byType(CommandExampleRow).first), closeTo(expected, .001));
        expect(effectiveScale(find.byType(CodeBlockView).first), closeTo(expected, .001));
        await tester.tap(flip);
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(NavigationDestination, s.communityTitle));
        await tester.pumpAndSettle();
        await tester.tap(find.text(locale == 'zh' ? shortDeckName : englishDeckName).hitTestable());
        await tester.pumpAndSettle();
        expect(effectiveScale(find.text('如何${examples.first.$1}？')), closeTo(expected, .001));
        expect(effectiveScale(find.byKey(const ValueKey('deck-sample-flip'))), systemScale);
        expect(find.widgetWithText(OutlinedButton, s.previewViewAll(26)).hitTestable(), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final (locale, width) in [('zh', 360.0), ('zh', 412.0), ('zh', 720.0), ('en', 360.0)]) {
    final english = locale == 'en';
    final s = lookupAppLocalizations(Locale(locale));
    final displayedDeckName = english ? englishDeckName : shortDeckName;
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        if (english && (brightness == Brightness.light ? scale != 1 : scale != 2)) continue;
        final name = '${english ? 'en-' : ''}${width.toInt()}-${brightness.name}-${scale.toInt()}x';
        testWidgets('UX golden and accessibility matrix $name', (tester) async {
          final semantics = tester.ensureSemantics();
          final contrastFont = ValueNotifier(false);
          addTearDown(contrastFont.dispose);
          try {
            Future<void> capture(String scene, {Finder? region, bool golden = true}) async {
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: scene);
              await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: scene);
              // Flutter 的像素采样使用最常见颜色，实心字形避免抗锯齿边缘被误判为正文颜色。
              contrastFont.value = true;
              await tester.pumpAndSettle();
              await expectLater(tester, meetsGuideline(textContrastGuideline), reason: scene);
              contrastFont.value = false;
              await tester.pumpAndSettle();
              if (!golden ||
                  (english &&
                      !{
                        'front',
                        'back',
                        'settings',
                        'card-text-size',
                        'catalog',
                        'catalog-detail',
                        'catalog-search',
                        'profile',
                      }.contains(scene))) {
                return;
              }
              if (region == null) {
                await _capture(tester, 'ux-$scene-$name');
                return;
              }
              final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('capture')));
              final image = await boundary.toImage(pixelRatio: 2);
              final rect = tester.getRect(region);
              final recorder = ui.PictureRecorder();
              Canvas(recorder).drawImage(image, Offset(-rect.left * 2, -rect.top * 2), Paint());
              final picture = recorder.endRecording();
              final crop = await picture.toImage((rect.width * 2).round(), (rect.height * 2).round());
              await expectLater(crop, matchesGoldenFile('goldens/cards/ux-$scene-$name.png'));
              crop.dispose();
              picture.dispose();
              image.dispose();
            }

            await _feed(
              tester,
              width: width,
              locale: Locale(locale),
              height: switch (width) {
                360 => 800,
                412 => 915,
                _ => 1024,
              },
              scale: scale,
              brightness: brightness,
              withCatalog: true,
              withUpdate: !english,
              contrastFont: contrastFont,
              onLoading: (container) async {
                expect(container.read(feedControllerProvider).entries, isEmpty);
                await capture('loading');
              },
            );

            await _precacheStudyBrand(tester);
            if (!english) {
              await capture('banner');
              final dismiss = find.byTooltip('关闭版本提醒');
              final bannerButton = find.bySemanticsLabel('更新：$shortDeckName');
              expect(dismiss.hitTestable(), findsOneWidget);
              expect(bannerButton, findsOneWidget);
              expect(
                tester.getBottomRight(dismiss).dy,
                lessThanOrEqualTo(tester.getTopLeft(activeCardGesture(tester)).dy),
              );
              await tester.tap(dismiss);
            }
            await capture('front');
            expect(find.text(s.readFullContent), findsNothing);
            final frontHeader = tester.getRect(find.byKey(const ValueKey('study-front-header')));
            final frontDock = _expectDock(tester, s);
            final credit = find.byType(CardCommunityCredit).hitTestable();
            expect(tester.getRect(credit).bottom, lessThanOrEqualTo(frontDock.top - 8));
            await tester.tap(find.byTooltip(s.cardMoreActions));
            await capture('more');
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            await capture('nav', region: find.byType(NavigationBar));
            final destinations = find.byType(NavigationDestination);
            for (var index = 0; index < MainDestination.values.length; index++) {
              final target = tester.getRect(destinations.at(index));
              expect(target.shortestSide, greaterThanOrEqualTo(48));
              if (index > 0) {
                final previous = tester.getRect(destinations.at(index - 1));
                expect(target.left - previous.right, greaterThanOrEqualTo(8));
              }
            }
            await tester.tap(find.byTooltip(s.flip));
            await capture('back');
            _expectBackChrome(tester, s, frontHeader, frontDock, scale);
            expect(find.byType(FeedHeader), findsNothing);
            await tester.tap(find.byTooltip(s.cardMoreActions));
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(ListTile, s.selectDeck));
            await capture('picker');
            final row = find.byKey(const ValueKey('deck-option-deck'));
            expect(find.descendant(of: row, matching: find.text(displayedDeckName)), findsOneWidget);
            expect(find.bySemanticsLabel(RegExp(RegExp.escape(deckName))), findsOneWidget);
            await tester.tap(find.byKey(const ValueKey('deck-picker-close')));
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(NavigationDestination, s.communityTitle));
            await capture('catalog');
            final tabs = find.byKey(const ValueKey('catalog-tabs'));
            final discoverTab = find.descendant(of: tabs, matching: find.widgetWithText(TextButton, s.catalogDiscover));
            final followingTab = find.descendant(
              of: tabs,
              matching: find.widgetWithText(TextButton, s.communityFollowing),
            );
            final discover = tester.getRect(discoverTab);
            final following = tester.getRect(followingTab);
            final searchField = find.byType(TextField);
            final searchRect = tester.getRect(searchField);
            final filters = find.byKey(const ValueKey('catalog-filters'));
            final allLanguagesChip = find.widgetWithText(FilterChip, s.catalogAllLanguages);
            final allLanguages = tester.getRect(allLanguagesChip);
            final chinese = tester.getRect(find.widgetWithText(FilterChip, s.localeZh));
            for (final target in [discover, following, searchRect, allLanguages, chinese]) {
              expect(target.shortestSide, greaterThanOrEqualTo(48));
            }
            expect(following.left - discover.right, greaterThanOrEqualTo(8));
            expect(searchRect.top - discover.bottom, greaterThanOrEqualTo(8));
            expect(allLanguages.top - searchRect.bottom, greaterThanOrEqualTo(8));
            expect(chinese.left - allLanguages.right, greaterThanOrEqualTo(8));
            final list = find.byKey(const PageStorageKey('community-catalog-list'));
            final results = find.descendant(of: list, matching: find.byType(Scrollable)).first;
            final firstDeck = find.byKey(const ValueKey('catalog-deck-containers'));
            final deckTarget = tester.getRect(find.descendant(of: firstDeck, matching: find.byType(InkWell)).first);
            final primaryButton = find.descendant(of: firstDeck, matching: find.byType(FilledButton));
            final primaryTarget = tester.getRect(primaryButton);
            for (final target in [discoverTab, followingTab, allLanguagesChip, primaryButton]) {
              expect(Focus.of(tester.element(target)).rect.shortestSide, greaterThanOrEqualTo(48));
            }
            expect(deckTarget.shortestSide, greaterThanOrEqualTo(48));
            expect(primaryTarget.shortestSide, greaterThanOrEqualTo(48));
            expect(primaryTarget.top - deckTarget.bottom, greaterThanOrEqualTo(8));
            expect(deckTarget.top - allLanguages.bottom, greaterThanOrEqualTo(8));
            await tester.tapAt(Offset(primaryTarget.center.dx, (primaryTarget.top + deckTarget.bottom) / 2));
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('community-deck-preview')), findsNothing);
            expect(find.byType(AlertDialog), findsNothing);
            if (width == 360 && scale == 1) {
              expect(searchRect.height, 48);
              double visualHeight(Finder control) =>
                  tester.getSize(find.descendant(of: control, matching: find.byType(Material)).first).height;
              expect(visualHeight(discoverTab), 40);
              expect(visualHeight(allLanguagesChip), inInclusiveRange(32, 34));
              expect(visualHeight(primaryButton), 40);
              final viewport = tester.getRect(results);
              for (final id in ['containers', 'maps', 'words', 'shell']) {
                final card = find.byKey(ValueKey('catalog-deck-$id'));
                expect(card.hitTestable(), findsOneWidget);
                final rect = tester.getRect(card);
                expect(rect.top, greaterThanOrEqualTo(viewport.top));
                expect(rect.bottom, lessThanOrEqualTo(viewport.bottom));
              }
            }
            for (final title in ['Map reading', '法语用法']) {
              await tester.ensureVisible(find.text(title));
              await tester.pumpAndSettle();
              for (final action in [s.catalogJoin, s.communityPreview]) {
                expect(find.bySemanticsLabel(s.catalogDeckAction(action, title)), findsOneWidget);
              }
              if (title == 'Map reading') {
                final mapsPreview = find.bySemanticsLabel(s.catalogDeckAction(s.communityPreview, title));
                final mapsHint = tester.getSemantics(mapsPreview).getSemanticsData().hint;
                expect(mapsHint, isNot(contains(s.catalogLearners(0))));
                expect(mapsHint, isNot(contains('geography')));
              }
            }
            expect(find.ancestor(of: filters, matching: find.byType(Scrollbar)), findsOneWidget);
            if (width == 360) {
              final position = tester.widget<SingleChildScrollView>(filters).controller!.position;
              expect(position.maxScrollExtent, greaterThan(0));
              final other = find.widgetWithText(FilterChip, s.catalogOtherLanguage);
              await tester.ensureVisible(other);
              await tester.pumpAndSettle();
              expect(other.hitTestable(), findsOneWidget);
              position.jumpTo(0);
            }
            final preview = find.text(displayedDeckName);
            tester.state<ScrollableState>(results).position.jumpTo(0);
            await tester.pumpAndSettle();
            await tester.tap(preview.hitTestable());
            await capture('catalog-detail');
            if (width == 360) {
              final sample = find.byKey(const ValueKey('deck-sample-pages'));
              final prompt = find.text('如何${examples.first.$1}？');
              expect(prompt.hitTestable(), findsOneWidget);
              expect(tester.getRect(prompt).bottom, lessThanOrEqualTo(tester.getRect(sample).bottom));
              final flip = find.byKey(const ValueKey('deck-sample-flip'));
              await tester.ensureVisible(flip);
              await tester.pumpAndSettle();
              final primary = find.widgetWithText(FilledButton, english ? s.catalogJoin : s.communityUpdateAction);
              final secondary = find.widgetWithText(OutlinedButton, s.previewViewAll(26));
              for (final target in [flip, primary, secondary]) {
                expect(target.hitTestable(), findsOneWidget);
                expect(tester.getRect(target).shortestSide, greaterThanOrEqualTo(48));
                expect(tester.getRect(target).bottom, lessThanOrEqualTo(776));
              }
              expect(tester.getRect(primary).top - tester.getRect(flip).bottom, greaterThanOrEqualTo(8));
              // 两个按钮并排，放不下时上下叠放；怎么摆都隔开 8。
              expect(tester.getRect(secondary).inflate(4).overlaps(tester.getRect(primary).inflate(3.9)), isFalse);
            }
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            if (!english) {
              final update = find.widgetWithText(FilledButton, '有新版本 · 更新');
              await tester.ensureVisible(update);
              await tester.pumpAndSettle();
              await tester.tap(update.hitTestable());
              await tester.pumpAndSettle();
              expect(find.byType(AlertDialog), findsOneWidget);
              expect(find.textContaining('会更新现有卡组并保留复习记录'), findsOneWidget);
              await capture('update-dialog');
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
            }
            await tester.enterText(find.byType(TextField), 'find');
            await tester.pump();
            final searchSemantics = tester.getSemantics(searchField).getSemanticsData();
            expect(searchSemantics.hint, s.catalogSearch);
            expect(searchSemantics.value, 'find');
            await tester.testTextInput.receiveAction(TextInputAction.search);
            await capture('catalog-search');
            final clear = tester.getRect(find.byTooltip(s.catalogClearSearch));
            expect(clear.shortestSide, greaterThanOrEqualTo(48));
            // 清除在搜索框里面，不再另占一列。
            expect(clear.right, lessThanOrEqualTo(tester.getRect(searchField).right));
            await tester.tap(find.byTooltip(s.catalogClearSearch));
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(NavigationDestination, s.navProfile));
            await tester.pumpAndSettle();
            await capture('profile');
            final libraryEntry = tester.getRect(find.widgetWithText(ListTile, s.libraryTitle));
            final contentEntry = tester.getRect(find.byKey(const ValueKey('content-entry')));
            // 同组的行首尾相接，由分隔线区分；每行至少 52，点按不会落到相邻的行。
            expect(libraryEntry.height, greaterThanOrEqualTo(52));
            expect(contentEntry.height, greaterThanOrEqualTo(52));
            expect(libraryEntry.overlaps(contentEntry), isFalse);
            expect(find.text(s.publicServer(s.appName)), findsOneWidget);
            expect(find.textContaining('https://example.com'), findsNothing);
            await tester.ensureVisible(find.text(s.settings));
            await tester.tap(find.text(s.settings).hitTestable());
            await tester.pumpAndSettle();
            if (width == 360) {
              final language = find.byKey(const ValueKey('interface-language'));
              await tester.ensureVisible(language);
              await tester.pumpAndSettle();
              await tester.tap(language.hitTestable());
              await capture('interface-language', golden: false);
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
              // 回到开头再截图，避免对比度采样落在屏幕边缘的半行文字上。
              await tester.drag(find.byType(Scrollable).last, const Offset(0, 4000));
              await tester.pumpAndSettle();
            }
            await capture('settings');
            await tester.ensureVisible(find.byKey(const ValueKey('manage-account')));
            await tester.pumpAndSettle();
            final manageAccount = tester.getRect(find.byKey(const ValueKey('manage-account')));
            final privacySettings = tester.getRect(find.byKey(const ValueKey('privacy-settings')));
            expect(manageAccount.shortestSide, greaterThanOrEqualTo(48));
            expect(privacySettings.shortestSide, greaterThanOrEqualTo(48));
            // 分组里的行相接，每行自己就有足够的触达高度。
            expect(privacySettings.top, greaterThanOrEqualTo(manageAccount.bottom));
            if (width == 360) {
              final textSize = find.byKey(const ValueKey('card-text-size'));
              await tester.ensureVisible(textSize);
              await tester.pumpAndSettle();
              await tester.tap(textSize.hitTestable());
              await capture('card-text-size');
              Rect? previous;
              for (final label in [s.cardTextSmaller, s.cardTextStandard, s.cardTextLarger]) {
                final target = tester.getRect(find.widgetWithText(ListTile, label).hitTestable());
                expect(target.shortestSide, greaterThanOrEqualTo(48));
                if (previous != null) expect(target.top, greaterThanOrEqualTo(previous.bottom));
                previous = target;
              }
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
            }
            expect(find.byKey(const ValueKey('diagnostic-consent')), findsNothing);
            expect(find.textContaining('https://example.com'), findsNothing);
            final settingsScroll = find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable));
            final advanced = find.byKey(const ValueKey('advanced-settings'));
            await tester.scrollUntilVisible(advanced, 144, scrollable: settingsScroll.first);
            await tester.pumpAndSettle();
            await tester.tap(advanced.hitTestable());
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('diagnostic-consent')), findsOneWidget);
            if (width == 360) await capture('advanced');
            final server = find.textContaining('https://example.com');
            await tester.ensureVisible(server);
            await tester.pumpAndSettle();
            expect(server.hitTestable(), findsOneWidget);
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(NavigationDestination, s.navStudy));
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('study-back-header')).hitTestable(), findsOneWidget);

            final scheme = buildMemoswishTheme(brightness: brightness).colorScheme;
            for (final surface in [scheme.surface, scheme.surfaceContainer, scheme.surfaceContainerLow]) {
              expect(contrastRatio(scheme.primary, surface), greaterThanOrEqualTo(4.5));
            }

            final height = width == 360 ? 800.0 : (width == 412 ? 915.0 : 1024.0);
            final cached = await _feed(
              tester,
              width: width,
              locale: Locale(locale),
              height: height,
              scale: scale,
              brightness: brightness,
              contrastFont: contrastFont,
              withCatalog: true,
              withSignedPreview: true,
              withCache: true,
              onLoading: (container) async {
                expect(find.text('front card77'), findsOneWidget);
                expect(find.byTooltip(s.flip).hitTestable(), findsOneWidget);
                expect(container.read(feedControllerProvider).emittedFeedback, 0);
                await capture('cached-first');
              },
            );
            final continued = cached.read(feedControllerProvider);
            expect(continued.items.first.card.id, 'card77');
            expect(find.text('front card77').hitTestable(), findsOneWidget);
            final previewIndex = continued.entries.indexWhere((entry) => entry is MixedCommunityPreview);
            expect(previewIndex, greaterThan(0));
            final viewport = tester.getRect(find.byType(PageView));
            for (var index = 0; index < previewIndex; index++) {
              await tester.flingFrom(
                Offset(viewport.left + 8, viewport.top + viewport.height * .9),
                Offset(0, -viewport.height * .8),
                1800,
              );
              await tester.pumpAndSettle();
            }
            expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
            if (width == 360 && scale == 2) {
              final prompt = find.text('How do we find the area?').hitTestable();
              final face = find.ancestor(of: prompt, matching: find.byType(SingleChildScrollView)).first;
              expect(tester.getRect(prompt).bottom, lessThanOrEqualTo(tester.getRect(face).bottom));
            }
            await capture('signed-preview');
            expect(cached.read(feedControllerProvider).currentIndex, previewIndex);
            expect(find.byType(CommunityPreviewCard), findsOneWidget);

            await _feed(
              tester,
              width: width,
              locale: Locale(locale),
              height: height,
              scale: scale,
              brightness: brightness,
              contrastFont: contrastFont,
              withGuest: true,
            );
            expect(find.byType(CommunityPreviewCard).hitTestable(), findsOneWidget);
            await capture('guest-preview');
          } finally {
            semantics.dispose();
          }
        });
      }
    }
  }
  for (final (language, width, height) in [
    ('en', 360.0, 800.0),
    ('en', 412.0, 915.0),
    ('en', 720.0, 1024.0),
    ('zh', 800.0, 360.0),
    ('en', 800.0, 360.0),
  ]) {
    final locale = Locale(language);
    final s = lookupAppLocalizations(locale);
    final landscape = width > height;
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        if (width == 360 && (brightness == Brightness.light ? scale == 1 : scale == 2)) continue;
        final name = '$language-${width.toInt()}x${height.toInt()}-${brightness.name}-${scale.toInt()}x';
        testWidgets('Study front and back geometry and accessibility $name', (tester) async {
          final semantics = tester.ensureSemantics();
          try {
            final contrastFont = ValueNotifier(false);
            addTearDown(contrastFont.dispose);
            await _feed(
              tester,
              width: width,
              height: height,
              scale: scale,
              brightness: brightness,
              locale: locale,
              contrastFont: contrastFont,
            );
            await _precacheStudyBrand(tester);
            Future<void> capture(String face) async {
              await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
              await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
              contrastFont.value = true;
              await tester.pumpAndSettle();
              await expectLater(tester, meetsGuideline(textContrastGuideline));
              contrastFont.value = false;
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              await _capture(tester, 'ux-study-$face-$name');
            }

            final frontHeader = find.byKey(const ValueKey('study-front-header'));
            final header = landscape ? null : tester.getRect(frontHeader);
            final dock = landscape ? null : _expectDock(tester, s);
            await capture('front');
            await tester.tap(find.byTooltip(s.flip));
            await tester.pumpAndSettle();
            if (landscape) {
              expect(find.byKey(const ValueKey('study-action-dock')), findsNothing);
              final back = tester.getRect(find.byKey(const ValueKey('command-examples')));
              final rail = tester.getRect(find.byType(CardActionBar).hitTestable());
              expect(rail.left - back.right, greaterThanOrEqualTo(8));
              expect(tester.getRect(find.byTooltip(s.flip)).shortestSide, greaterThanOrEqualTo(48));
            } else {
              _expectBackChrome(tester, s, header!, dock!, scale);
            }
            await capture('back');
          } finally {
            semantics.dispose();
          }
        });
      }
    }
  }

  for (final language in ['zh', 'en']) {
    for (final (width, height) in [(360.0, 800.0), (412.0, 915.0), (720.0, 1024.0), (800.0, 360.0)]) {
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 2.0]) {
          final landscape = width > height;
          final name = '$language-${width.toInt()}x${height.toInt()}-${brightness.name}-${scale.toInt()}x';
          testWidgets('Study community preview front and back $name', (tester) async {
            final locale = Locale(language);
            final s = lookupAppLocalizations(locale);
            final word = language == 'zh' ? '着' : 'fold';
            final source = AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first;
            final deckTitle = language == 'zh' ? 'Chinese HSK 1 · 10' : 'Paper folds';
            final preview = CommunityPreview.fromJson({
              ...source.toJson(),
              'card_index': 0,
              'snapshot': {
                ...source.snapshot.toJson(),
                'title': deckTitle,
                'cards': [
                  {
                    ...source.snapshot.cards.first.toJson(),
                    'front': [
                      {'type': 'text', 'text': word, 'title_lang': language},
                    ],
                  },
                ],
              },
            });
            final ownCard = LearnCard.fromJson({
              ..._card(true, command).toJson(),
              'front': {'title': word, 'title_lang': language},
            });
            final semantics = tester.ensureSemantics();
            final contrastFont = ValueNotifier(false);
            addTearDown(contrastFont.dispose);
            try {
              final container = await _feed(
                tester,
                width: width,
                height: height,
                scale: scale,
                locale: locale,
                brightness: brightness,
                withCatalog: true,
                studyPreview: preview,
                firstCard: ownCard,
                contrastFont: contrastFont,
              );
              await _precacheStudyBrand(tester);
              final header = find.byKey(const ValueKey('study-front-header')).hitTestable();
              final ownHeader = landscape ? null : tester.getRect(header);
              final ownDock = landscape ? null : _expectDock(tester, s);
              final viewport = tester.getRect(find.byType(PageView));
              await tester.flingFrom(
                Offset(viewport.left + 8, viewport.top + viewport.height * .8),
                Offset(0, -viewport.height * .65),
                1800,
              );
              await tester.pumpAndSettle();
              final previewCard = find.byType(CommunityPreviewCard).hitTestable();
              expect(previewCard, findsOneWidget);
              final prompt = find.descendant(of: previewCard, matching: find.text(word)).hitTestable();
              final provenance = find.text('${s.communityTitle} · $deckTitle');
              final byline = find.text(
                '${preview.snapshot.attribution.author.pseudonym} · CC BY-SA 4.0 · '
                '${s.communityVersion(preview.publicVersion)}',
              );
              final promptRect = tester.getRect(prompt);
              expect(tester.widget<Text>(provenance).maxLines, 1);
              expect(tester.getRect(provenance).bottom, lessThan(promptRect.top));
              expect(tester.getRect(byline).top, greaterThan(promptRect.bottom));
              expect(tester.widget<Text>(prompt).style!.fontSize, inInclusiveRange(48, 64));
              final speaker = tester.getRect(find.byTooltip(s.pronunciationSpeak(word)).hitTestable());
              expect(speaker.shortestSide, greaterThanOrEqualTo(48));
              expect(speaker.center.dy, closeTo(promptRect.center.dy, .1));
              final primary = find.byKey(const ValueKey('join-preview-deck')).hitTestable();
              expect(find.descendant(of: primary, matching: find.byIcon(Icons.add)), findsOneWidget);
              expect(find.byTooltip(s.communityFollow), findsNothing);
              if (landscape) {
                final front = find.ancestor(of: prompt, matching: find.byType(SingleChildScrollView)).first;
                expect(promptRect.bottom, lessThanOrEqualTo(tester.getRect(front).bottom));
                expect(find.byKey(const ValueKey('study-action-dock')), findsNothing);
                expect(tester.getSize(primary).shortestSide, greaterThanOrEqualTo(48));
              } else {
                final pillColor = Theme.of(tester.element(primary)).colorScheme.primary;
                final pill = tester.widget<DecoratedBox>(
                  find.descendant(of: primary, matching: find.byType(DecoratedBox)),
                );
                expect((pill.decoration as ShapeDecoration).color, pillColor);
                expect(tester.getRect(header), ownHeader);
                expect(_expectDock(tester, s, primary: s.communityJoin), ownDock);
                final zone = tester.getRect(find.byKey(const ValueKey('study-content-zone')).hitTestable());
                expect((promptRect.center.dy - zone.top) / zone.height, closeTo(.4, .08));
                // 署名到卡片内缘 12 dp；测得的范围另含 4 dp 外边距和 1 dp 边框。
                final face = tester.getRect(find.byKey(const ValueKey('study-front-card')).hitTestable());
                expect(face.bottom, lessThanOrEqualTo(zone.bottom));
                expect(face.bottom - 5 - tester.getRect(byline).bottom, closeTo(12, .01));
              }

              Future<void> capture(String face) async {
                await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
                await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
                contrastFont.value = true;
                await tester.pumpAndSettle();
                await expectLater(tester, meetsGuideline(textContrastGuideline));
                contrastFont.value = false;
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull);
                await _capture(tester, 'ux-study-preview-$face-$name');
              }

              await capture('front');
              if (width == 360 && brightness == Brightness.light) {
                final appearance = container.read(appearanceProvider.notifier);
                await appearance.setCardTextSize(CardTextSize.larger);
                await tester.pumpAndSettle();
                final style = tester.widget<Text>(prompt).style!;
                final scaler = MediaQuery.textScalerOf(tester.element(prompt));
                expect(scaler.scale(style.fontSize!), closeTo(style.fontSize! * (scale == 2 ? 2 : 1.15), .01));
                await appearance.setCardTextSize(CardTextSize.standard);
                await tester.pumpAndSettle();
              }
              await tester.tap(find.byTooltip(s.flip).hitTestable());
              await tester.pumpAndSettle();
              if (!landscape) {
                final backHeader = tester.getRect(find.byKey(const ValueKey('study-back-header')));
                expect(backHeader.top, ownHeader!.top);
                expect(backHeader.bottom, ownHeader.bottom);
                expect(_expectDock(tester, s, primary: s.communityJoin), ownDock);
              }
              await capture('back');
              final colophon = find.byKey(const ValueKey('study-back-colophon'));
              final scroll = find.descendant(
                of: find.byKey(const ValueKey('study-back')),
                matching: find.byType(Scrollable),
              );
              await tester.scrollUntilVisible(colophon, 100, scrollable: scroll);
              expect(find.descendant(of: colophon, matching: byline), findsOneWidget);

              await tester.tap(find.byTooltip(s.cardMoreActions).hitTestable());
              await tester.pumpAndSettle();
              expect(find.widgetWithText(ListTile, s.communityFollow), findsOneWidget);
              final report = find.widgetWithText(ListTile, s.cardReportAction);
              final menu = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable));
              await tester.scrollUntilVisible(report, 80, scrollable: menu);
              await Scrollable.ensureVisible(tester.element(report), alignment: .5);
              await tester.pumpAndSettle();
              expect(report.hitTestable(), findsOneWidget);
            } finally {
              semantics.dispose();
            }
          });
        }
      }
    }
  }

  for (final count in [3, 8, 20]) {
    testWidgets('Study back exposes every one of $count examples and the content after them', (tester) async {
      await _feed(tester, width: 360, scale: 1, brightness: Brightness.light, exampleCount: count);
      await tester.tap(find.byTooltip('翻转'));
      await tester.pumpAndSettle();

      final back = find.byKey(const ValueKey('command-examples'));
      final scroll = find.descendant(of: back, matching: find.byType(Scrollable));
      final viewport = tester.getRect(back);
      final rail = tester.getRect(find.byType(CardActionBar).hitTestable());
      expect(viewport.bottom, closeTo(rail.top, 0.01));
      expect(find.textContaining('个示例'), findsNothing);
      if (count == 20) {
        expect(find.byTooltip('复制：${_sampleCommand(count).trim()}'), findsNothing);
      }

      for (var index = 1; index <= count; index++) {
        final copy = find.byTooltip('复制：${_sampleCommand(index).trim()}');
        await tester.scrollUntilVisible(copy, 120, scrollable: scroll);
        await Scrollable.ensureVisible(tester.element(copy), alignment: 0.5);
        await tester.pumpAndSettle();
        final target = tester.getRect(copy);
        expect(target.shortestSide, greaterThanOrEqualTo(48));
        expect(target.right, lessThanOrEqualTo(viewport.right - 1));
        expect(target.overlaps(rail), isFalse);
        expect(viewport.inflate(0.01).contains(target.topLeft), isTrue);
        expect(viewport.inflate(0.01).contains(target.bottomRight), isTrue);
        for (final corner in [const Alignment(.95, .95), const Alignment(-.95, -.95)]) {
          expect(copy.hitTestable(at: corner), findsOneWidget);
        }
      }

      final copied = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final lastCopy = find.byTooltip('复制：${_sampleCommand(count).trim()}').hitTestable();
      await tester.tap(lastCopy);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(copied, [
        {'text': _sampleCommand(count)},
      ]);
      await tester.scrollUntilVisible(find.text(_sampleEnd), 100, scrollable: scroll);
      expect(find.text(_sampleEnd).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Tab and scroll keys reach a text-only Study back at 200%', (tester) async {
    final card = LearnCard.fromJson({
      ...testCard('card0').toJson(),
      'back': {
        'title': 'Keyboard reading',
        'blocks': [for (var index = 1; index <= 24; index++) TextBlock(text: 'Plain text paragraph $index.').toJson()],
      },
    });
    final container = await _feed(tester, width: 360, scale: 2, brightness: Brightness.light, firstCard: card);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    final back = find.byKey(const ValueKey('study-back')).hitTestable();
    final scroll = find.descendant(of: back, matching: find.byType(Scrollable));
    final position = tester.state<ScrollableState>(scroll).position;
    expect(position.maxScrollExtent, greaterThan(position.viewportDimension));
    expect(find.descendant(of: back, matching: find.byType(IconButton)), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.context?.widget.key, const ValueKey('study-back-focus'));
    expect(position.pixels, 0);
    for (final (key, direction) in [
      (LogicalKeyboardKey.pageDown, 1),
      (LogicalKeyboardKey.pageUp, -1),
      (LogicalKeyboardKey.arrowDown, 1),
      (LogicalKeyboardKey.arrowUp, -1),
    ]) {
      final before = position.pixels;
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect((position.pixels - before) * direction, greaterThan(0), reason: '$key at $before');
      expect(container.read(feedControllerProvider).currentIndex, 0);
    }

    final pager = tester.widget<PageView>(find.byType(PageView)).controller!;
    for (final (key, page) in [(LogicalKeyboardKey.arrowDown, 1), (LogicalKeyboardKey.arrowUp, 0)]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(pager.page, page);
      expect(container.read(feedControllerProvider).currentIndex, page);
    }
    expect(tester.takeException(), isNull);
  });

  for (final (orientation, width, height) in [('compact landscape', 568.0, 320.0), ('portrait', 360.0, 800.0)]) {
    testWidgets('the animated immersive flip preserves the front scroll offset in $orientation', (tester) async {
      const locale = Locale('en');
      final s = lookupAppLocalizations(locale);
      final card = LearnCard.fromJson({
        ...testCard('card0').toJson(),
        'front': {
          'title': 'Long front',
          'blocks': [
            for (var index = 1; index <= 36; index++) TextBlock(text: 'Plain text paragraph $index.').toJson(),
          ],
        },
      });
      await _feed(
        tester,
        width: width,
        height: height,
        scale: 1,
        brightness: Brightness.light,
        locale: locale,
        firstCard: card,
        disableAnimations: false,
      );

      final front = find.ancestor(of: find.text('Long front'), matching: find.byKey(const ValueKey(false)));
      ScrollPosition position() => tester.widget<SingleChildScrollView>(front).controller!.position;

      final before = position().maxScrollExtent;
      expect(before, greaterThan(0));
      position().jumpTo(before);
      await tester.pumpAndSettle();
      expect(position().pixels, before);

      final initialHeight = position().viewportDimension;
      final flip = find.byTooltip(s.flip);
      await tester.tap(flip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(position().viewportDimension, orientation == 'portrait' ? initialHeight : greaterThan(initialHeight));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('study-back')).hitTestable(), findsOneWidget);
      expect(front, findsNothing);

      await tester.tap(flip);
      await tester.pumpAndSettle();
      expect(position().viewportDimension, initialHeight);
      expect(position().pixels, closeTo(before, 0.01));
    });
  }

  testWidgets('keyboard alone opens the deck picker and Study menu actions from More', (tester) async {
    const locale = Locale('en');
    final s = lookupAppLocalizations(locale);
    await _feed(
      tester,
      width: 360,
      scale: 2,
      brightness: Brightness.light,
      locale: locale,
      firstCard: testCard('card0'),
      disableAnimations: false,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();

    final back = find.byKey(const ValueKey('study-back')).hitTestable();
    final deck = find.byKey(const ValueKey('deck-filter-button'));
    final menu = find.byKey(const ValueKey('feed-overflow'));
    expect(back, findsOneWidget);
    expect(deck, findsNothing);
    expect(menu, findsNothing);

    await _tabTo(tester, find.widgetWithText(TextButton, s.cardMore));
    await _tabTo(tester, find.widgetWithText(ListTile, s.selectDeck));
    expect(find.byKey(const ValueKey('deck-picker-close')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deck-picker-close')), findsNothing);

    await _tabTo(tester, find.widgetWithText(TextButton, s.cardMore));
    await _tabTo(tester, find.widgetWithText(ListTile, s.debugHud));
    expect(find.widgetWithText(ListTile, s.debugHud), findsNothing);
    expect(back, findsOneWidget);
  });

  testWidgets('the immersive back exposes the deck picker and Study menu to semantics and keyboard users', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const locale = Locale('en');
    final s = lookupAppLocalizations(locale);
    await _feed(
      tester,
      width: 360,
      height: 800,
      scale: 2,
      brightness: Brightness.light,
      locale: locale,
      firstCard: testCard('card0'),
    );
    await tester.tap(find.byTooltip(s.flip));
    await tester.pumpAndSettle();

    final deck = find.byKey(const ValueKey('deck-filter-button'));
    final menu = find.byKey(const ValueKey('feed-overflow'));
    expect(deck, findsNothing);
    expect(find.byTooltip(s.navigationMenu), findsNothing);

    void activate(Finder finder) => tester.binding.performSemanticsAction(
      ui.SemanticsActionEvent(
        viewId: tester.view.viewId,
        nodeId: tester.getSemantics(finder).id,
        type: ui.SemanticsAction.tap,
      ),
    );

    final more = find.bySemanticsLabel(s.cardMoreActions);
    expect(tester.getSemantics(more).getSemanticsData().hasAction(ui.SemanticsAction.tap), isTrue);
    activate(more);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(s.showStudyTopBar), findsNothing);
    final chooseDeck = find.bySemanticsLabel(s.selectDeck);
    final debug = find.bySemanticsLabel(s.debugHud);
    for (final action in [chooseDeck, debug]) {
      expect(tester.getSemantics(action).getSemanticsData().hasAction(ui.SemanticsAction.tap), isTrue);
    }
    activate(chooseDeck);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deck-picker-close')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-back')).hitTestable(), findsOneWidget);
    expect(deck, findsNothing);
    expect(menu, findsNothing);
    semantics.dispose();
  });

  for (final language in ['zh', 'en']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('Study progress and colophon stay with their regions, $language ${scale}x', (tester) async {
        final locale = Locale(language);
        final s = lookupAppLocalizations(locale);
        final semantics = tester.ensureSemantics();
        try {
          final container = await _feed(
            tester,
            width: 360,
            scale: scale,
            brightness: scale == 1 ? Brightness.light : Brightness.dark,
            locale: locale,
            exampleCount: 8,
          );
          final header = find.byKey(const ValueKey('study-front-header'));
          final frontHeader = tester.getRect(header);
          final dock = _expectDock(tester, s);
          final frontContent = tester.getRect(find.byKey(const ValueKey('study-content-zone')));
          expect(frontContent.top, frontHeader.bottom);
          expect(frontContent.bottom, dock.top);
          if (scale == 1) expect(frontContent.height, 576);
          await tester.tap(find.byTooltip(s.flip));
          await tester.pumpAndSettle();
          _expectBackChrome(tester, s, frontHeader, dock, scale);
          expect(header, findsNothing);

          final back = find.byKey(const ValueKey('command-examples'));
          final viewport = tester.getRect(back);
          final scroll = find.descendant(of: back, matching: find.byType(Scrollable));
          ScrollPosition position() => tester.state<ScrollableState>(scroll).position;
          final backHeader = find.byKey(const ValueKey('study-back-header'));
          final colophon = find.byKey(const ValueKey('study-back-colophon'));
          final hint = find.bySemanticsLabel(s.cardBackEndNext);
          expect(hint, findsNothing);
          expect(find.descendant(of: backHeader, matching: find.text(s.cardBackContextProgress(1, 8))), findsOneWidget);
          expect(find.byType(CardCommunityCredit).hitTestable(), findsNothing);
          final indicator = tester.widget<RawScrollbar>(find.ancestor(of: back, matching: find.byType(RawScrollbar)));
          expect(indicator.thumbVisibility, isNot(true));
          expect(indicator.trackVisibility, isNot(true));
          expect(indicator.interactive, isFalse);
          expect(indicator.thickness, 3);

          for (var index = 1; index <= 8; index++) {
            final copy = find.byTooltip(s.cardCopyExact(_sampleCommand(index).trim()));
            await tester.scrollUntilVisible(copy, 100, scrollable: scroll);
            await Scrollable.ensureVisible(tester.element(copy), alignment: 0.5);
            await tester.pumpAndSettle();
            final target = tester.getRect(copy);
            expect(target.overlaps(dock), isFalse);
            expect(target.bottom, lessThanOrEqualTo(viewport.bottom + 0.01));
            expect(copy.hitTestable(at: const Alignment(.95, .95)), findsOneWidget);
            if (index == 3) {
              final offset = position().pixels;
              await tester.tap(find.byTooltip(s.flip));
              await tester.pumpAndSettle();
              expect(tester.getRect(header), frontHeader);
              await tester.tap(find.byTooltip(s.flip));
              await tester.pumpAndSettle();
              expect(position().pixels, closeTo(offset, 0.01));
            }
          }
          await tester.scrollUntilVisible(find.text(_sampleEnd), 120, scrollable: scroll);
          position().jumpTo(position().maxScrollExtent);
          await tester.pumpAndSettle();
          expect(hint, findsOneWidget);
          final credit = find.descendant(of: colophon, matching: find.byType(CardCommunityCredit));
          final cue = find.descendant(of: colophon, matching: find.text(s.cardBackEndNext));
          expect(cue.hitTestable(), findsOneWidget);
          expect(tester.getRect(colophon).top - tester.getRect(find.text(_sampleEnd)).bottom, greaterThanOrEqualTo(16));
          expect(tester.getRect(cue).top - tester.getRect(credit).bottom, greaterThanOrEqualTo(8));
          if (scale == 1) {
            expect(
              find.descendant(of: backHeader, matching: find.text(s.cardBackContextProgress(8, 8))),
              findsOneWidget,
            );
          }
          await _capture(tester, 'ux-back-end-$language-${scale.toInt()}x');

          position().jumpTo(position().maxScrollExtent - 8);
          await tester.pumpAndSettle();
          expect(position().extentAfter, closeTo(8, 0.01));
          expect(hint, findsNothing);
          position().jumpTo(0);
          await tester.pumpAndSettle();
          expect(find.text(s.cardBackContextProgress(1, 8)).hitTestable(), findsOneWidget);
          await tester.dragFrom(Offset(8, viewport.center.dy), const Offset(0, -220));
          await tester.pumpAndSettle();
          expect(container.read(feedControllerProvider).currentIndex, 1);
          expect(tester.getRect(header).top, frontHeader.top);
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      });
    }
  }

  for (final (width, height, compact) in [(360.0, 320.0, false), (360.0, 380.0, false), (568.0, 120.0, true)]) {
    testWidgets('short 200% English Study back preserves reading space at ${width}x$height, compact=$compact', (
      tester,
    ) async {
      final card = _card(false, command, exampleCount: 4);
      await _pumpStudyPane(tester, card, width: width, height: height, compact: compact, scale: 2);
      final s = lookupAppLocalizations(const Locale('en'));
      final back = find.byKey(const ValueKey('command-examples'));
      final viewport = tester.getRect(back);
      expect(viewport.height, greaterThanOrEqualTo(compact ? 96 : height * .55));
      final scroll = find.descendant(of: back, matching: find.byType(Scrollable)).first;
      final position = tester.state<ScrollableState>(scroll).position;
      await tester.scrollUntilVisible(find.text(_sampleEnd), 60, scrollable: scroll);
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.descendant(of: back, matching: find.text(s.cardBackEndNext)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Study progress counts and advances through each rendered Markdown shell fence', (tester) async {
    final card = _card(false, command, exampleCount: 1);
    final markdown = [
      'An explanation.',
      '',
      '```bash',
      _sampleCommand(1).trim(),
      '```',
      '',
      '````text',
      '```sh',
      'This is literal text inside a non-shell fence.',
      '```',
      '````',
      '',
      '> ~~~sh',
      '> ${_sampleCommand(2).trim()}',
      '> ~~~',
      '',
      '```shell',
      _sampleCommand(3).trim(),
      '```',
    ].join('\n');
    final mixed = LearnCard.fromJson({
      ...card.toJson(),
      'back': {
        'title': card.back.title,
        'blocks': [
          TextBlock(text: markdown).toJson(),
          CodeBlock(language: 'shell', source: _sampleCommand(4)).toJson(),
          TextBlock(text: List.filled(60, _sampleEnd).join('\n\n')).toJson(),
        ],
      },
    });
    await _pumpStudyPane(tester, mixed, width: 360, height: 440);
    final back = find.byKey(const ValueKey('command-examples'));
    final s = lookupAppLocalizations(const Locale('en'));
    expect(find.text(s.cardBackContextProgress(1, 4)), findsOneWidget);
    final scroll = find.descendant(of: back, matching: find.byType(Scrollable)).first;
    final explanation = find.text('An explanation.', findRichText: true);
    final firstFence = find.byWidgetPredicate((widget) => widget is CodeBlockView && widget.block.language == 'bash');
    expect(tester.getTopLeft(firstFence).dy - tester.getBottomLeft(explanation).dy, 6);
    final nonShell = find.byWidgetPredicate((widget) => widget is CodeBlockView && widget.block.language == 'text');
    expect(tester.getTopLeft(nonShell).dy - tester.getBottomLeft(firstFence).dy, 16);
    expect(tester.widget<CodeBlockView>(nonShell).exampleStrip, isFalse);
    for (var index = 1; index <= 4; index++) {
      final copy = find.byTooltip(s.cardCopyExact(_sampleCommand(index).trim()));
      await tester.scrollUntilVisible(copy, 80, scrollable: scroll);
      final block = find.ancestor(of: copy, matching: find.byType(CodeBlockView));
      await Scrollable.ensureVisible(tester.element(block), alignment: 0);
      await tester.pumpAndSettle();
      expect(find.text(s.cardBackContextProgress(index, 4)), findsOneWidget);
      expect(tester.widget<CodeBlockView>(block).exampleStrip, isTrue);
    }
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('Study announces a mid-list stop and the end on one persistent node at ${scale}x', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await _pumpStudyPane(tester, _card(false, command, exampleCount: 12), width: 360, height: 560, scale: scale);
        final s = lookupAppLocalizations(const Locale('en'));
        final back = find.byKey(const ValueKey('command-examples'));
        final scroll = find.descendant(of: back, matching: find.byType(Scrollable)).first;
        final position = tester.state<ScrollableState>(scroll).position;
        final announcement = find.byKey(const ValueKey('study-back-announcement'));
        final id = tester.getSemantics(announcement).id;
        // 读屏按位置朗读，到底提示要排在答案后面。
        expect(tester.getTopLeft(announcement).dy, greaterThan(tester.getBottomLeft(back).dy - 2));
        String liveLabel() {
          final node = tester.getSemantics(announcement);
          expect(node.id, id);
          expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
          return node.label;
        }

        final start = liveLabel();
        final drag = position.drag(DragStartDetails(), () {});
        drag.update(DragUpdateDetails(globalPosition: Offset.zero, delta: const Offset(0, -410), primaryDelta: -410));
        await tester.pumpAndSettle();
        expect(position.isScrollingNotifier.value, isTrue);
        expect(liveLabel(), start);
        if (scale == 1) {
          final header = find.byKey(const ValueKey('study-back-header'));
          final counter = find.descendant(of: header, matching: find.textContaining('Examples · '));
          expect(tester.widget<Text>(counter).data, isNot(start));
          expect(tester.getSemantics(counter).getSemanticsData().flagsCollection.isLiveRegion, isFalse);
        } else {
          expect(find.byKey(const ValueKey('study-back-header')).hitTestable(), findsNothing);
        }
        drag.end(DragEndDetails(primaryVelocity: 0));
        await tester.pumpAndSettle();
        expect(position.extentAfter, greaterThan(0));
        final midpoint = liveLabel();
        expect(midpoint, matches(RegExp(r'^Examples · (?:[2-9]|1[01]) of 12$')));
        if (scale == 2) expect(find.bySemanticsLabel(midpoint), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(liveLabel(), midpoint);

        final endDrag = position.drag(DragStartDetails(), () {});
        endDrag.update(
          DragUpdateDetails(
            globalPosition: Offset.zero,
            delta: Offset(0, -position.extentAfter),
            primaryDelta: -position.extentAfter,
          ),
        );
        await tester.pumpAndSettle();
        expect(position.extentAfter, 0);
        expect(liveLabel(), midpoint);
        endDrag.end(DragEndDetails(primaryVelocity: 0));
        await tester.pumpAndSettle();
        expect(liveLabel(), s.cardBackEndNext);
        await tester.pump(const Duration(seconds: 2));
        expect(liveLabel(), s.cardBackEndNext);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('the Study back scrollbar paints during scrolling and fades after settle', (tester) async {
    await _pumpStudyPane(tester, _card(false, command, exampleCount: 12), width: 360, height: 560);
    final back = find.byKey(const ValueKey('command-examples'));
    final indicator = find.ancestor(of: back, matching: find.byType(RawScrollbar));
    final paint = find.descendant(
      of: indicator,
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.foregroundPainter is ScrollbarPainter,
      ),
    );
    void paintScrollbar(Canvas canvas) {
      tester.widget<CustomPaint>(paint).foregroundPainter!.paint(canvas, tester.getSize(paint));
    }

    final colors = Theme.of(tester.element(indicator)).colorScheme;
    final thumb = paints..rrect(color: colors.onSurfaceVariant.withValues(alpha: .4));
    expect(paintScrollbar, isNot(thumb));

    final gesture = await tester.startGesture(tester.getCenter(back));
    await gesture.moveBy(const Offset(0, -40));
    await gesture.moveBy(const Offset(0, -90));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(paintScrollbar, thumb);
    await tester.pump(const Duration(seconds: 2));
    expect(paintScrollbar, thumb);
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 800));
    expect(paintScrollbar, thumb);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(paintScrollbar, isNot(thumb));
    expect(paintScrollbar, isNot(paints..rrect()));
  });

  for (final (width, height) in [(800.0, 360.0), (568.0, 320.0)]) {
    for (final scale in [1.0, 2.0]) {
      final name = '${width.toInt()}x${height.toInt()}-${scale.toInt()}x';
      testWidgets('landscape command faces scroll and leave room to page $name', (tester) async {
        final extraArgs = width == 800 && scale == 1
            ? 'container-in-a-second-project container-in-a-third-project container-in-a-fourth-project '
            : '';
        final wrappedCommand =
            '`docker container rm --force --volumes container-with-long-service-name ${extraArgs}another-long-service-name`';
        final container = await _feed(
          tester,
          width: width,
          scale: scale,
          brightness: Brightness.light,
          frontCommand: wrappedCommand,
        );
        tester.view.physicalSize = Size(width * 2, height * 2);
        await tester.pumpAndSettle();
        await _precacheStudyBrand(tester);
        final face = activeCardGesture(tester);
        final front = find.descendant(of: face, matching: find.byType(Scrollable));
        final position = tester.state<ScrollableState>(front).position;
        final meaning = find.text('移除容器。');
        expect(position.maxScrollExtent, greaterThan(0));
        expect(position.physics.shouldAcceptUserOffset(position), isTrue);
        expect(
          tester.getRect(find.text('docker')).top,
          lessThan(tester.getRect(find.text('another-long-service-name')).top),
        );
        await _capture(tester, 'landscape-front-$name');

        final beforeScroll = container.read(feedControllerProvider);
        await tester.fling(front, const Offset(0, -160), 1200);
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(0));
        expect(meaning.hitTestable(), findsOneWidget);
        expect(tester.getRect(meaning).bottom, lessThanOrEqualTo(tester.getRect(front).bottom));
        expect(container.read(feedControllerProvider).currentIndex, 0);
        expect(container.read(feedControllerProvider).emittedFeedback, beforeScroll.emittedFeedback);
        await _capture(tester, 'landscape-front-scrolled-$name');

        final tags = find.text('#containers');
        position.jumpTo((position.maxScrollExtent - 8).clamp(0.0, position.maxScrollExtent));
        await tester.pumpAndSettle();
        await tester.drag(front, const Offset(0, -120));
        await tester.pumpAndSettle();
        expect(position.pixels, position.maxScrollExtent);
        expect(container.read(feedControllerProvider).currentIndex, 0);
        expect(tester.getRect(tags).bottom, lessThanOrEqualTo(tester.getRect(front).bottom));
        await tester.ensureVisible(meaning);
        await tester.pumpAndSettle();
        await tester.tap(meaning);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        final back = find.byKey(const ValueKey('command-examples'));
        final examplesScroll = find.descendant(of: back, matching: find.byType(Scrollable)).first;
        expect(back, findsOneWidget);
        expect(find.byType(FeedHeader), findsNothing);
        expect(tester.getTopLeft(back).dy, inInclusiveRange(24, 32));
        expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
        await _capture(tester, 'landscape-back-$name');
        final cue = find.text('已到底 · 上滑下一张');
        await tester.scrollUntilVisible(cue, 100, scrollable: examplesScroll);
        final backPosition = tester.state<ScrollableState>(examplesScroll).position;
        backPosition.jumpTo(backPosition.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(cue.hitTestable(), findsOneWidget);
        expect(tester.getRect(cue).bottom, lessThanOrEqualTo(tester.getRect(back).bottom));
        expect(container.read(feedControllerProvider).currentIndex, 0);
        expect(container.read(feedControllerProvider).emittedFeedback, beforeScroll.emittedFeedback);

        final gutter = tester.getRect(face).centerLeft + const Offset(8, 0);
        await tester.tapAt(gutter);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(back, findsNothing);
        expect(find.text('docker'), findsOneWidget);
        final viewport = find.byKey(const ValueKey('tiktok-viewport'));
        await tester.dragFrom(gutter, Offset(0, -tester.getSize(viewport).height * .8));
        await tester.pumpAndSettle();
        expect(container.read(feedControllerProvider).currentIndex, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final withInsets in [true, false]) {
    final insets = withInsets ? 'with safe insets' : 'without safe insets';
    testWidgets('community update leaves a full landscape example and Copy target at 200% $insets', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await _feed(tester, width: 568, scale: 2, brightness: Brightness.light, withCatalog: true, withUpdate: true);
        final update = find.byKey(const ValueKey('community-source-update'));
        expect(update.hitTestable(), findsOneWidget);
        tester.view.physicalSize = const Size(568 * 2, 320 * 2);
        if (!withInsets) tester.view.padding = const FakeViewPadding();
        await tester.pumpAndSettle();
        await _precacheStudyBrand(tester);

        void expectContained(Finder child, Finder viewport) {
          final target = tester.getRect(child);
          final bounds = tester.getRect(viewport).inflate(0.01);
          expect(
            bounds.contains(target.topLeft) && bounds.contains(target.bottomRight),
            isTrue,
            reason: '$target must fit within $bounds',
          );
        }

        final face = activeCardGesture(tester);
        final front = find.descendant(of: face, matching: find.byType(Scrollable));
        final meaning = find.text('移除容器。');
        await tester.ensureVisible(meaning);
        await tester.pumpAndSettle();
        expectContained(meaning, front);
        if (withInsets) await _capture(tester, 'landscape-update-front-568x320-2x');

        await tester.tap(find.byTooltip('翻转').hitTestable());
        await tester.pumpAndSettle();
        final back = find.byKey(const ValueKey('command-examples'));
        final scroll = find.descendant(of: back, matching: find.byType(Scrollable));
        final example = find.byWidgetPredicate(
          (widget) => widget is CommandExampleRow && widget.block.source == examples.first.$2,
        );
        await tester.scrollUntilVisible(example, 40, scrollable: scroll);
        await tester.pumpAndSettle();
        expectContained(example, back);
        final copy = find.descendant(of: example, matching: find.byType(IconButton));
        expect(copy.hitTestable(), findsOneWidget);
        expect(tester.getSize(copy).shortestSide, greaterThanOrEqualTo(48));
        expectContained(copy, back);
        if (withInsets) await _capture(tester, 'landscape-update-back-568x320-2x');

        final updateMenu = find.byTooltip('有新版本：$shortDeckName');
        expect(updateMenu, findsNothing);
        await tester.tap(find.byTooltip('更多操作'));
        await tester.pumpAndSettle();
        final showTopBar = find.text(lookupAppLocalizations(const Locale('zh')).showStudyTopBar);
        await tester.scrollUntilVisible(
          showTopBar,
          80,
          scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(showTopBar);
        await tester.pumpAndSettle();
        expect(updateMenu.hitTestable(), findsOneWidget);
        expect(tester.getSemantics(updateMenu).getSemanticsData().tooltip, '有新版本：$shortDeckName');
        final credit = find.byTooltip('社区作品署名：Memoswish · CC BY-SA 4.0 · 版本 1');
        expect(credit.hitTestable(), findsOneWidget);
        expect(tester.getSemantics(credit).getSemanticsData().tooltip, contains('Memoswish'));
        expect(tester.getSize(credit).shortestSide, greaterThanOrEqualTo(48));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        await tester.tap(credit);
        await tester.pumpAndSettle();
        expect(find.text('社区作品署名'), findsOneWidget);
        expect(find.text('Contributors'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.getSize(updateMenu).shortestSide, greaterThanOrEqualTo(48));
        await tester.tap(updateMenu);
        await tester.pumpAndSettle();
        await tester.tap(update.hitTestable());
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(updateMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('dismiss-community-update')).hitTestable());
        await tester.pumpAndSettle();
        expect(updateMenu, findsNothing);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('a short landscape command keeps its meaning and a fitting face passes swipes to Study', (tester) async {
    final container = await _feed(tester, width: 568, height: 320, scale: 1, brightness: Brightness.light);
    final face = activeCardGesture(tester);
    final front = find.descendant(of: face, matching: find.byType(Scrollable));
    final position = tester.state<ScrollableState>(front).position;
    final meaning = find.text('移除容器。');
    if (position.maxScrollExtent > 0) {
      await tester.drag(front, const Offset(0, -70));
      await tester.pumpAndSettle();
    }
    expect(meaning.hitTestable(), findsOneWidget);
    expect(tester.getRect(meaning).bottom, lessThanOrEqualTo(tester.getRect(front).bottom));

    tester.view.physicalSize = const Size(568 * 2, 800 * 2);
    await tester.pumpAndSettle();
    expect(position.maxScrollExtent, 0);
    expect(position.physics.shouldAcceptUserOffset(position), isFalse);
    await tester.flingFrom(tester.getCenter(front), const Offset(0, -470), 1400);
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).currentIndex, 1);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      final suffix = '${brightness.name}-${scale.toInt()}x';
      for (final width in [360.0, 720.0]) {
        testWidgets('fixed header and command card ${width.toInt()} $suffix', (tester) async {
          final c = await _feed(tester, width: width, scale: scale, brightness: brightness);
          await _capture(tester, 'header-${width.toInt()}-$suffix', header: true);
          expect(find.byKey(const ValueKey('feed-overflow')).hitTestable(), findsOneWidget);
          if (width == 720) return;
          if (scale == 1) {
            expect(find.text(command), findsOneWidget);
            expect(tester.getTopLeft(find.text('#linux')).dy, tester.getTopLeft(find.text('#containers')).dy);
          }
          await _capture(tester, 'command-front-$suffix');
          await tester.tap(find.byTooltip('翻转'));
          await tester.pumpAndSettle();
          await _capture(tester, 'command-back-$suffix');
          final list = find.byKey(const ValueKey('command-examples'));
          final scrollable = find.descendant(of: list, matching: find.byType(Scrollable)).first;
          final previousFeedback = c.read(feedControllerProvider).emittedFeedback;
          if (scale == 1) {
            final rows = find.byType(CommandExampleRow);
            expect(tester.getRect(rows.at(2)).bottom, lessThanOrEqualTo(tester.getRect(list).bottom));
          }
          await tester.scrollUntilVisible(find.text('最后一个例子'), 180, scrollable: scrollable);
          await tester.pumpAndSettle();
          final position = tester.state<ScrollableState>(scrollable).position;
          final overflows = position.maxScrollExtent > 0;
          expect(position.physics.shouldAcceptUserOffset(position), overflows);
          if (overflows) {
            position.jumpTo(0);
            await tester.pumpAndSettle();
            await tester.fling(list, const Offset(0, -350), 1200);
            await tester.pumpAndSettle();
          }
          final state = c.read(feedControllerProvider);
          expect(state.currentIndex, 0);
          expect(state.emittedFeedback, previousFeedback);
          await tester.tap(find.byTooltip('更多操作'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(ListTile, '阅读完整内容').hitTestable());
          await tester.pump(const Duration(milliseconds: 350));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('reader-scroll')), findsOneWidget);
          await _capture(tester, 'reader-$suffix');
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.text('最后一个例子'), 120, scrollable: scrollable);
          position.jumpTo(position.maxScrollExtent);
          await tester.pumpAndSettle();
          await tester.fling(list, const Offset(0, -460), 1500);
          await tester.pumpAndSettle();
          expect(c.read(feedControllerProvider).currentIndex, 1);
          expect(tester.takeException(), isNull);
        });
      }
      testWidgets('vocabulary front $suffix', (tester) async {
        await _feed(tester, width: 360, scale: scale, brightness: brightness, vocabulary: true);
        await _capture(tester, 'vocabulary-$suffix');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
