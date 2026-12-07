import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/cache/asset_disk_cache.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

class SlowDownloadApi extends MemoswishApi {
  SlowDownloadApi() : super(baseUrl: 'https://learn.example');
  final began = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> download(Uri url, String savePath, {int? expectedBytes}) async {
    began.complete();
    await release.future;
    await File(savePath).writeAsBytes([1, 2, 3]);
  }
}

void main() {
  test('erasure waits for old asset write and rejects future downloads', () async {
    final directory = await Directory.systemTemp.createTemp('ltk-account-erase-');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final api = SlowDownloadApi();
    final cache = AssetDiskCache(api: api, directory: directory);
    await cache.init();
    final asset = const AssetRef(
      key: 'tenants/one/image.png',
      url: '/assets/tenants/one/image.png',
      mime: 'image/png',
      bytes: 3,
      sha256: '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81',
    );
    final downloading = expectLater(cache.fetch(asset), throwsStateError);
    await api.began.future;
    var erased = false;
    final erasing = cache.erase().then((_) {
      erased = true;
    });
    await Future<void>.value();
    expect(erased, false);
    api.release.complete();
    await downloading;
    await erasing;
    expect(await directory.exists(), false);
    expect(cache.cachedCount, 0);
    await expectLater(cache.fetch(asset), throwsStateError);
  });
  test('late snapshot write cannot recreate erased offline data; new session can cache again', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = PrefsSessionStore(prefs);
    final scope = AccountScope(server: 'https://learn.example', tenantId: 'one', userId: 'one');
    final store = ScopedFeedStore(storage, scope);
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    final writing = store.saveCachedFeedPage(page, acquiredAt: DateTime.utc(2026));
    await store.retire();
    await storage.eraseCachedData(scope);
    await writing;
    await store.saveCachedFeedPage(page, acquiredAt: DateTime.utc(2026));
    expect(store.loadCachedFeedPage(), isNull);
    await storage.saveSession(
      Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'https://learn.example',
        serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      ),
    );
    final next = ScopedFeedStore(storage, scope);
    await next.saveCachedFeedPage(page, acquiredAt: DateTime.utc(2026));
    expect(next.loadCachedFeedPage()!.page.items.length, page.items.length);
    await store.saveCachedFeedPage(page, acquiredAt: DateTime.utc(2026));
    expect(store.loadCachedFeedPage(), isNull);
  });
  test('erased telemetry store ignores late writes and preserves other server queues', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final a = PrefsFeedbackQueueStore(
      prefs,
      scope: AccountScope(server: 'https://a.example', tenantId: 'one', userId: 'one'),
    );
    final b = PrefsFeedbackQueueStore(
      prefs,
      scope: AccountScope(server: 'https://b.example', tenantId: 'one', userId: 'one'),
    );
    final item = QueuedFeedback(
      sessionId: 'session',
      event: FeedbackBatch.fromJson(loadFixture('feedback-batch.json')).events.first,
    );
    await a.save([item]);
    await b.save([item]);
    await a.erase();
    await a.save([item]);
    expect(await a.load(), isEmpty);
    expect(await b.load(), hasLength(1));
  });
  test('legacy payloads remain quarantined across restart and corrupt scope envelopes fail closed', () async {
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    final legacyQueue = jsonEncode([
      {'private': 'unowned'},
    ]);
    SharedPreferences.setMockInitialValues({
      PrefsKeys.feedSnapshot: jsonEncode(page.toJson()),
      '${PrefsKeys.feedSnapshot}:deck': jsonEncode(page.toJson()),
      '${PrefsKeys.feedbackQueue}:https://learn.example': legacyQueue,
      PrefsKeys.clientId: 'installation',
      PrefsKeys.settings: jsonEncode(const AppSettings(muted: true).toJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    final scope = AccountScope(server: 'https://learn.example', tenantId: '../tenant', userId: '/user');
    for (var restart = 0; restart < 2; restart++) {
      final store = PrefsSessionStore(prefs);
      expect(store.loadCachedFeedPage(scope: scope), isNull);
      expect(store.loadCachedFeedPage(scope: scope, deckId: 'deck'), isNull);
      expect(await PrefsFeedbackQueueStore(prefs, scope: scope).load(), isEmpty);
      expect(prefs.getString('${PrefsKeys.feedbackQueue}:https://learn.example'), legacyQueue);
      expect(store.clientId(), 'installation');
      expect(store.loadSettings().muted, true);
    }
    final store = PrefsSessionStore(prefs);
    await store.saveCachedFeedPage(page, scope: scope, acquiredAt: DateTime.utc(2026));
    final snapshotKey = prefs.getKeys().singleWhere((key) => key.startsWith('ltk.feed_snapshot.v2.'));
    expect(snapshotKey, isNot(contains('../')));
    final original = prefs.getString(snapshotKey)!;
    final invalid = jsonDecode(original) as Map<String, dynamic>;
    invalid['scope'] = const AccountScope.demo().encoding;
    await prefs.setString(snapshotKey, jsonEncode(invalid));
    expect(store.loadCachedFeedPage(scope: scope), isNull);
    await prefs.setString(snapshotKey, '{');
    expect(store.loadCachedFeedPage(scope: scope), isNull);
    final queue = PrefsFeedbackQueueStore(prefs, scope: scope);
    final queueKey = 'ltk.feedback_queue.v2.${scopeKey(scope)}';
    await prefs.setString(queueKey, jsonEncode({'scope': 'wrong', 'items': []}));
    expect(await queue.load(), isEmpty);
    await prefs.setString(queueKey, legacyQueue);
    expect(await queue.load(), isEmpty);
    expect(prefs.getString('${PrefsKeys.feedbackQueue}:https://learn.example'), legacyQueue);
  });

  test('snapshot and queue erasure preserves adjacent account namespaces', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = PrefsSessionStore(prefs);
    final a = AccountScope(server: 'https://learn.example', tenantId: 't', userId: 'a');
    final scopes = [
      a,
      AccountScope(server: a.server, tenantId: 't', userId: 'b'),
      AccountScope(server: a.server, tenantId: 'tt', userId: 'a'),
      AccountScope(server: 'https://other.example', tenantId: 't', userId: 'a'),
    ];
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    for (final scope in scopes) {
      await storage.saveCachedFeedPage(page, scope: scope, deckId: '../deck', acquiredAt: DateTime.utc(2026));
      await storage.acknowledgeCommunityVersion(scope, 'public-deck', 2);
      expect(storage.loadCachedFeedPage(scope: scope), isNull);
      expect(storage.loadCachedFeedPage(scope: scope, deckId: '../deck'), isNotNull);
    }
    final demoQueue = PrefsFeedbackQueueStore(prefs, scope: const AccountScope.demo());
    await demoQueue.save([
      QueuedFeedback(sessionId: 'demo', event: FeedbackBatch.fromJson(loadFixture('feedback-batch.json')).events.first),
    ]);
    final restarted = PrefsSessionStore(prefs);
    await restarted.acknowledgeCommunityVersion(a, 'public-deck', 1);
    expect(restarted.acknowledgedCommunityVersion(a, 'public-deck'), 2);
    expect(restarted.acknowledgedCommunityVersion(a, 'other-deck'), 0);
    await storage.eraseCachedData(a);
    expect(restarted.acknowledgedCommunityVersion(a, 'public-deck'), 0);
    expect(await demoQueue.load(), hasLength(1));
    expect(storage.loadCachedFeedPage(scope: a, deckId: '../deck'), isNull);
    for (final scope in scopes.skip(1)) {
      expect(restarted.acknowledgedCommunityVersion(scope, 'public-deck'), 2);
      expect(storage.loadCachedFeedPage(scope: scope, deckId: '../deck'), isNotNull);
    }
  });

  test('scoped assets exclude legacy root files and cannot escape their directory', () async {
    final root = await Directory.systemTemp.createTemp('ltk-legacy-assets-');
    addTearDown(() => root.delete(recursive: true));
    final legacy = await File('${root.path}/abcdef.png').writeAsString('unowned');
    final api = SlowDownloadApi();
    final scope = AccountScope(server: 'https://learn.example', tenantId: '../t', userId: '/a');
    final directory = Directory('${root.path}/scoped-v2/${scopeKey(scope)}');
    final cache = AssetDiskCache(api: api, directory: directory);
    await cache.init();
    expect(cache.cachedPath('abcdef'), isNull);
    await expectLater(
      cache.fetch(
        const AssetRef(key: 'image.png', url: '/assets/image', mime: 'image/png', bytes: 3, sha256: '../../escape'),
      ),
      throwsFormatException,
    );
    await cache.erase();
    expect(await legacy.readAsString(), 'unowned');
    expect(await directory.exists(), false);
  });
}
