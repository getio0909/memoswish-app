/// 基于 shared_preferences 的本地持久化实现。
library;

import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/config.dart';
import '../../core/json.dart';
import '../../core/logging.dart';
import '../../domain/domain.dart';

/// 持久化键名（集中管理，便于迁移）。
abstract final class PrefsKeys {
  /// 会话。
  static const serverInfo = 'ltk.server_info.v1';
  static const session = 'ltk.session.v1';

  /// 设置。
  static const settings = 'ltk.settings.v1';

  /// 客户端安装 ID。
  static const clientId = 'ltk.client_id';

  /// 上次使用的服务器地址。
  static const lastServerUrl = 'ltk.last_server_url';

  /// 信息流首页离线快照前缀。
  static const feedSnapshot = 'ltk.feed_snapshot.v1';

  /// 埋点待上报队列前缀（实际键为 `<前缀>:<服务器地址>`）。
  static const feedbackQueue = 'ltk.feedback_queue.v1';
}

const _log = Logger('storage');

/// 会话与设置存储。
class PrefsSessionStore implements SessionStore {
  /// 构造。
  PrefsSessionStore(this._prefs);

  final SharedPreferences _prefs;
  Future<void> _snapshotWrite = Future.value();

  String _communityVersionPrefix(AccountScope scope) => 'ltk.community_version.v1.${scopeKey(scope)}.';

  int acknowledgedCommunityVersion(AccountScope scope, String id) =>
      switch (_prefs.get('${_communityVersionPrefix(scope)}$id')) {
        final int version when version > 0 => version,
        _ => 0,
      };

  Future<void> acknowledgeCommunityVersion(AccountScope scope, String id, int version) async {
    if (version <= acknowledgedCommunityVersion(scope, id)) return;
    final saved = await Future.wait([
      PrefsScopeRegistry(_prefs).remember(scope).then((_) => true),
      _prefs.setInt('${_communityVersionPrefix(scope)}$id', version),
    ]);
    if (!saved.last) throw StateError('Could not save community version notice');
  }

  /// 仅清除确定归属的本机缓存和版本提醒，旧版数据保持逻辑隔离。
  @override
  Future<void> eraseCachedData(AccountScope scope) async {
    await _snapshotWrite;
    final snapshotPrefix = 'ltk.feed_snapshot.v2.${scopeKey(scope)}.';
    final versionPrefix = _communityVersionPrefix(scope);
    for (final key in _prefs.getKeys().where(
      (key) => key.startsWith(snapshotPrefix) || key.startsWith(versionPrefix) || key == _answeredKey(scope),
    )) {
      if (!await _prefs.remove(key)) throw StateError('Could not clear scoped feed data');
    }
  }

  @override
  Session? loadSession() {
    final raw = _prefs.getString(PrefsKeys.session);
    if (raw == null) {
      return null;
    }
    try {
      return Session.fromJson(asJsonMap(jsonDecode(raw)));
    } catch (_) {
      _log.warning('Discarding corrupted session');
      return null;
    }
  }

  @override
  Future<void> saveSession(Session session) async {
    if (session.accessToken != null || session.isOpaque) throw StateError('Credentials require SecureSessionStore');
    await _prefs.setString(PrefsKeys.session, jsonEncode(session.toJson()));
  }

  @override
  Future<void> clearSession() async {
    await _prefs.remove(PrefsKeys.session);
  }

  @override
  List<Session> loadPendingRevocations() => const [];

  @override
  Future<void> savePendingRevocations(List<Session> sessions) async {
    if (sessions.isNotEmpty) throw StateError('Credentials require SecureSessionStore');
  }

  @override
  AppSettings loadSettings() {
    final raw = _prefs.getString(PrefsKeys.settings);
    if (raw == null) {
      return const AppSettings();
    }
    try {
      return AppSettings.fromJson(asJsonMap(jsonDecode(raw)));
    } catch (e, st) {
      _log.warning('Discarding corrupted settings', e, st);
      return const AppSettings();
    }
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(PrefsKeys.settings, jsonEncode(settings.toJson()));
  }

  @override
  String clientId() {
    final existing = _prefs.getString(PrefsKeys.clientId);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final id = 'client_${const Uuid().v4()}';
    // 写入失败不影响本次使用，下次启动会重新生成
    _prefs.setString(PrefsKeys.clientId, id).ignore();
    return id;
  }

