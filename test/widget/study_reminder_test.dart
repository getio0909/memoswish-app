import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/platform/android_study_reminder.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/study_reminder.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/app_update.dart';
import 'package:memoswish/presentation/settings/app_version.dart';
import 'package:memoswish/presentation/settings/server_info_provider.dart';
import 'package:memoswish/presentation/settings/study_reminder_tile.dart';

import '../support/fakes.dart';

class _Reminder implements StudyReminder {
  int? minutes;
  bool allowed = false;
  bool grant = true;
  String? text;
  StudyReminderState get _state => StudyReminderState(minutes: minutes, allowed: allowed);
  @override
  Future<StudyReminderState> state() async => _state;
  @override
  Future<StudyReminderState> allow() async {
    allowed = grant;
    return _state;
  }

  @override
  Future<StudyReminderState> set(int minutes, {required String title, required String text}) async {
    this.minutes = minutes;
    this.text = text;
    return _state;
  }

  @override
  Future<StudyReminderState> clear() async {
    minutes = null;
    return _state;
  }

  @override
  Future<void> studied() async {}

  @override
  Future<void> quietUntil(DateTime? until) async {}
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Material(child: child),
);

void main() {
  final toggle = find.byKey(const ValueKey('study-reminder'));
  final time = find.byKey(const ValueKey('study-reminder-time'));

  testWidgets('the reminder asks for permission, starts at 8 PM and can be turned off', (tester) async {
    final reminder = _Reminder();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [studyReminderProvider.overrideWithValue(reminder)],
        child: _app(const StudyReminderTile()),
      ),
    );
    await tester.pumpAndSettle();
    expect(time, findsNothing);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect((reminder.minutes, reminder.allowed), (20 * 60, true));
    expect(reminder.text, 'Your cards for today are ready.');
    expect(find.descendant(of: time, matching: find.text('8:00 PM')), findsOneWidget);
    await tester.tap(time);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(reminder.minutes, 20 * 60);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(reminder.minutes, isNull);
    expect(time, findsNothing);
  });

  testWidgets('refused notifications are explained, and unsupported platforms show nothing', (tester) async {
    final reminder = _Reminder()..grant = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [studyReminderProvider.overrideWithValue(reminder)],
        child: _app(const StudyReminderTile()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.textContaining('Turn them on in your phone’s settings'), findsOneWidget);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [studyReminderProvider.overrideWithValue(null)],
        child: _app(const StudyReminderTile()),
      ),
    );
    await tester.pumpAndSettle();
    expect(toggle, findsNothing);
  });

  testWidgets('the phone is told once a day that today was studied', (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(AndroidStudyReminder.channel, (call) async {
      calls.add(call);
      return call.method == 'studied' ? null : {'minutes': 60, 'allowed': false};
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(AndroidStudyReminder.channel, null),
    );
    final clock = FakeClock();
    final reminder = AndroidStudyReminder(clock);
    await reminder.studied();
    await reminder.studied();
    clock.advance(const Duration(days: 1));
    await reminder.studied();
    expect(calls.map((call) => call.method), ['studied', 'studied']);
    final state = await reminder.set(60, title: 'a', text: 'b');
    expect((state.minutes, state.allowed), (60, false));
    expect(calls.last.arguments, {'minutes': 60, 'title': 'a', 'text': 'b'});
  });

  testWidgets('the phone is told how long there is nothing to study, once per change', (tester) async {
    final calls = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(AndroidStudyReminder.channel, (call) async {
      calls.add((call.method, call.arguments));
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(AndroidStudyReminder.channel, null),
    );
    final reminder = AndroidStudyReminder(FakeClock());
    final until = DateTime.utc(2027, 1, 2, 12);
    await reminder.quietUntil(null);
    await reminder.quietUntil(until);
    await reminder.quietUntil(until);
    await reminder.quietUntil(null);
    expect(calls, [('quietUntil', null), ('quietUntil', until.millisecondsSinceEpoch), ('quietUntil', null)]);
  });

  for (final (installed, server, shown) in [
    ('1.4.0 (12)', '1.5.0', true),
    ('1.4.0 (12)', '1.10.0', true),
    ('1.4.0 (12)', '1.4.0', false),
    ('1.4.1 (13)', '1.4.0', false),
    ('1.4.0 (12)', '1.5.0-rc.1', false),
    (null, '1.5.0', false),
  ]) {
    testWidgets('app $installed with server $server offers an update: $shown', (tester) async {
      final opened = <Uri>[];
      final info = ServerInfo.fromJson({...loadFixture('server-info.json'), 'version': server});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appVersionProvider.overrideWith((ref) async => installed),
            cachedServerInfoProvider.overrideWithValue((info: info, refreshedAt: DateTime.utc(2027))),
            policyLauncherProvider.overrideWithValue((uri) async {
              opened.add(uri);
              return true;
            }),
          ],
          child: _app(const AppUpdateTile()),
        ),
      );
      await tester.pumpAndSettle();
      final tile = find.byKey(const ValueKey('app-update'));
      expect(tile, shown ? findsOneWidget : findsNothing);
      if (!shown) return;
      expect(find.text('Memoswish $server is out'), findsOneWidget);
      await tester.tap(tile);
      expect(opened.single.path, endsWith('/download/'));
    });
  }
}
