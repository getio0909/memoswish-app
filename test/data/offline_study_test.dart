import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/config.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/api/offline_study.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

/// 每页给出 [pageSizes] 张，最多 4 张是新卡，与服务端的发页规则相同。
class _StudyApi extends MemoswishApi {
  _StudyApi(this.pageSizes, {this.freshPerPage = 0, this.onePage = false}) : super(baseUrl: 'https://learn.example');
  final List<int> pageSizes;
  final int freshPerPage;

  /// 每次取卡只有一页，没有更多。
  final bool onePage;
  final queries = <FeedQuery>[];
  bool offline = false;

  @override
  Future<FeedPage> studyFeed(FeedQuery query, {bool practice = false}) async {
    if (offline) throw const NetworkException('offline');
    final index = queries.length;
    queries.add(query);
    final page = testPage(pageSizes[index], firstSlot: pageSizes.take(index).fold(0, (a, b) => a + b));
    return FeedPage(
      sessionId: 'offline-session',
      items: [
        for (final (i, item) in page.items.indexed)
          FeedItem(
            slot: item.slot,
            deliveryId: 'delivery-${item.slot}',
            reason: i < freshPerPage ? FeedReason.new_ : FeedReason.due,
            card: item.card,
          ),
      ],
      nextCursor: 'cursor-$index',
      prefetch: page.prefetch,
      generatedAt: page.generatedAt,
      progress: StudyProgress(
        due: onePage ? 0 : pageSizes.skip(index + 1).fold(0, (a, b) => a + b),
        fresh: 0,
        practice: 0,
      ),
    );
  }
}

class _PageApi extends MemoswishApi {
  _PageApi(this.page) : super(baseUrl: 'https://learn.example');
  final FeedPage page;
  @override
  Future<FeedPage> studyFeed(FeedQuery query, {bool practice = false}) async => page;
}

void main() {
  late PrefsSessionStore storage;
  late FakeClock clock;
  final scope = AccountScope(server: 'https://learn.example', tenantId: 't', userId: 'u');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = PrefsSessionStore(await SharedPreferences.getInstance());
    clock = FakeClock();
  });

  OfflineStudyPack pack(MemoswishApi api, ScopedFeedStore store, {FakeAssetRepository? assets}) =>
      OfflineStudyPack(api: api, store: store, assets: assets ?? FakeAssetRepository(), clock: clock);

  List<int>? saved() =>
      ScopedFeedStore(storage, scope).loadCachedFeedPage()?.page.items.map((item) => item.slot).toList();

  test('the rest of the day is saved in one session and survives a restart', () async {
    final api = _StudyApi([20, 20, 20]);
    final assets = FakeAssetRepository();
    await pack(api, ScopedFeedStore(storage, scope), assets: assets).save();
    expect(saved(), List.generate(OfflineStudyPack.maxCards, (i) => i));
    expect(api.queries.map((query) => (query.sessionId, query.cursor)), [
      (null, null),
      ('offline-session', 'cursor-0'),
      ('offline-session', 'cursor-1'),
    ]);
    expect(api.queries.map((query) => query.limit).toSet(), {OfflineStudyPack.maxCards});
    final page = ScopedFeedStore(storage, scope).loadCachedFeedPage()!.page;
    expect(page.items.last.deliveryId, 'delivery-49');
  });

  test('only a few new cards are taken ahead', () async {
    final api = _StudyApi([8, 8, 8, 8, 8], freshPerPage: 4);
    await pack(api, ScopedFeedStore(storage, scope)).save();
    expect(api.queries, hasLength(3));
    expect(saved(), hasLength(24));
  });

  test('answered cards do not come back after a restart, forgotten and undone ones do', () async {
    final offline = pack(_StudyApi([4]), ScopedFeedStore(storage, scope));
    await offline.save();
    final cards = ScopedFeedStore(storage, scope).loadCachedFeedPage()!.page.items.map((item) => item.card.id).toList();
    clock.advance(const Duration(minutes: 5));
    for (final index in [0, 1, 2]) {
      offline.mark(cards[index], answered: true);
    }
    offline
      ..mark(cards[1], answered: false)
      ..mark(cards[3], answered: false);
    await pumpEventQueue();
    expect(saved(), [1, 3]);

    offline
      ..mark(cards[1], answered: true)
      ..mark(cards[3], answered: true);
    await pumpEventQueue();
    // 全部学完后不再用旧快照开头。
    expect(saved(), isNull);
  });

  test('an answer given just before the cards were saved still counts', () async {
    final store = ScopedFeedStore(storage, scope);
    final offline = pack(_StudyApi([2]), store);
    offline.mark(testPage(1).items.single.card.id, answered: true);
    clock.advance(const Duration(minutes: 1));
    await offline.save();
    expect(saved(), [1]);
  });

  test('nothing is fetched again until something was answered or time has passed', () async {
    final api = _StudyApi([2, 2, 2], onePage: true);
    final offline = pack(api, ScopedFeedStore(storage, scope));
    await offline.save();
    await offline.save();
    expect(api.queries, hasLength(1));
    offline.mark('card0', answered: true);
    await offline.save();
    expect(api.queries, hasLength(2));
    clock.advance(const Duration(hours: 1));
    await offline.save();
    expect(api.queries, hasLength(3));
  });

  test('cards replaced by an ordinary page are saved again', () async {
    final api = _StudyApi([4, 4], onePage: true);
    final store = ScopedFeedStore(storage, scope);
    final offline = pack(api, store);
    await offline.save();
    await store.saveCachedFeedPage(testPage(1), acquiredAt: clock.nowUtc(), limit: AppConfig.feedPageLimit);
    await offline.save();
    expect(api.queries, hasLength(2));
    expect(saved(), hasLength(4));
  });

  test('yesterday evening does not hide a card that is due again today', () async {
    clock = FakeClock(start: DateTime(2026, 12, 25, 23).toUtc());
    final offline = pack(_StudyApi([2]), ScopedFeedStore(storage, scope))..mark('card0', answered: true);
    await pumpEventQueue();
    clock.advance(const Duration(hours: 9));
    await offline.save();
    expect(saved(), [0, 1]);
  });

  test('a file that is too large does not stop the others', () async {
    final assets = FakeAssetRepository();
    final page = testPage(3);
    final entries = [
      for (final (i, entry) in page.prefetch.entries.indexed)
        PrefetchEntry.fromJson({
          ...entry.toJson(),
          'assets': [
            {
              ...entry.assets.first.toJson(),
              'sha256': '$i' * 64,
              'bytes': i == 0 ? OfflineStudyPack.maxMediaBytes + 1 : 100,
            },
          ],
        }),
    ];
    await pack(
      _PageApi(page.withItems(page.items, entries: entries)),
      ScopedFeedStore(storage, scope),
      assets: assets,
    ).save();
    // 清单里没有列出、但卡片自己引用的文件也一起下载。
    final own = {for (final item in page.items) ...item.card.assets.map((asset) => asset.sha256)};
    expect(own, isNotEmpty);
    expect(assets.fetchOrder, ['1' * 64, '2' * 64, ...own]);
  });

  test('a failure keeps the cards that were saved before, and a closed account saves nothing', () async {
    final api = _StudyApi([2, 2], onePage: true);
    final store = ScopedFeedStore(storage, scope);
    final offline = pack(api, store);
    await offline.save();
    offline.mark('other', answered: true);
    api.offline = true;
    await offline.save();
    expect(saved(), [0, 1]);

    api.offline = false;
    await store.invalidateCachedPages();
    await store.retire();
    await offline.save();
    expect(saved(), isNull);
  });
}
