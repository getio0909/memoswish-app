import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/api_repositories.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/feedback/implicit_feedback_tracker.dart';

import '../support/fakes.dart';
import 'auth_account_api_test.dart' show FakeHttp;

class _DelayedMixedFeed extends CommunityRepository {
  _DelayedMixedFeed(super.api);

  final pages = <Completer<FeedPage>>[];

  @override
  Future<FeedPage> mixedFeed(FeedQuery query) {
    pages.add(Completer());
    return pages.last.future;
  }

  void answer(int index, String sessionId) => pages[index].complete(
    CommunityFeedPage(MixedFeedPage.fromJson({...loadFixture('mixed-feed-page.json'), 'session_id': sessionId})),
  );
}

void main() {
  const server = 'https://example.com/instance';
  test('guest request has no credential and a private client rejects anonymous reads before transport', () async {
    final http = FakeHttp()..body = loadFixture('anonymous-community-feed.json');
    final guest = MemoswishApi(baseUrl: server, dio: Dio()..httpClientAdapter = http);
    final signed = MemoswishApi(baseUrl: server, accessToken: 'session', dio: Dio()..httpClientAdapter = http);
    addTearDown(guest.close);
    addTearDown(signed.close);
    final result = await CommunityRepository(guest).anonymousFeed(cursor: 'page 2');
    expect(result.items, isNotEmpty);
    expect(http.requests.single.uri.path, '/instance/v1/community/feed');
    expect(http.requests.single.uri.queryParameters['cursor'], 'page 2');
    expect(http.requests.single.headers, isNot(contains('Authorization')));
    expect(http.requests.single.followRedirects, isFalse);
    await expectLater(CommunityRepository(signed).anonymousFeed(), throwsStateError);
    expect(http.requests, hasLength(1));
  });
  test('study never asks for community cards and browsing them is never cached', () async {
    final http = FakeHttp()..body = loadFixture('mixed-feed-page.json');
    final api = MemoswishApi(baseUrl: server, accessToken: 'session', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    final store = ScopedFeedStore(
      MemorySessionStore(),
      AccountScope(server: server, tenantId: 'workspace', userId: 'user'),
    );
    final repo = ApiFeedRepository(
      api,
      clock: FakeClock(),
      sessionStore: store,
      community: () => CommunityRepository(api),
      communityLanguage: () => 'zh',
      studyMode: () => true,
    );
    final page = (await repo.fetchDiscover(requestId: 'request', limit: 2)).requireValue() as CommunityFeedPage;
    expect(page.entries, [isA<MixedLearningItem>(), isA<MixedCommunityPreview>()]);
    await repo.fetchDiscover(sessionId: page.sessionId, cursor: page.nextCursor, limit: 2);
    expect(http.requests.last.uri.queryParameters, containsPair('include_community', 'true'));
    expect(http.requests.last.uri.queryParameters, containsPair('mode', 'discover'));
    expect(http.requests.first.uri.queryParameters, containsPair('preferred_community_language', 'zh'));
    expect(http.requests.last.uri.queryParameters, containsPair('preferred_community_language', 'zh'));
    expect(http.requests.last.uri.queryParameters, containsPair('cursor', page.nextCursor));
    expect(store.loadCachedFeedPage(limit: 2), isNull);
    http.body = loadFixture('feed-page.json');
    for (final deckId in [null, 'my-deck']) {
      final own = (await repo.fetchPage(deckId: deckId, limit: 2)).requireValue();
      expect(own, isNot(isA<CommunityFeedPage>()));
      expect(store.loadCachedFeedPage(deckId: deckId, limit: 2), isNotNull);
      expect(http.requests.last.uri.queryParameters, containsPair('mode', 'study'));
      for (final key in ['include_community', 'preferred_community_language']) {
        expect(http.requests.last.uri.queryParameters, isNot(contains(key)));
      }
    }
  });
  test('older servers keep due cards first through the mixed page without showing community cards', () async {
    final http = FakeHttp()..body = loadFixture('mixed-feed-page.json');
    final api = MemoswishApi(baseUrl: server, accessToken: 'session', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    var visible = true;
    var supported = false;
    final repo = ApiFeedRepository(
      api,
      clock: FakeClock(),
      sessionStore: ScopedFeedStore(
        MemorySessionStore(),
        AccountScope(server: server, tenantId: 'workspace', userId: 'user'),
      ),
      community: () => visible ? CommunityRepository(api) : null,
      studyMode: () => supported,
    );
    final page = (await repo.fetchPage(limit: 2)).requireValue();
    expect(page, isNot(isA<CommunityFeedPage>()));
    expect(page.items, hasLength(1));
    // 会话中途关闭社区时，续页仍使用同一种查询。
    visible = false;
    await repo.fetchPage(sessionId: page.sessionId, cursor: page.nextCursor, limit: 2);
    expect(http.requests.last.uri.queryParameters, containsPair('include_community', 'true'));
    http.body = loadFixture('feed-page.json');
    await repo.fetchPage(limit: 2);
    expect(http.requests.last.uri.queryParameters, isNot(contains('include_community')));
    supported = true;
    visible = true;
    for (final deckId in [null, 'my-deck']) {
      await repo.fetchPage(deckId: deckId, limit: 2);
      expect(http.requests.last.uri.queryParameters, containsPair('mode', 'study'));
      expect(http.requests.last.uri.queryParameters, isNot(contains('include_community')));
    }
  });
  test('a first page that arrives late does not take over the current session', () async {
    final api = MemoswishApi(baseUrl: server, accessToken: 'session', dio: Dio()..httpClientAdapter = FakeHttp());
    addTearDown(api.close);
    final mixed = _DelayedMixedFeed(api);
    final repo = ApiFeedRepository(
      api,
      clock: FakeClock(),
      sessionStore: ScopedFeedStore(
        MemorySessionStore(),
        AccountScope(server: server, tenantId: 'workspace', userId: 'user'),
      ),
      community: () => mixed,
    );
    final late = repo.fetchPage(limit: 2);
    final current = repo.fetchPage(limit: 2);
    mixed.answer(1, 'current');
    final page = (await current).requireValue();
    mixed.answer(0, 'late');
    await late;
    unawaited(repo.fetchPage(sessionId: page.sessionId, cursor: page.nextCursor, limit: 2));
    await Future<void>.delayed(Duration.zero);
    expect(mixed.pages, hasLength(3));
  });
  test('preview gestures, dwell, background and retirement cannot create an implicit event', () {
    final clock = FakeClock();
    var count = 0;
    final tracker = ImplicitFeedbackTracker(clock: clock, newEventId: () => '${++count}');
    final entries = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json')).items;
    tracker.beginItem(entries.first);
    clock.advance(const Duration(seconds: 1));
    final previous = tracker.beginItem(entries.last);
    expect(previous?.deliveryId, (entries.first as MixedLearningItem).learning.deliveryId);
    expect(tracker.isActive, isFalse);
    tracker.markDoubleTapped();
    tracker.markFlipped();
    tracker.markLongPressed();
    tracker.markLoopCompleted();
    tracker.pause();
    clock.advance(const Duration(seconds: 15));
    tracker.resume();
    expect(tracker.currentDwellMs(), 0);
    expect(tracker.end(direction: SwipeDirection.next, velocity: 2), isNull);
    expect(count, 1);
  });
  test('writes use the typed account preference, report version, and server-staged approval digest', () async {
    final http = FakeHttp();
    final api = MemoswishApi(baseUrl: server, accessToken: 'session', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    final repo = CommunityRepository(api);
    http.body = {'only_own_knowledge': true};
    expect((await repo.setPreferences(true)).onlyOwnKnowledge, isTrue);
    expect(http.requests.last.method, 'PATCH');
    expect(http.requests.last.data, {'only_own_knowledge': true});
    http.status = 204;
    http.body = null;
    await repo.report(const CommunityReport(publicDeckId: 'deck', publicVersion: 2, reason: 'Rights'));
    expect(http.requests.last.uri.path, '/instance/v1/community/reports');
    expect(http.requests.last.data, containsPair('public_version', 2));
    final preview = CommunityProposalPreview.fromJson(loadFixture('community-proposal-preview.json'));
    http.status = 200;
    http.body = loadFixture('public-deck-detail.json');
    await repo.approve(
      CommunityApproval(
        proposalId: preview.receipt.proposalId,
        snapshotDigest: preview.receipt.snapshotDigest,
        license: CommunityLicense.ccBySa40,
      ),
    );
    expect(http.requests.last.data, {
      'proposal_id': preview.receipt.proposalId,
      'snapshot_digest': preview.receipt.snapshotDigest.value,
      'license': 'CC-BY-SA-4.0',
    });
    expect(repo.shareLink('deck').toString(), '$server/c/deck');
  });
}
