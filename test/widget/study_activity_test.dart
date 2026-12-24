import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/feed/widgets/study_activity.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

class _ActivityApi extends MemoswishApi {
  _ActivityApi() : super(baseUrl: 'https://learn.invalid');
  final queries = <LearningActivityQuery>[];
  bool fail = false;

  @override
  Future<LearningActivity> learningActivity(LearningActivityQuery query) async {
    queries.add(query);
    if (fail) throw const NetworkException('offline');
    return LearningActivity(
      today: '2026-12-24',
      streakDays: 3,
      reviews: [
        for (var day = 11; day <= 24; day++)
          DailyCount(date: '2026-12-$day', count: day == 24 ? 1200 : (day == 11 ? 0 : 5)),
      ],
      upcoming: [for (var day = 24; day <= 30; day++) DailyCount(date: '2026-12-$day', count: day == 30 ? 7 : 0)],
    );
  }
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('activity shows the streak and readable day bars at scale $scale', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final api = _ActivityApi()..fail = true;
      addTearDown(api.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const Scaffold(
              body: SingleChildScrollView(child: StudyActivitySection(deckId: 'deck')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t load study activity'), findsOneWidget);

      api.fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('3-day streak'), findsOneWidget);
      expect(find.bySemanticsLabel('Dec 24: 1200'), findsOneWidget);
      expect(find.bySemanticsLabel('Dec 11: 0'), findsOneWidget);
      expect(find.bySemanticsLabel('Dec 30: 7'), findsOneWidget);
      expect(api.queries.last.toJson(), {
        'days': 14,
        'deck_id': 'deck',
        'utc_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      });
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
