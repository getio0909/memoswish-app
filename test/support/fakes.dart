/// 测试公共假实现：可手动推进的时钟 / 调度器、假播放器、内存仓储与契约 fixture 加载。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:memoswish/core/clock.dart';
import 'package:memoswish/core/config.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/data/demo/demo_feed.dart';
import 'package:memoswish/domain/domain.dart';

/// 契约 fixture 目录（相对仓库根目录）。
const fixturesDir = 'protocol/fixtures';

/// 设置页展示用的固定服务端版本，独立于随发行更新的契约夹具。
const testSettingsServerVersion = '0.0.0-test';

/// 读取 fixture 原始 JSON。
Object? loadFixtureJson(String name) => jsonDecode(File('$fixturesDir/$name').readAsStringSync());

/// 读取 fixture 为对象。
JsonMap loadFixture(String name) => asJsonMap(loadFixtureJson(name));

/// 可手动推进的假时钟。
class FakeClock implements Clock {
  /// 构造。
  FakeClock({DateTime? start}) : _wallStart = start ?? DateTime.utc(2026, 9, 21, 16, 13, 30);

  final DateTime _wallStart;
  int _ms = 0;

  @override
  DateTime nowUtc() => _wallStart.add(Duration(milliseconds: _ms));

  @override
  int monotonicMs() => _ms;

  /// 推进时间（不触发调度任务，需要触发时用 [ManualScheduler.advance]）。
  void advance(Duration d) => _ms += d.inMilliseconds;
}

class _Task implements Cancelable {
  _Task(this.dueMs, this.period, this.callback, this.seq);

  int dueMs;
  final int? period;
  final void Function() callback;
  final int seq;
  bool cancelled = false;

  @override
  void cancel() => cancelled = true;
}

/// 与 [FakeClock] 联动的手动调度器。
class ManualScheduler implements Scheduler {
  /// 构造。
  ManualScheduler(this.clock);

  /// 关联的假时钟。
  final FakeClock clock;
  final List<_Task> _tasks = [];
  int _seq = 0;

  /// 未取消的任务数。
  int get activeTasks => _tasks.where((t) => !t.cancelled).length;

  @override
  Cancelable schedule(Duration delay, void Function() callback) =>
      _add(_Task(clock.monotonicMs() + delay.inMilliseconds, null, callback, _seq++));

  @override
  Cancelable periodic(Duration period, void Function() callback) =>
      _add(_Task(clock.monotonicMs() + period.inMilliseconds, period.inMilliseconds, callback, _seq++));

  _Task _add(_Task t) {
    _tasks.add(t);
    return t;
  }

  /// 推进时间并按到期顺序执行任务（周期任务会重新排期）。
  void advance(Duration d) {
    final target = clock.monotonicMs() + d.inMilliseconds;
    while (true) {
      _tasks.removeWhere((t) => t.cancelled);
      final due = _tasks.where((t) => t.dueMs <= target).toList()
        ..sort((a, b) => a.dueMs != b.dueMs ? a.dueMs.compareTo(b.dueMs) : a.seq.compareTo(b.seq));
      if (due.isEmpty) {
        break;
      }
      final t = due.first;
      clock.advance(Duration(milliseconds: t.dueMs - clock.monotonicMs()));
      if (t.period != null) {
        t.dueMs += t.period! <= 0 ? 1 : t.period!;
      } else {
        t.cancelled = true;
      }
      t.callback();
    }
    clock.advance(Duration(milliseconds: target - clock.monotonicMs()));
  }
}

/// 可手动驱动的假播放器。
class FakeAudioTrackPlayer implements AudioTrackPlayer, AudioRateControl {
  /// 构造。
  FakeAudioTrackPlayer(this.name);

  /// 调试名（tts / bgm-a / bgm-b）。
  final String name;

  /// 调用日志。
  final List<String> calls = [];

  /// 最近加载的来源。
  AudioSourceSpec? loaded;

  /// 当前音量。
  double volume = 1.0;

  /// 是否循环。
  bool loop = false;

  bool _playing = false;
  Duration _position = Duration.zero;
  final StreamController<Duration> _pos = StreamController<Duration>.broadcast(sync: true);
  final StreamController<void> _done = StreamController<void>.broadcast(sync: true);

  @override
  Future<Duration?> load(AudioSourceSpec source) async {
    calls.add('load:${source.debugLabel ?? source.uri}');
    loaded = source;
    _position = Duration.zero;
    _playing = false;
    return source.durationHint;
  }

