import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/provider_lifecycle.dart';
import '../support/session_fakes.dart';
import 'account_scope_switch_test.dart' show SwitchingApi;

class OpaqueWorkApi extends SwitchingApi {
  OpaqueWorkApi(this.rotations, {required super.baseUrl, super.accessToken});
  final List<String> rotations;
  Completer<void>? downloadRelease;
  final downloading = Completer<void>();
  @override
  Future<SessionResponse> rotateSession(String token) async {
    rotations.add(token);
    return credential('next', tenant: token.contains('workspace') ? 'one' : null);
  }

  @override
  Future<void> revokeSession({bool everywhere = false}) async {}
  @override
  Future<void> download(Uri url, String savePath, {int? expectedBytes}) async {
    if (!downloading.isCompleted) downloading.complete();
    if (downloadRelease != null) await downloadRelease!.future;
    await super.download(url, savePath, expectedBytes: expectedBytes);
  }
}

void main() {
  test('opaque rotation drains actual scoped queue and downloader before consuming refresh', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final directory = await Directory.systemTemp.createTemp('s22-retirement-');
    addTearDown(() => directory.delete(recursive: true));
    final clock = FakeClock();
    final rotations = <String>[];
    final container = ProviderContainer(
      overrides: [
        studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: opaque(clock, workspace: true))),
        assetCacheDirectoryProvider.overrideWithValue(directory),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              OpaqueWorkApi(rotations, baseUrl: url, accessToken: accessToken),
        ),
      ],
    );
    addTearDown(() => disposeSessionContainer(container));
    final api = container.read(apiProvider)! as OpaqueWorkApi;
    api.submission = Completer<FeedbackAck>();
    api.downloadRelease = Completer<void>();
    final uploader = container.read(feedbackUploaderProvider);
    await uploader.enqueue('feed', FeedbackBatch.fromJson(loadFixture('feedback-batch.json')).events.first);
    final submitting = uploader.flush();
    await api.submitted.future;
    final assets = container.read(assetRepositoryProvider);
    const asset = AssetRef(
      key: 'tenants/one/asset.png',
      url: '/assets/one',
      mime: 'image/png',
      bytes: 3,
      sha256: '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81',
    );
    final download = expectLater(assets.fetch(asset), throwsStateError);
    await api.downloading.future;
    final snapshots = container.read(feedSnapshotStoreProvider);
    final retirement = Completer<void>();
    final resources = container.read(sessionResourcesProvider);
    Future<void> observeRetirement() async {
      retirement.complete();
    }

    resources.register(observeRetirement);
    final refresh = container.read(sessionProvider.notifier).refreshSession();
    await retirement.future;
    expect(rotations, isEmpty);
    api.submission!.completeError(const NetworkException('offline'));
    await submitting;
    expect(rotations, isEmpty);
    api.downloadRelease!.complete();
    await download;
    await refresh;
    resources.unregister(observeRetirement);
    expect(rotations, ['refresh-workspace-a']);
    expect(snapshots.isRetired, true);
    expect(container.read(accountScopeProvider)!.tenantId, 'one');
    final fresh = container.read(feedbackUploaderProvider);
    await fresh.start();
    expect(fresh.pendingCount, 1);
    expect(container.read(apiProvider)!.authHeaders['Authorization'], 'Bearer access-next');
    await fresh.flush();
    expect(fresh.pendingCount, 0);
  });
}
