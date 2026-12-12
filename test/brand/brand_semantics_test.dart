import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/brand_mark.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

void main() {
  for (final locale in ['zh', 'en']) {
    for (final brightness in Brightness.values) {
      for (final surface in ['sign-in', 'feed header', 'settings/about']) {
        testWidgets('$surface announces app name once in $locale on ${brightness.name} theme', (tester) async {
          final semantics = tester.ensureSemantics();
          try {
            SharedPreferences.setMockInitialValues({});
            final prefs = await SharedPreferences.getInstance();
            final clock = FakeClock();
            final players = FakePlayerFactory();
            final session = Session(
              mode: ConnectionMode.demo,
              baseUrl: 'http://127.0.0.1:8787',
              serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
            );
            final container = ProviderContainer(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
                sessionStoreProvider.overrideWithValue(
                  MemorySessionStore(session: surface == 'sign-in' ? null : session),
                ),
                clockProvider.overrideWithValue(clock),
                schedulerProvider.overrideWithValue(ManualScheduler(clock)),
                feedRepositoryProvider.overrideWithValue(
                  FakeFeedRepository([
                    FeedPage.fromJson({...loadFixture('feed-page.json'), 'items': []}),
                  ]),
                ),
                feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
                feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
                assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
                audioPlayerFactoryProvider.overrideWithValue(() => players.call),
                audioSessionProvider.overrideWithValue(SilentAudioSession()),
              ],
            );
            addTearDown(container.dispose);
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: MaterialApp(
                  locale: Locale(locale),
                  localizationsDelegates: AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  theme: buildMemoswishTheme(brightness: brightness),
                  home: switch (surface) {
                    'sign-in' => const ConnectScreen(),
                    'feed header' => const FeedScreen(),
                    _ => const SettingsScreen(),
                  },
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.byType(BrandMark), findsOneWidget);

            // 直接统计可访问语义节点，兼容设置行合并标签，并捕获同一标签内的重复播报。
            final labels = find.semantics.byPredicate((_) => true).evaluate().map((node) => node.label).toList();
            final strings = lookupAppLocalizations(Locale(locale));
            final appName = strings.appName;
            expect(
              labels.fold<int>(0, (count, label) => count + appName.allMatches(label).length),
              1,
              reason: '$labels',
            );
            expect(find.text(appName), findsOneWidget);
            if (surface != 'feed header') {
              // 登录页品牌名只出现在主标题，副标题只显示标语；设置页保留“品牌 · 标语”。
              expect(
                find.text(surface == 'sign-in' ? strings.slogan : '${strings.brand} · ${strings.slogan}'),
                findsOneWidget,
              );
              expect(labels.fold<int>(0, (count, label) => count + strings.slogan.allMatches(label).length), 1);
            }
            // 空信息流避免内容图片干扰；三个真实页面均不应为装饰标记暴露图片语义。
            expect(find.semantics.byPredicate((node) => node.flagsCollection.isImage), findsNothing);
            await tester.pumpWidget(const SizedBox.shrink());
          } finally {
            semantics.dispose();
          }
        });
      }
    }
  }
}
