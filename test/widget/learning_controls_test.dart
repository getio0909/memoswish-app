import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/settings/learning_controls_screen.dart';

class ControlsApi extends MemoswishApi {
  ControlsApi() : super(baseUrl: 'https://learn.invalid');
  int revision = 0;
  bool fail = false;
  final mutations = <RetentionCommand>[];
  final actions = <CardControlCommand>[];
  final cursors = <String?>[];
  int? newCardsPerDay, newCardsToday;
  double? recommendedRetention;
  Completer<void>? gate, pageGate;
  @override
  Future<LearnerPreferences> learnerPreferences() async => LearnerPreferences(
    revision: revision,
    effectiveRetention: 0.9,
    recommendedRetention: recommendedRetention,
    newCardsPerDay: newCardsPerDay,
    newCardsToday: newCardsToday,
  );
  @override
  Future<HiddenCardsPage> hiddenCards({String? after}) async {
    cursors.add(after);
    await pageGate?.future;
    return HiddenCardsPage(
      items: [LearnerCardControl(cardId: after == null ? 'hidden-first' : 'hidden-last', revision: 3, suspended: true)],
      nextAfter: after == null ? 'hidden-first' : null,
    );
  }

  @override
  Future<LearnerPreferences> setRetention(RetentionCommand command) async {
    mutations.add(command);
    if (gate != null) await gate!.future;
    if (fail) throw const NetworkException('Response lost');
    return LearnerPreferences(
      revision: ++revision,
      desiredRetention: command.desiredRetention,
      effectiveRetention: command.desiredRetention ?? 0.9,
    );
  }

  @override
  Future<LearnerCardControl> setCardControl(String id, CardControlCommand command) async {
    actions.add(command);
    await gate?.future;
    return LearnerCardControl(cardId: id, revision: 4, suspended: false);
  }
}

Widget app(ControlsApi api, {Locale locale = const Locale('en'), double scale = 1, VoidCallback? onSaved}) =>
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: LearningControlsPanel(api: api, onSaved: onSaved),
      ),
    );

/// 重新加载在页面末尾，先滚动到可见。
Future<void> tapReload(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Reload'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Reload'));
}

void main() {
  test('learning controls require the integrated 2.22 protocol minor', () {
    for (final version in ['2.18.0', '2.21.0', '2.22.0', '2.23.0', '3.0.0']) {
      final info = ServerInfo(
        name: 'Memoswish',
        version: '1.0.0',
        protocolVersion: version,
        mode: DeploymentMode.singleUser,
        features: const [],
        registrationOpen: false,
        ttsEngines: const [],
      );
      final session = Session(mode: ConnectionMode.selfHosted, baseUrl: 'https://learn.invalid', serverInfo: info);
      expect(supportsLearningControls(session), version == '2.22.0' || version == '2.23.0');
      expect(
        supportsLearningControls(Session(mode: ConnectionMode.demo, baseUrl: 'demo://memoswish', serverInfo: info)),
        false,
      );
    }
    expect(supportsLearningControls(null), false);
  });

  testWidgets('a reload that started before a resume finished does not bring the card back', (tester) async {
    final api = ControlsApi();
    addTearDown(api.close);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Resume learning'));
    await tester.pumpAndSettle();
    final saving = api.gate = Completer();
    await tester.tap(find.text('Resume learning'));
    await tester.pump();
    final loading = api.pageGate = Completer();
    await tester.ensureVisible(find.text('Reload'));
    await tester.pump();
    await tester.tap(find.text('Reload'));
    await tester.pump();
    expect(api.cursors, hasLength(2));
    saving.complete();
    await tester.pump();
    loading.complete();
    await tester.pumpAndSettle();
    expect(find.text('hidden-first'), findsNothing);
    expect(find.text('Resume learning'), findsNothing);
  });

  testWidgets('labelled controls, paging and resume remain accessible at 200 percent in narrow view', (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();

    final api = ControlsApi();
    addTearDown(api.close);
    var confirmed = 0;
    await tester.pumpWidget(app(api, scale: 2, onSaved: () => confirmed++));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(Slider), 150, scrollable: find.byType(Scrollable).first);
    expect(find.byType(Slider), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Load more hidden cards'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Load more hidden cards'));
    await tester.pumpAndSettle();
    expect(api.cursors, [null, 'hidden-first']);
    await tester.scrollUntilVisible(find.text('Resume learning').last, 100, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Resume learning').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume learning').last);
    await tester.pumpAndSettle();
    expect(api.actions.single.action, 'resume');
    expect(api.actions.single.expectedRevision, 3);
    expect(confirmed, 1);
    // 只移除恢复的这一张，不从第一页重新读取。
    expect(api.cursors, [null, 'hidden-first']);
    expect(find.text('hidden-first'), findsOneWidget);
    expect(find.text('hidden-last'), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
  testWidgets('daily limit and suggested recall save separately and only on supporting servers', (tester) async {
    final api = ControlsApi();
    addTearDown(api.close);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    expect(find.text('New cards per day'), findsNothing);
    expect(find.byKey(const ValueKey('use-suggested-retention')), findsNothing);

    // 从未设置过上限时也要能开启。
    api.newCardsToday = 0;
    await tapReload(tester);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('daily-new-none'))).selected, isTrue);
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('daily-new-10'))).onSelected, isNotNull);

    api
      ..newCardsPerDay = 12
      ..newCardsToday = 3
      ..recommendedRetention = 0.86;
    await tapReload(tester);
    await tester.pumpAndSettle();
    expect(find.text('3 new cards today'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('daily-new-12'))).selected, isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('daily-new-20')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('daily-new-20')));
    await tester.pumpAndSettle();
    expect(api.mutations.single.toJson(), {
      'expected_revision': 0,
      'new_cards_per_day': 20,
      'utc_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
    });
    await tester.tap(find.byKey(const ValueKey('daily-new-none')));
    await tester.pumpAndSettle();
    expect(api.mutations.last.toJson(), containsPair('new_cards_per_day', null));

    final suggestion = find.byKey(const ValueKey('use-suggested-retention'));
    await tester.ensureVisible(suggestion);
    await tester.tap(suggestion);
    await tester.pumpAndSettle();
    expect(api.mutations.last.toJson(), {'expected_revision': 2, 'desired_retention': 0.86});
  });
  testWidgets('lost response stays unsaved and disabled until explicit reload', (tester) async {
    final api = ControlsApi()
      ..fail = true
      ..gate = Completer<void>();
    addTearDown(api.close);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save target recall'));
    await tester.tap(find.text('Save target recall'));
    await tester.pump();
    expect(api.mutations.length, 1);
    expect(find.text('Saving, please wait'), findsOneWidget);
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(
      find.text('We couldn’t confirm that your change was saved. Reload to see the current settings.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save target recall')).onPressed, isNull);
    expect(api.mutations.length, 1);
    await tester.ensureVisible(find.text('Reload'));
    await tapReload(tester);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save target recall')).onPressed, isNotNull);
  });
  testWidgets('late completion after scope panel disposal cannot publish success', (tester) async {
    final api = ControlsApi()..gate = Completer<void>();
    addTearDown(api.close);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save target recall'));
    await tester.tap(find.text('Save target recall'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: Text('Other account')));
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Other account'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
