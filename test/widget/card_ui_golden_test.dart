import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/brand_mark.dart';
import 'package:memoswish/presentation/community/community_providers.dart';
import 'package:memoswish/presentation/community/guest_feed.dart';
import 'package:memoswish/presentation/community/preview_card.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/content/content_screen.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/command_examples.dart';
import 'package:memoswish/presentation/feed/widgets/feed_header.dart';
import 'package:memoswish/presentation/feed/widgets/stats_starred_sheet.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/library/library_screen.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/card_finders.dart';
import '../support/fakes.dart';
import '../support/session_fakes.dart';

class _Catalog extends Fake implements CommunityRepository {
  _Catalog({this.withUpdate = false});
  final bool withUpdate;
  @override
  Future<AccountFeedPreferences> preferences() async => const AccountFeedPreferences(onlyOwnKnowledge: false);

  @override
  Future<AnonymousCommunityFeed> anonymousFeed({String? cursor}) async =>
      AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json'));

  @override
  Future<PublicCatalogPage> catalog(PublicCatalogQuery query) async => PublicCatalogPage(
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
    ],
  );

  @override
  Future<CommunityForkReceipt?> currentFork(String id, {String? deckId}) async => withUpdate && id == 'containers'
      ? CommunityForkReceipt(publicDeckId: id, publicVersion: 1, deckId: testCard('card0').deckId)
      : null;

  @override
  Future<PublicDeckDetail> detail(String id) async =>
      PublicDeckDetail.fromJson({...loadFixture('public-deck-detail.json'), 'added_by_count': 0});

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
const deckName = 'Linux 命令 · 容器与镜像 (Containers and images)';
const command = 'docker container rm';
const examples = [
  ('移除容器', 'docker container rm <容器1 容器2 ...>'),
  ('显示帮助', 'docker container rm --help'),
  ('移除容器以及其文件卷', 'docker container rm -v <容器>'),
  ('强制移除容器', 'docker container rm -f <容器1 容器2 ...>'),
];

LearnCard _card(bool vocabulary, String frontCommand) => LearnCard.fromJson({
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
              ...examples,
              ...examples,
              ('最后一个例子', 'docker container rm sample'),
            ].indexed) ...[
              if (i != 0) {'type': 'text', 'text': example.$1},
              {'type': 'code', 'language': 'shell', 'source': example.$2},
            ],
          ],
        },
});

