import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/learning_database.dart';
import 'package:memoswish/data/storage/learning_outbox.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/privacy/local_learning_screen.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/learning_outbox_test.dart' show event;
import '../data/secure_session_store_test.dart' show MemoryVault;
import '../support/fakes.dart';
import '../support/session_fakes.dart';

class _PolicyApi extends MemoswishApi {
  _PolicyApi() : super(baseUrl: 'https://learn.example');
  @override
  Future<PrivacyState> privacyState() async => const PrivacyState();
}

Future<void> settleOutbox(WidgetTester tester, ProviderContainer container) async {
  // SQLite I/O 在真实调度器完成，测试不使用计时等待猜测事务结果。
  while (container.read(localPendingFeedbackProvider).isLoading) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}

void main() {
  final delayedExpiryScenarios = {
    for (final credential in ['workspace', 'account'])
      for (final action in ['forward', 'back', 'rebuild']) '$credential delayed expiry $action': (credential, action),
  };
  final hardFailures = <String, Object>{
    '401': const ApiException(statusCode: 401, code: 'unauthorized', message: 'Unauthorized'),
    '403': const ApiException(statusCode: 403, code: 'forbidden', message: 'Forbidden'),
    '503': const ApiException(statusCode: 503, code: 'unavailable', message: 'Unavailable'),
    'protocol': const ProtocolException('Invalid policy response'),
    'certificate': const RequestException('Invalid certificate'),
  };
  for (final scenario in [
    'waits',
    'offline',
    'workspace expiry',
    'cache expiry',
    'account expiry',
    'reader admission expiry',
    'resume expiry',
    'late policy network failure',
    'hosted denial',
    ...delayedExpiryScenarios.keys,
    ...hardFailures.keys,
  ]) {
    testWidgets('whole root local recovery: $scenario', (tester) async {
      final delayedExpiry = delayedExpiryScenarios[scenario];
      sqfliteFfiInit();
      late Directory dir;
      late LearningDatabase db;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('mb1-local-');
        db = await LearningDatabase.open('${dir.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
      });

      final clock = FakeClock();
      final scheduler = ManualScheduler(clock);
      final original = opaque(clock, workspace: true);
      final session =
          scenario == 'workspace expiry' ||
              scenario == 'cache expiry' ||
              scenario == 'reader admission expiry' ||
              delayedExpiry?.$1 == 'workspace'
          ? original.withCredentials(
              root: SessionCredential(
                original.accountCredentials!.response,
                clock.nowUtc().add(const Duration(hours: 1)),
              ),
            )
          : scenario == 'account expiry' || delayedExpiry?.$1 == 'account'
          ? original.withCredentials(
              workspace: SessionCredential(
                original.workspaceCredentials!.response,
                clock.nowUtc().add(const Duration(hours: 1)),
              ),
            )
          : original;
      final scope = AccountScope.fromSession(session);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SecureSessionStore(prefs, MemoryVault());

      await store.initialize();

      await store.saveSession(session);
      await store.saveCachedFeedPage(testPage(2), scope: scope, acquiredAt: clock.nowUtc());

      final queued = event('local-original');
      final outbox = SqlLearningOutbox(db, scope);
      await tester.runAsync(() => outbox.enqueue(queued));

      final policy = Completer<PrivacyPolicy>();
      policy.future.ignore();
      final retryPolicy = Completer<PrivacyPolicy>();
      var policyReads = 0;
      final api = _PolicyApi();
      var networkBusiness = 0;
      final c = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(scheduler),
          feedbackQueueStoreProvider.overrideWithValue(outbox),
          publicPrivacyPolicyProvider(session.baseUrl)
              .overrideWith((ref) => policyReads++ == 0 ? policy.future : retryPolicy.future),
          apiProvider.overrideWithValue(api),
          feedRepositoryProvider.overrideWith((ref) {
            networkBusiness++;
            throw StateError('Local recovery cannot mount a remote feed');
          }),
        ],
      );
      addTearDown(() async {
        c.dispose();
        expect(scheduler.activeTasks, 0);
        api.close();
        await tester.runAsync(() async {
          await db.close();
          await dir.delete(recursive: true);
        });
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('zh'),
            home: RootGate(),
          ),
        ),
      );
      if (scenario == 'offline') policy.completeError(const NetworkException('Offline'));
      await tester.pumpAndSettle();

      await settleOutbox(tester, c);
      final s = lookupAppLocalizations(const Locale('zh'));
      expect(find.byKey(const ValueKey('local-learning-screen')), findsOneWidget);
      expect(find.text(s.offlineModeBadge), findsOneWidget);
      expect(find.text('${s.pendingFeedback}: 1'), findsOneWidget);
      expect(find.text(testPage(2).items.first.card.front.title), findsOneWidget);
      if (delayedExpiry == null || delayedExpiry.$2 == 'back') {
        await tester.tap(find.byKey(const ValueKey('local-next-card')));
        await tester.pumpAndSettle();
        expect(find.text(testPage(2).items.last.card.front.title), findsOneWidget);
      }
      if (delayedExpiry != null) {
        // 仅推进墙上时间；截止任务保持未执行，覆盖两个独立凭据与三种页面入口。
        final activeTasks = scheduler.activeTasks;
        expect(activeTasks, greaterThan(0));
        clock.advance(const Duration(minutes: 1));
        expect(scheduler.activeTasks, activeTasks);
        if (delayedExpiry.$2 == 'rebuild') {
          tester.element(find.byType(LocalLearningScreen)).markNeedsBuild();
        } else {
          final key = delayedExpiry.$2 == 'forward' ? 'local-next-card' : 'local-previous-card';
          await tester.tap(find.byKey(ValueKey(key)));
        }
        // 政策仍在等待，按帧冲刷，禁止用调度器推进来触发到期检查。
        await tester.pump();
        await tester.pump();
        if (delayedExpiry.$2 != 'rebuild') {
          tester.element(find.byType(LocalLearningScreen)).markNeedsBuild();
          await tester.pump();
        }
      }
      if (scenario == 'reader admission expiry') {
        // 模拟截止回调尚未调度时的点击，准入必须重新核对墙上时间。
        clock.advance(const Duration(minutes: 1));
      }
      if (scenario != 'cache expiry' && delayedExpiry == null) {
        await tester.tap(find.byKey(const ValueKey('local-read-card')));
      }
      if (scenario == 'reader admission expiry' || delayedExpiry != null) {
        await tester.pump();
        await tester.pump();
      } else {
        await tester.pumpAndSettle();
      }
      if (scenario != 'reader admission expiry' && scenario != 'cache expiry' && delayedExpiry == null) {
        expect(find.byType(ReaderScreen), findsOneWidget);
      }
      if (scenario == 'workspace expiry' || scenario == 'account expiry' || scenario == 'cache expiry') {
        scheduler.advance(const Duration(seconds: 59));
        await tester.pumpAndSettle();
        expect(find.text(testPage(2).items.last.card.front.title), findsOneWidget);
        scheduler.advance(const Duration(seconds: 1));
        // 政策仍未完成，隐私页可保留进度指示器；只冲刷路由退役所需帧。
        await tester.pump();
        await tester.pump();
      } else if (scenario == 'resume expiry') {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        clock.advance(const Duration(minutes: 1));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await tester.pump();
      } else if (scenario == 'hosted denial') {
        policy.complete(const PrivacyPolicy(hosted: true, noticeVersion: 'new', termsVersion: 'new'));
        await tester.pumpAndSettle();
      } else if (hardFailures.containsKey(scenario)) {
        // 全文保持打开，直接交付被排除的政策错误，禁止先手动返回。
        policy.completeError(hardFailures[scenario]!);
        await tester.pumpAndSettle();
      } else if (scenario == 'waits' || scenario == 'offline' || scenario == 'late policy network failure') {
        if (scenario == 'late policy network failure') {
          policy.completeError(const NetworkException('Offline'));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('reader-scroll')), findsOneWidget);
        }
        Navigator.of(tester.element(find.byType(ReaderScreen))).pop();
        await tester.pumpAndSettle();
      }
      final closed = scenario != 'waits' && scenario != 'offline' && scenario != 'late policy network failure';
      if (closed) {
        expect(find.byType(ReaderScreen, skipOffstage: false), findsNothing);
        expect(find.byKey(const ValueKey('reader-scroll'), skipOffstage: false), findsNothing);
        expect(find.byKey(const ValueKey('local-learning-screen'), skipOffstage: false), findsNothing);
        for (final item in testPage(2).items) {
          expect(find.text(item.card.front.title, skipOffstage: false), findsNothing);
        }
        expect(find.byKey(const ValueKey('local-read-card'), skipOffstage: false), findsNothing);
        await tester.ensureVisible(find.byKey(const ValueKey('privacy-account-rights')));
        expect(find.byKey(const ValueKey('privacy-account-rights')).hitTestable(), findsOneWidget);
        await tester.ensureVisible(find.byKey(const ValueKey('privacy-logout')));
        expect(find.byKey(const ValueKey('privacy-logout')).hitTestable(), findsOneWidget);
      }
      expect(networkBusiness, 0);
      expect(c.read(feedControllerProvider.exists), isFalse);
      expect(c.read(feedbackUploaderProvider.exists), isFalse);
      expect((await tester.runAsync(outbox.load))!.single.toJson(), queued.toJson());
      expect(find.byKey(const ValueKey('privacy-reload')), findsOneWidget);
      if (hardFailures.containsKey(scenario)) {
        // 显式重试可重新进入等待恢复，但旧全文路由不能复活。
        await tester.tap(find.byKey(const ValueKey('privacy-reload')));
        await tester.pumpAndSettle();
        await settleOutbox(tester, c);
        expect(policyReads, 2);
        expect(find.byKey(const ValueKey('local-learning-screen')), findsOneWidget);
        expect(find.byType(ReaderScreen, skipOffstage: false), findsNothing);
        expect(networkBusiness, 0);
        expect(c.read(feedbackUploaderProvider.exists), isFalse);
      }
      if (scenario == 'waits') {
        // 当前托管政策拒绝准入时不能把旧本地状态升级成在线授权。
        policy.complete(const PrivacyPolicy(hosted: true, noticeVersion: 'new', termsVersion: 'new'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('local-learning-screen')), findsNothing);
        expect(networkBusiness, 0);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
