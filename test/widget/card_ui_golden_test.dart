import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/brand_mark.dart';
import 'package:memoswish/presentation/content/content_screen.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/command_examples.dart';
import 'package:memoswish/presentation/feed/widgets/feed_header.dart';
import 'package:memoswish/presentation/feed/widgets/stats_starred_sheet.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/library/library_screen.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

const deckName = 'Linux 命令 · 容器与镜像 (Containers and images)';
const command = 'docker container rm';
const examples = [
  ('移除容器', 'docker container rm <容器1 容器2 ...>'),
  ('显示帮助', 'docker container rm --help'),
  ('移除容器以及其文件卷', 'docker container rm -v <容器>'),
  ('强制移除容器', 'docker container rm -f <容器1 容器2 ...>'),
];

LearnCard _card(bool vocabulary) => LearnCard.fromJson({
  ...testCard('card0').toJson(),
  'front': vocabulary ? {'title': 'serendipity', 'subtitle': '不期而遇的美好。'} : {'title': command, 'subtitle': '移除容器。'},
  'tags': vocabulary ? ['词汇'] : ['linux', 'containers'],
  if (!vocabulary)
    'attributes': {
      'community_origin': {'public_deck_id': 'public', 'public_version': 1},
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
}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(width * 2, height * 2);
  tester.view.padding = const FakeViewPadding(top: 48, bottom: 48);
  addTearDown(tester.view.reset);
  final clock = FakeClock();
  final page = testPage(3);
  final repo = FakeFeedRepository(
    [
      FeedPage.fromJson({
        ...page.toJson(),
        'items': [
          for (final (i, item) in page.items.indexed)
            {...item.toJson(), if (i == 0) 'card': _card(vocabulary).toJson()},
        ],
      }),
    ],
    decks: [
      for (var i = 0; i < 10; i++)
        Deck(
          id: i == 0 ? 'deck' : 'other$i',
          title: i == 0 ? deckName : '卡组 $i',
          language: 'zh',
          cardCount: 3,
          createdAt: DateTime.utc(2026),
        ),
    ],
  );
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      appearanceStoreProvider.overrideWithValue(testAppearanceStore(preferences)),
      sessionStoreProvider.overrideWithValue(
        MemorySessionStore(
          session: Session(
            mode: ConnectionMode.selfHosted,
            baseUrl: 'https://example.com',
            serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
          ),
        ),
      ),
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
      child: MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: theme.copyWith(textTheme: theme.textTheme.apply(fontFamily: 'Card Golden SC')),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
          child: RepaintBoundary(
            key: const ValueKey('capture'),
            child: ColoredBox(color: theme.colorScheme.surface, child: child!),
          ),
        ),
        home: const FeedScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('deck-filter-button')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'images');
  await tester.pumpAndSettle();
  expect(find.text('卡组 1'), findsNothing);
  expect(find.text(deckName), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('deck-option-deck')));
  await tester.pumpAndSettle();
  expect(
    container.read(feedControllerProvider).items,
    isNotEmpty,
    reason: container.read(feedControllerProvider).error.toString(),
  );
  return container;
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
    final library = find.byTooltip('资料库');
    final stats = find.byKey(const ValueKey('stats-starred-button'));
    final menu = find.byKey(const ValueKey('feed-overflow'));
    final targets = [deck, library, stats, menu];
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
    await activate(library);
    await close(find.byType(LibraryScreen));
    await activate(stats);
    await close(find.byType(StatsAndStarredSheet));
    await activate(menu);
    await activate(find.text('设置').hitTestable());
    await close(find.byType(SettingsScreen));
    await activate(menu);
    await activate(find.byKey(const ValueKey('content-entry')).hitTestable());
    await close(find.byType(ContentScreen));
    await activate(menu);
    await activate(find.byKey(const ValueKey('debug-hud-button')).hitTestable());
    expect(container.read(settingsProvider).showDebugHud, isTrue);
    await activate(menu);
    await activate(find.text('界面语言').hitTestable());
    expect(container.read(settingsProvider).locale, 'en');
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
          final previousFeedback = c.read(feedControllerProvider).emittedFeedback;
          if (scale == 1) {
            final rows = find.byType(CommandExampleRow);
            expect(tester.getRect(rows.at(2)).bottom, lessThanOrEqualTo(tester.getRect(list).bottom));
          }
          await tester.scrollUntilVisible(
            find.text('最后一个例子'),
            180,
            scrollable: find.descendant(of: list, matching: find.byType(Scrollable)).first,
          );
          await tester.fling(list, const Offset(0, -350), 1200);
          await tester.pumpAndSettle();
          final state = c.read(feedControllerProvider);
          expect(state.currentIndex, 0);
          expect(state.emittedFeedback, previousFeedback);
          await tester.tap(find.text('阅读完整内容'));
          await tester.pumpAndSettle();
          await _capture(tester, 'reader-$suffix');
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          await tester.flingFrom(tester.getCenter(find.text('用法示例')), const Offset(0, -460), 1500);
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