  @override
  Future<void> play() async {
    calls.add('play');
    _playing = true;
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    _playing = false;
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    _playing = false;
    _position = Duration.zero;
  }

  @override
  Future<void> seek(Duration position) async {
    calls.add('seek:${position.inMilliseconds}');
    _position = position;
  }

  @override
  Future<void> setVolume(double v) async => volume = v;

  @override
  Future<void> setRate(double rate) async => calls.add('rate:$rate');

  @override
  Future<void> setLoop(bool l) async => loop = l;

  @override
  Duration get position => _position;

  @override
  bool get isPlaying => _playing;

  @override
  Stream<Duration> get positionStream => _pos.stream;

  @override
  Stream<void> get completionStream => _done.stream;

  /// 模拟播放位置推进。
  void emitPosition(Duration p) {
    _position = p;
    _pos.add(p);
  }

  /// 模拟播放完成。
  void complete() {
    _playing = false;
    _done.add(null);
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    await _pos.close();
    await _done.close();
  }
}

/// 记录全部创建的假播放器的工厂。
class FakePlayerFactory {
  /// 已创建的播放器（按名字）。
  final Map<String, FakeAudioTrackPlayer> players = {};

  /// 工厂函数。
  AudioTrackPlayer call(String name) => players[name] = FakeAudioTrackPlayer(name);
}

/// 内存资产仓储：可控制哪些已缓存、下载是否立即完成。
class FakeAssetRepository implements AssetRepository {
  /// 构造；[autoComplete] 为 true 时下载立即完成。
  FakeAssetRepository({this.autoComplete = true, Set<String>? cached}) : cached = {...?cached};

  /// 下载是否立即完成。
  bool autoComplete;

  /// 已缓存的 sha256。
  final Set<String> cached;

  /// 每个 sha256 的下载次数。
  final Map<String, int> fetchCounts = {};

  /// 下载顺序。
  final List<String> fetchOrder = [];

  final Map<String, Completer<String>> _pending = {};

  @override
  String? cachedPath(String sha256) => cached.contains(sha256) ? '/cache/$sha256' : null;

  @override
  Future<String> fetch(AssetRef asset) {
    fetchCounts.update(asset.sha256, (v) => v + 1, ifAbsent: () => 1);
    fetchOrder.add(asset.sha256);
    if (autoComplete) {
      cached.add(asset.sha256);
      return Future.value('/cache/${asset.sha256}');
    }
    return (_pending[asset.sha256] = Completer<String>()).future;
  }

  /// 完成某个挂起的下载。
  void completeFetch(String sha256) {
    cached.add(sha256);
    _pending.remove(sha256)?.complete('/cache/$sha256');
  }

  /// 挂起中的下载。
  Set<String> get pendingFetches => _pending.keys.toSet();

  /// 当前被环形预加载池钉住的 sha256。
  Set<String> pinned = {};

  @override
  void setPinned(Iterable<String> sha256s) => pinned = {...sha256s};

  @override
  Uri resolveUrl(AssetRef asset) => Uri.parse('http://127.0.0.1:8787${asset.url}');
}

/// 按顺序返回预设页的信息流仓储。
class FakeFeedRepository implements FeedRepository {
  /// 构造。
  FakeFeedRepository(this.pages, {this.decks = const []});

  /// 预设页（用尽后返回空页）。
  final List<FeedPage> pages;

  /// 预设卡组列表。
  final List<Deck> decks;

  /// 请求记录。
  final List<({String? sessionId, String? cursor, String? requestId, String? deckId})> requests = [];