  @override
  String? lastServerUrl() => _prefs.getString(PrefsKeys.lastServerUrl);

  @override
  Future<void> saveLastServerUrl(String url) async {
    await _prefs.setString(PrefsKeys.lastServerUrl, url);
  }

  String _studyDecisionKey(AccountScope scope) =>
      'ltk.study_policy_denied.v2.${crypto.sha256.convert(utf8.encode(scope.accountEncoding))}';

  Iterable<String> _legacyStudyDecisionKeys(AccountScope scope) {
    const prefix = 'ltk.study_policy_denied.v1.';
    final stored = _prefs.getKeys().where((key) => key.startsWith(prefix)).toSet();
    if (stored.isEmpty) return const [];
    // 通过现有归属登记识别旧工作区标记，避免升级后重新开放缓存。
    return PrefsScopeRegistry(_prefs)
        .knownScopes(scope)
        .map((owner) => '$prefix${scopeKey(owner)}')
        .where(stored.contains);
  }

  @override
  bool cachedStudyDenied(AccountScope scope) =>
      _prefs.containsKey(_studyDecisionKey(scope)) || _legacyStudyDecisionKeys(scope).isNotEmpty;

  @override
  Future<void> saveCachedStudyDecision(AccountScope scope, {required bool denied}) async {
    final key = _studyDecisionKey(scope);
    try {
      if (denied) {
        if (!await _prefs.setBool(key, true)) throw StateError('Could not save Study policy decision');
        return;
      }
      for (final entry in [..._legacyStudyDecisionKeys(scope), if (_prefs.containsKey(key)) key]) {
        if (!await _prefs.remove(entry)) throw StateError('Could not clear Study policy decision');
      }
    } catch (_) {
      await _prefs.reload();
      rethrow;
    }
  }

  String _snapshotKey(AccountScope scope, String? deckId) =>
      'ltk.feed_snapshot.v2.${scopeKey(scope)}.${crypto.sha256.convert(utf8.encode(jsonEncode(deckId ?? '')))}';

  String _answeredKey(AccountScope scope) => 'ltk.feed_answered.v1.${scopeKey(scope)}';

