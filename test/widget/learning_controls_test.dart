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
  Completer<void>? gate;
  @override
  Future<LearnerPreferences> learnerPreferences() async =>
      LearnerPreferences(revision: revision, effectiveRetention: 0.9);
  @override
  Future<HiddenCardsPage> hiddenCards({String? after}) async {
    cursors.add(after);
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
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
  testWidgets('lost response stays unsaved and disabled until explicit reload', (tester) async {
    final api = ControlsApi()
      ..fail = true
      ..gate = Completer<void>();
    addTearDown(api.close);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save retention'));
    await tester.tap(find.text('Save retention'));
    await tester.pump();
    expect(api.mutations.length, 1);
    expect(find.text('Saving, please wait'), findsOneWidget);
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(
      find.text('Changes are not confirmed saved. Reload to check; mutations are never retried automatically.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save retention')).onPressed, isNull);
    expect(api.mutations.length, 1);
    await tester.ensureVisible(find.text('Reload'));
    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save retention')).onPressed, isNotNull);
  });
  testWidgets('late completion after scope panel disposal cannot publish success', (tester) async {
    final api = ControlsApi()..gate = Completer<void>();
    addTearDown(api.close);
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save retention'));
    await tester.tap(find.text('Save retention'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: Text('Other account')));
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Other account'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