  /// 解析请求记录。
  final List<({String cardId, String? question})> explainRequests = [];

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    requests.add((sessionId: sessionId, cursor: cursor, requestId: requestId, deckId: deckId));
    final i = requests.length - 1;
    if (i < pages.length || (cursor == null && deckId != null && pages.isNotEmpty)) {
      final page = i < pages.length ? pages[i] : pages.first;
      if (deckId == null) {
        return liveResult(page);
      }
      final filtered = page.items.where((it) => it.card.deckId == deckId).toList();
      return liveResult(
        FeedPage(
          sessionId: page.sessionId,
          items: filtered,
          nextCursor: page.nextCursor,
          prefetch: page.prefetch,
          generatedAt: page.generatedAt,
        ),
      );
    }
    final last = pages.last;
    return liveResult(
      FeedPage(
        sessionId: last.sessionId,
        items: const [],
        nextCursor: last.nextCursor,
        prefetch: last.prefetch,
        generatedAt: last.generatedAt,
      ),
    );
  }

  /// 提前练习的页（用尽后返回空页）及其请求记录。
  List<FeedPage> practicePages = [];
  final List<({String? cursor, String? deckId})> practiceRequests = [];

  @override
  Future<RepositoryResult<FeedPage>> fetchPractice({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    practiceRequests.add((cursor: cursor, deckId: deckId));
    final index = practiceRequests.length - 1;
    if (index < practicePages.length) return liveResult(practicePages[index]);
    return liveResult(
      FeedPage(
        sessionId: sessionId ?? 'practice-empty',
        items: const [],
        nextCursor: 'practice-end',
        prefetch: testPage(1).prefetch,
        generatedAt: DateTime.utc(2026),
        progress: const StudyProgress(due: 0, fresh: 0, practice: 0),
      ),
    );
  }

  /// 社区浏览页（用尽后返回空页）及其请求记录。
  List<FeedPage> discoverPages = [];
  final List<({String? sessionId, String? cursor, String? requestId})> discoverRequests = [];

  @override
  Future<RepositoryResult<FeedPage>> fetchDiscover({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
  }) async {
    discoverRequests.add((sessionId: sessionId, cursor: cursor, requestId: requestId));
    final index = discoverRequests.length - 1;
    if (index < discoverPages.length) return liveResult(discoverPages[index]);
    return liveResult(
      FeedPage(
        sessionId: sessionId ?? 'discover-empty',
        items: const [],
        nextCursor: 'discover-end',
        prefetch: testPage(1).prefetch,
        generatedAt: DateTime.utc(2026),
      ),
    );
  }

  @override
  Future<RepositoryResult<List<Deck>>> fetchDecks() async => liveResult(decks.isNotEmpty ? decks : demoDecks);

  @override
  Future<RepositoryResult<LearningStats>> fetchStats({String? deckId}) async =>
      liveResult(buildDemoLearningStats(deckId: deckId));

  @override
  Future<RepositoryResult<List<LearnCard>>> fetchStarredCards({String? deckId}) async =>
      liveResult(buildDemoStarredCards(deckId: deckId));

  @override
  Future<RepositoryResult<CardExplanation>> explainCard(
    LearnCard card, {
    String? question,
    String? locale,
    String? requestId,
    ExplainTask? task,
  }) async {
    explainRequests.add((cardId: card.id, question: question));
    return liveResult(buildDemoCardExplanation(card, question: question, locale: locale));
  }

  @override
  Future<RepositoryResult<DeckPack>> exportDeck(String deckId) async => liveResult(buildDemoDeckPack(deckId));
}

/// 记录批次、可注入失败的埋点仓储。
class FakeFeedbackRepository implements FeedbackRepository {
  /// 已收到的批次。
  final List<FeedbackBatch> batches = [];

  /// 接下来需要失败的次数。
  int failuresRemaining = 0;

  /// 失败时抛出的异常。
  Object failure = Exception('network down');

  @override
  Future<FeedbackAck> submit(FeedbackBatch batch) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure;
    }
    batches.add(batch);
    return FeedbackAck(accepted: batch.events.length, duplicates: 0);
  }
}

/// 内存埋点队列存储。
class MemoryFeedbackQueueStore implements FeedbackQueueStore {
  /// 当前保存的内容。
  List<QueuedFeedback> saved = [];

  @override
  Future<List<QueuedFeedback>> load() async => List.of(saved);

  @override
  Future<void> save(List<QueuedFeedback> items) async => saved = List.of(items);
}

/// 内存会话存储。
class MemorySessionStore implements SessionStore {
  /// 构造。
  MemorySessionStore({this.session, this.settings = const AppSettings(locale: 'zh')});

  /// 当前会话。
  Session? session;

  List<Session> pendingRevocations = [];

  final Map<String, Map<String, DateTime>> answeredCards = {};

  @override
  Map<String, DateTime> loadAnsweredCards(AccountScope scope) => {...?answeredCards[scope.encoding]};

  @override
  Future<void> saveAnsweredCards(AccountScope scope, Map<String, DateTime> answered) async =>
      answeredCards[scope.encoding] = answered;