  @override
  Map<String, DateTime> loadAnsweredCards(AccountScope scope) {
    final raw = _prefs.getString(_answeredKey(scope));
    if (raw == null) return {};
    try {
      final envelope = asJsonMap(jsonDecode(raw));
      if (envelope['scope'] != scope.encoding) return {};
      return {
        for (final MapEntry(:key, :value) in asJsonMap(envelope['cards']).entries)
          key: DateTime.fromMillisecondsSinceEpoch(value as int, isUtc: true),
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> saveAnsweredCards(AccountScope scope, Map<String, DateTime> answered) {
    final cards = {for (final entry in answered.entries) entry.key: entry.value.millisecondsSinceEpoch};
    final task = _snapshotWrite.then((_) async {
      await PrefsScopeRegistry(_prefs).remember(scope);
      if (!await _prefs.setString(_answeredKey(scope), jsonEncode({'scope': scope.encoding, 'cards': cards}))) {
        throw StateError('Could not save answered cards');
      }
    });
    _snapshotWrite = task.catchError((Object _) {});
    return task;
  }

  @override
  FeedSnapshot? loadCachedFeedPage({required AccountScope scope, String? deckId, int? limit}) {
    final raw = _prefs.getString(_snapshotKey(scope, deckId));
    if (raw == null) return null;
    try {
      final envelope = asJsonMap(jsonDecode(raw));
      if (envelope['scope'] != scope.encoding ||
          envelope['version'] != 3 ||
          envelope['origin'] != 'live' ||
          envelope['deck_id'] != deckId ||
          envelope['limit'] != (limit ?? AppConfig.feedPageLimit) ||
          scope.kind == 'demo') {
        return null;
      }
      final acquiredAt = DateTime.parse(envelope['acquired_at'] as String);
      if (!acquiredAt.isUtc) return null;
      return FeedSnapshot(page: FeedPage.fromJson(asJsonMap(envelope['page'])), acquiredAt: acquiredAt);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveCachedFeedPage(
    FeedPage page, {
    required AccountScope scope,
    required DateTime acquiredAt,
    String? deckId,
    int? limit,
  }) {
    final task = _snapshotWrite.then((_) async {
      if (scope.kind == 'demo') throw StateError('Demo snapshots are not trusted live data');
      await PrefsScopeRegistry(_prefs).remember(scope);
      final raw = jsonEncode({
        'version': 3,
        'origin': 'live',
        'scope': scope.encoding,
        'deck_id': deckId,
        'limit': limit ?? AppConfig.feedPageLimit,
        'acquired_at': acquiredAt.toUtc().toIso8601String(),
        'page': page.toJson(),
      });
      if (!await _prefs.setString(_snapshotKey(scope, deckId), raw)) {
        throw StateError('Could not save feed snapshot');
      }
    });
    _snapshotWrite = task.catchError((Object _) {});
    return task;
  }
}

/// 固定范围及世代的快照写入端口，退役后永久关闭。
class ScopedFeedStore {
  ScopedFeedStore(this.store, this.scope);
  final SessionStore store;
  final AccountScope scope;
  bool _retired = false;
  bool get isRetired => _retired;
  Failed<void>? _writeFailure;
  Future<void> _write = Future.value();
  int _generation = 0;
  int get generation => _generation;
  bool _cacheReadable = true;

  /// 学习首页快照的写入次数，用来发现已存的卡片被换掉。
  int get studyPageWrites => _studyPageWrites;
  int _studyPageWrites = 0;

  /// 学习日从本地凌晨 4 点开始，与服务端相同。
  static DateTime _studyDay(DateTime at) {
    final local = at.toLocal().subtract(const Duration(hours: 4));
    return DateTime.utc(local.year, local.month, local.day);
  }

  late final Map<String, DateTime> _answered = store.loadAnsweredCards(scope);

  FeedSnapshot? loadCachedFeedPage({String? deckId, int? limit}) {
    if (_retired || !_cacheReadable) return null;
    final snapshot = store.loadCachedFeedPage(scope: scope, deckId: deckId, limit: limit);
    if (snapshot == null || snapshot.page.items.isEmpty) return snapshot;
    // 同一学习日里答过的卡片不再出现；答案可能在取卡后才上传，服务端当时并不知道。
    bool finished(FeedItem item) {
      final at = _answered[item.card.id];
      return at != null &&
          (at.isAfter(snapshot.acquiredAt) || _studyDay(at).isAtSameMomentAs(_studyDay(snapshot.acquiredAt)));
    }

    final items = snapshot.page.items.where((item) => !finished(item)).toList();
    if (items.isEmpty) return null;
    return FeedSnapshot(page: snapshot.page.withItems(items), acquiredAt: snapshot.acquiredAt);
  }

  /// 记下或撤回本机的作答。「没记住」的卡片不记，它需要再次出现。
  void markAnswered(String cardId, DateTime at, {required bool answered}) {
    if (_retired) return;
    if (answered) {
      _answered.removeWhere((_, time) => at.difference(time) > const Duration(days: 3));
      _answered[cardId] = at;
    } else if (_answered.remove(cardId) == null) {
      return;
    }
    final write = _write.then((_) => store.saveAnsweredCards(scope, Map.of(_answered)));
    // 只影响下次打开时从哪张卡片开始，保存失败不妨碍学习。
    _write = write.catchError((Object error, StackTrace stack) {
      _log.warning('Failed to save answered cards', error, stack);
    });
  }

  /// 确认隐藏后立即关闭旧缓存读取，排空旧写入再删除全部查询快照。
  Future<void> invalidateCachedPages() {
    final generation = ++_generation;
    _cacheReadable = false;
    final task = _write.then((_) => store.eraseCachedData(scope)).then((_) {
      if (generation == _generation) _cacheReadable = true;
    });
    // 删除失败时维持禁读，后续请求也不能回退到旧快照。
    _write = task.catchError((Object error, StackTrace stack) {
      _writeFailure ??= Failed<void>(error, stack);
    });
    return task;
  }

  Future<void> saveCachedFeedPage(FeedPage page, {required DateTime acquiredAt, String? deckId, int? limit}) {
    if (_retired) return Future.value();
    if (deckId == null) _studyPageWrites++;
    final generation = _generation;
    final task = _write.then(
      (_) => generation != _generation
          ? Future<void>.value()
          : store.saveCachedFeedPage(page, scope: scope, acquiredAt: acquiredAt, deckId: deckId, limit: limit),
    );
    // 错误留给调用方及退役屏障，同时允许后续写入继续执行。
    _write = task.catchError((Object error, StackTrace stack) {
      _writeFailure ??= Failed<void>(error, stack);
    });
    return task;
  }

  Future<void> retire() async {
    _retired = true;
    await _write;
    final failure = _writeFailure;
    if (failure != null) Error.throwWithStackTrace(failure.error, failure.stackTrace);
  }
}

/// 散列只用于本机寻址，封套仍验证完整范围。
String scopeKey(AccountScope scope) => crypto.sha256.convert(utf8.encode(scope.encoding)).toString();

/// 埋点队列存储（JSON 数组，体量小，直接放 shared_preferences）。
class PrefsFeedbackQueueStore implements FeedbackQueueStore {
  /// 构造。
  PrefsFeedbackQueueStore(this._prefs, {required this.scope}) : _key = 'ltk.feedback_queue.v2.${scopeKey(scope)}';

  final AccountScope scope;

  final SharedPreferences _prefs;
  final String _key;
  bool _erased = false;
  Future<void> _write = Future.value();

  Future<void> erase() async {
    _erased = true;
    await _write;
    if (!await _prefs.remove(_key)) throw StateError('Could not clear feedback queue');
  }

  @override
  Future<List<QueuedFeedback>> load() async {
    final raw = _prefs.getString(_key);
    if (raw == null) {
      return const [];
    }
    try {
      final envelope = asJsonMap(jsonDecode(raw));
      if (envelope['scope'] != scope.encoding) return const [];
      return asJsonList(envelope['items']).map((e) => QueuedFeedback.fromJson(asJsonMap(e))).toList();
    } catch (e, st) {
      _log.warning('Discarding corrupted feedback queue', e, st);
      return const [];
    }
  }

  @override
  Future<void> save(List<QueuedFeedback> items) async {
    if (_erased) return;
    final previous = _write;
    _write = () async {
      await previous;
      await PrefsScopeRegistry(_prefs).remember(scope);
      if (_erased) return;
      if (items.isEmpty) {
        if (!await _prefs.remove(_key)) throw StateError('Could not save feedback queue');
      } else {
        if (!await _prefs.setString(
          _key,
          jsonEncode({'scope': scope.encoding, 'items': items.map((e) => e.toJson()).toList()}),
        )) {
          throw StateError('Could not save feedback queue');
        }
      }
    }();
    await _write;
  }
}

/// 归属登记不含凭据；旧快照/队列封套可为历史散列目录恢复确定归属。
class PrefsScopeRegistry {
  PrefsScopeRegistry(this.prefs);
  final SharedPreferences prefs;
  Future<void> remember(AccountScope scope) async {
    if (scope.kind == 'demo') return;
    if (!await prefs.setString('ltk.scope.v1.${scopeKey(scope)}', scope.encoding)) {
      throw StateError('Could not record local scope ownership');
    }
  }

  Set<AccountScope> knownScopes(AccountScope target, {bool workspaceWide = false}) {
    final result = <AccountScope>{target};
    for (final key in prefs.getKeys()) {
      if (!key.startsWith('ltk.scope.v1.') &&
          !key.startsWith('ltk.feed_snapshot.v2.') &&
          !key.startsWith('ltk.feedback_queue.v2.')) {
        continue;
      }
      try {
        final raw = prefs.getString(key);
        if (raw == null) continue;
        final encoding = key.startsWith('ltk.scope.v1.') ? raw : asJsonMap(jsonDecode(raw))['scope'] as String;
        final scope = AccountScope.fromEncoding(encoding);
        final hash = scopeKey(scope);
        if (!(key == 'ltk.scope.v1.$hash' ||
            key == 'ltk.feedback_queue.v2.$hash' ||
            key.startsWith('ltk.feed_snapshot.v2.$hash.'))) {
          continue;
        }
        if (workspaceWide
            ? scope.server == target.server && scope.tenantId == target.tenantId
            : scope.sameAccount(target)) {
          result.add(scope);
        }
      } catch (_) {
        // 缺失或损坏归属不提供跨账户删除权限，保留且保持逻辑隔离。
      }
    }
    return result;
  }

  Future<void> forget(AccountScope scope) async {
    if (!await prefs.remove('ltk.scope.v1.${scopeKey(scope)}')) {
      throw StateError('Could not clear scope ownership');
    }
  }
}
