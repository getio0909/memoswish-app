import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/paper.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/theme.dart';

import '../support/fakes.dart';

/// 真实卡片的样子：双语标签、喇叭、只有摘要的社区署名。
final _card = LearnCard(
  id: 'the',
  deckId: 'words',
  revision: 1,
  language: 'en-US',
  front: const CardFace(title: 'the', titleLang: 'en-US', subtitle: '冠词'),
  back: const CardFace(title: '这；那'),
  tags: const ['英语', 'english', '高频', 'words'],
  attributes: {
    'community_attribution': 'a' * 64,
    'community_origin': const CommunityFork(publicDeckId: 'public', publicVersion: 1).toJson(),
  },
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  const accessibility = MethodChannel('com.memoswish.app/pronunciation-accessibility');

  Future<void> open(WidgetTester tester, {String language = 'zh', double scale = 1, bool saved = false}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(392, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionStoreProvider.overrideWithValue(MemorySessionStore())],
        child: MaterialApp(
          locale: Locale(language),
          theme: buildMemoswishTheme(brightness: Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: LearnCardView(
              item: FeedItem(card: _card, slot: 0, reason: FeedReason.due),
              hasNextPage: true,
              isActive: true,
              isFavorite: saved,
              muted: false,
              buffering: false,
              pronunciationVisit: 1,
              pronunciationActive: true,
              onDoubleTap: () {},
              onFlip: (_) {},
              onLongPress: null,
              onToggleMute: () {},
              onReplay: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      accessibility,
      (_) async => null,
    );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(accessibility, null);
  });

  final speaker = find.byIcon(Icons.volume_up_outlined).hitTestable();
  // 文字离卡片边缘 16；图标自己的留白再有 3。
  const text = 392 - Paper.deskMargin - 16;

  for (final scale in [.8, 1.0]) {
    testWidgets('tags and speaker end on the text margin, text x$scale', (tester) async {
      await open(tester, scale: scale);
      expect(tester.getRect(find.text('+2')).right, closeTo(text, .01));
      expect(tester.getRect(speaker).right - 3, closeTo(text, .01));
      expect(tester.getTopLeft(find.text('the')).dx, Paper.deskMargin + 16);

      await tester.tapAt(tester.getCenter(find.text('冠词')) + const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 310));
      await tester.pumpAndSettle();
      expect(find.text('这；那').hitTestable(), findsOneWidget);
      expect(tester.getRect(speaker).right - 3, closeTo(text, .01));
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('the ribbon of a saved card covers neither the tags nor the speaker', (tester) async {
    await open(tester, saved: true);
    final ribbon = tester.getRect(find.byType(SavedRibbon));
    // 收藏不会让标签变少，只是让开。
    expect(tester.getRect(find.text('+2')).right, lessThan(ribbon.left));
    expect(tester.getRect(speaker).overlaps(ribbon), isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final (language, shown, hidden) in [('zh', '#英语', '#english'), ('en', '#english', '#英语')]) {
    testWidgets('shows the tags written in the app language first: $language', (tester) async {
      await open(tester, language: language);
      expect(find.text(shown).hitTestable(), findsOneWidget);
      expect(find.text(hidden), findsNothing);
    });
  }

  testWidgets('the credit sits in the last ruled row of the card', (tester) async {
    await open(tester);
    final credit = tester.getRect(find.text('署名').hitTestable());
    final card = tester.getRect(find.byKey(const ValueKey('study-front-card')));
    expect(card.bottom - credit.center.dy, closeTo(24, .01));
  });
}