  @override
  List<Session> loadPendingRevocations() => List.unmodifiable(pendingRevocations);

  @override
  Future<void> savePendingRevocations(List<Session> sessions) async {
    pendingRevocations = List.of(sessions);
  }

  /// 当前设置。
  AppSettings settings;

  String? _lastUrl;

  @override
  Session? loadSession() => session;

  @override
  Future<void> saveSession(Session s) async => session = s;

  @override
  Future<void> clearSession() async => session = null;

  @override
  AppSettings loadSettings() => settings;

  @override
  Future<void> saveSettings(AppSettings s) async => settings = s;

  @override
  String clientId() => 'client_test';

  @override
  String? lastServerUrl() => _lastUrl;

  @override
  Future<void> saveLastServerUrl(String url) async => _lastUrl = url;

  final _deniedStudyAccounts = <String>{};
  final Map<String, FeedSnapshot> _cachedPages = {};

  @override
  bool cachedStudyDenied(AccountScope scope) => _deniedStudyAccounts.contains(scope.accountEncoding);

  @override
  Future<void> saveCachedStudyDecision(AccountScope scope, {required bool denied}) async {
    if (denied) {
      _deniedStudyAccounts.add(scope.accountEncoding);
    } else {
      _deniedStudyAccounts.remove(scope.accountEncoding);
    }
  }

  @override
  Future<void> eraseCachedData(AccountScope scope) async {
    _cachedPages.removeWhere((key, _) => key.startsWith('${scope.encoding}:'));
  }

  @override
  FeedSnapshot? loadCachedFeedPage({required AccountScope scope, String? deckId, int? limit}) =>
      _cachedPages['${scope.encoding}:$deckId:${limit ?? AppConfig.feedPageLimit}'];

  @override
  Future<void> saveCachedFeedPage(
    FeedPage page, {
    required AccountScope scope,
    required DateTime acquiredAt,
    String? deckId,
    int? limit,
  }) async {
    _cachedPages['${scope.encoding}:$deckId:${limit ?? AppConfig.feedPageLimit}'] = FeedSnapshot(
      page: page,
      acquiredAt: acquiredAt,
    );
  }
}

/// 构造一个测试用资产。
AssetRef testAsset(String sha, {String kind = 'tts'}) => AssetRef(
  key: 'tenants/local/$kind/$sha.wav',
  url: '/assets/tenants/local/$kind/$sha.wav',
  mime: 'audio/wav',
  bytes: 1000,
  sha256: sha,
);

/// 构造一张测试卡（可带 TTS / BGM）。
LearnCard testCard(String id, {AssetRef? tts, BgmBinding? bgm, List<WordTimestamp> words = const []}) => LearnCard(
  id: id,
  deckId: 'deck',
  language: 'en-US',
  front: CardFace(title: 'front $id'),
  back: CardFace(title: 'back $id'),
  revision: 1,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tts: tts == null
      ? null
      : TtsTrack(
          audio: tts,
          text: 'hello world',
          language: 'en-US',
          voice: 'default',
          engine: 'placeholder',
          durationMs: 1000,
          words: words,
        ),
  bgm: bgm,
);

/// 构造一页测试数据：slot 从 [firstSlot] 开始，每张卡带一个独立 TTS 资产。
FeedPage testPage(int count, {int firstSlot = 0, String cursor = 'c'}) {
  final items = [
    for (var i = 0; i < count; i++)
      FeedItem(
        slot: firstSlot + i,
        reason: FeedReason.new_,
        card: testCard('card${firstSlot + i}', tts: testAsset('sha${firstSlot + i}')),
      ),
  ];
  return FeedPage(
    sessionId: 'sess_test',
    items: items,
    nextCursor: '$cursor${firstSlot + count}',
    prefetch: PrefetchManifest(
      windowBefore: 3,
      windowAfter: 5,
      entries: [
        for (final it in items)
          PrefetchEntry(slot: it.slot, cardId: it.card.id, priority: it.slot - firstSlot, assets: it.card.assets),
      ],
    ),
    generatedAt: DateTime.utc(2026),
  );
}

/// 可观察真实来源的测试结果，独立于协议 payload。
Live<T> liveResult<T>(T value) => Live(
  value,
  scope: AccountScope(server: 'http://127.0.0.1:8787', tenantId: 'local', userId: 'local'),
  acquiredAt: DateTime.utc(2026),
);