Future<ProviderContainer> _feed(
  WidgetTester tester, {
  required double width,
  required double scale,
  required Brightness brightness,
  double height = 800,
  bool vocabulary = false,
  String frontCommand = command,
  bool withCatalog = false,
  bool withUpdate = false,
  bool withGuest = false,
  bool withSignedPreview = false,
  bool withCache = false,
  Future<void> Function(ProviderContainer)? onLoading,
  ValueNotifier<bool>? contrastFont,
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
        {...item.toJson(), if (i == 0) 'card': _card(vocabulary, frontCommand).toJson()},
    ],
  });
  final repo = _StartupFeed(
    [
      if (withSignedPreview)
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
  final session = withCatalog
      ? Session(
          mode: signedIn.mode,
          baseUrl: 'https://example.com',
          serverInfo: signedIn.serverInfo,
          accountCredentials: signedIn.accountCredentials,
          workspaceCredentials: signedIn.workspaceCredentials,
        )
      : Session(
          mode: ConnectionMode.selfHosted,
          baseUrl: 'https://example.com',
          serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
        );
  final sessionStore = MemorySessionStore(session: session);
  if (withCache) {
    final cached = testPage(1, firstSlot: 77);
    await sessionStore.saveCachedFeedPage(cached, scope: AccountScope.fromSession(session), acquiredAt: clock.nowUtc());
  }
  final container = ProviderContainer(
    overrides: [
      studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
      if (withCatalog) ...[
        communityVisibleProvider.overrideWithValue(true),
        // 截图固定原地更新样式，角色权限由社区组件测试覆盖。
        if (withUpdate) communityForkUpdatesProvider.overrideWithValue(true),
        communityRepositoryProvider.overrideWithValue(_Catalog(withUpdate: withUpdate)),
      ],
      sharedPreferencesProvider.overrideWithValue(preferences),
      appearanceStoreProvider.overrideWithValue(testAppearanceStore(preferences)),
      if (withGuest || withCatalog) publicServerUrlProvider.overrideWithValue('https://example.com'),
      if (withGuest) guestRepositoryProvider.overrideWithValue(_Catalog()),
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
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: useSolidGlyphs ? 'Ahem' : 'Card Golden SC'),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: RepaintBoundary(
              key: const ValueKey('capture'),
              child: ColoredBox(color: theme.colorScheme.surface, child: child!),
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
  if (withGuest || withSignedPreview) return container;
  await tester.tap(find.byKey(const ValueKey('deck-filter-button')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'images');
  await tester.pumpAndSettle();
  expect(find.text('卡组 1'), findsNothing);
  expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(shortDeckName)), findsOneWidget);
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

void main() {
  setUpAll(() async {
    for (final (family, name) in [('Card Golden SC', 'sans'), ('monospace', 'mono')]) {
      final loader = FontLoader(family)
        ..addFont(File('test/support/fonts/$name.otf').readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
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
    await activate(find.text('资料库').hitTestable());
    await close(find.byType(LibraryScreen));
    await activate(find.widgetWithText(NavigationDestination, '学习'));
    await activate(stats);
    await close(find.byType(StatsAndStarredSheet));
    await activate(profile);
    await tester.ensureVisible(find.text('设置'));
    await activate(find.text('设置').hitTestable());
    await close(find.byType(SettingsScreen));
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
    final language = find.text('界面语言');
    await tester.scrollUntilVisible(language, 160);
    await activate(language.hitTestable());
    expect(container.read(settingsProvider).locale, 'en');
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 412.0, 720.0]) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        final name = '${width.toInt()}-${brightness.name}-${scale.toInt()}x';
        testWidgets('UX golden and accessibility matrix $name', (tester) async {
          final semantics = tester.ensureSemantics();
          final contrastFont = ValueNotifier(false);
          addTearDown(contrastFont.dispose);
          try {
            Future<void> capture(String scene, {Finder? region}) async {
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
              height: switch (width) {
                360 => 800,
                412 => 915,
                _ => 1024,
              },
              scale: scale,
              brightness: brightness,
              withCatalog: true,
              withUpdate: true,
              contrastFont: contrastFont,
              onLoading: (container) async {
                expect(container.read(feedControllerProvider).entries, isEmpty);
                await capture('loading');
              },
            );

            await _precacheStudyBrand(tester);
            await capture('banner');
            final dismiss = find.byTooltip('关闭版本提醒');
            final bannerButton = find.bySemanticsLabel('更新：$shortDeckName');
            expect(dismiss.hitTestable(), findsOneWidget);
            expect(bannerButton, findsOneWidget);
            final face = activeCardGesture(tester);
            expect(tester.getBottomRight(dismiss).dy, lessThanOrEqualTo(tester.getTopLeft(face).dy));
            await tester.tap(dismiss);
            await capture('front');
            expect(find.text('阅读完整内容'), findsNothing);
            final flip = tester.getRect(find.byTooltip('翻转'));
            final save = tester.getRect(find.byTooltip('重点'));
            final more = tester.getRect(find.byTooltip('更多操作'));
            for (final target in [flip, save, more]) {
              expect(target.shortestSide, greaterThanOrEqualTo(48));
              expect(
                target.center.dy,
                greaterThan(tester.view.physicalSize.height / tester.view.devicePixelRatio * (scale == 1 ? 2 / 3 : .6)),
              );
            }
            expect(save.top - flip.bottom, greaterThanOrEqualTo(8));
            expect(more.top - save.bottom, greaterThanOrEqualTo(8));
            await tester.tap(find.byTooltip('更多操作'));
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
            await tester.tap(find.byTooltip('翻转'));
            await capture('back');
            final exampleViewport = tester.getRect(find.byKey(const ValueKey('command-examples')));
            expect(exampleViewport.right, greaterThan(flip.left));
            expect(exampleViewport.bottom, lessThanOrEqualTo(flip.top));
            await tester.tap(find.byKey(const ValueKey('deck-filter-button')));
            await capture('picker');
            final row = find.byKey(const ValueKey('deck-option-deck'));
            expect(find.descendant(of: row, matching: find.text(shortDeckName)), findsOneWidget);
            expect(find.bySemanticsLabel(RegExp(RegExp.escape(deckName))), findsOneWidget);
            await tester.tap(find.byTooltip('关闭卡组选择'));
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(NavigationDestination, '社区'));
            await capture('catalog');
            if (width == 360 && scale == 1) {
              expect(find.byTooltip('预览卡组：法语用法').hitTestable(), findsOneWidget);
            }
            for (final title in ['Map reading', '法语用法']) {
              await tester.ensureVisible(find.byTooltip('预览卡组：$title'));
              await tester.pumpAndSettle();
              for (final action in ['加入学习', '预览卡组']) {
                expect(find.bySemanticsLabel('$action：$title'), findsOneWidget);
              }
            }
            final preview = find.byTooltip('预览卡组：Map reading');
            await tester.ensureVisible(preview);
            await tester.tap(preview.hitTestable());
            await capture('catalog-detail');
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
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
            await tester.tap(find.widgetWithText(NavigationDestination, '我的'));
            await tester.pumpAndSettle();
            await capture('profile');
            expect(find.textContaining('公共服务器'), findsOneWidget);
            expect(find.textContaining('https://example.com'), findsNothing);
            await tester.ensureVisible(find.text('设置'));
            await tester.tap(find.text('设置').hitTestable());
            await capture('settings');
            final url = find.textContaining('https://example.com');
            final settingsScroll = find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable));
            await tester.scrollUntilVisible(url, 180, scrollable: settingsScroll.first);
            expect(url.hitTestable(), findsOneWidget);
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(NavigationDestination, '学习'));
            await tester.pumpAndSettle();
            expect(find.text('用法示例').hitTestable(), findsOneWidget);

            final scheme = buildMemoswishTheme(brightness: brightness).colorScheme;
            for (final surface in [scheme.surface, scheme.surfaceContainer, scheme.surfaceContainerLow]) {
              expect(contrastRatio(scheme.primary, surface), greaterThanOrEqualTo(4.5));
            }

            final height = width == 360 ? 800.0 : (width == 412 ? 915.0 : 1024.0);
            final cached = await _feed(
              tester,
              width: width,
              height: height,
              scale: scale,
              brightness: brightness,
              contrastFont: contrastFont,
              withCatalog: true,
              withSignedPreview: true,
              withCache: true,
              onLoading: (container) async {
                expect(find.text('front card77'), findsOneWidget);
                expect(find.byTooltip('翻转').hitTestable(), findsOneWidget);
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
        await tester.drag(front, const Offset(0, -120));
        await tester.pumpAndSettle();
        expect(position.pixels, position.maxScrollExtent);
        expect(tester.getRect(tags).bottom, lessThanOrEqualTo(tester.getRect(front).bottom));
        await tester.ensureVisible(meaning);
        await tester.pumpAndSettle();
        await tester.tap(meaning);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        final back = find.byKey(const ValueKey('command-examples'));
        final examplesScroll = find.descendant(of: back, matching: find.byType(Scrollable)).first;
        expect(back, findsOneWidget);
        expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
        await _capture(tester, 'landscape-back-$name');
        final cue = find.widgetWithText(TextButton, '还有 6 个示例');
        await tester.scrollUntilVisible(cue, 100, scrollable: examplesScroll);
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
          await tester.scrollUntilVisible(find.text('还有 6 个示例'), 180, scrollable: scrollable);
          await tester.pumpAndSettle();
          final position = tester.state<ScrollableState>(scrollable).position;
          final overflows = position.maxScrollExtent > 0;
          expect(position.physics.shouldAcceptUserOffset(position), overflows);
          if (overflows) {
            await tester.fling(list, const Offset(0, -350), 1200);
            await tester.pumpAndSettle();
          }
          final state = c.read(feedControllerProvider);
          expect(state.currentIndex, 0);
          expect(state.emittedFeedback, previousFeedback);
          final cue = find.widgetWithText(TextButton, '还有 6 个示例');
          await tester.ensureVisible(cue);
          await tester.pumpAndSettle();
          await tester.tap(cue.hitTestable());
          await tester.pump(const Duration(milliseconds: 350));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('reader-scroll')), findsOneWidget);
          await _capture(tester, 'reader-$suffix');
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          final swipeStart = overflows ? find.text('用法示例') : list;
          await tester.flingFrom(tester.getCenter(swipeStart), const Offset(0, -460), 1500);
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
