/// 领域层仓储接口。
///
/// 数据层（`lib/data`）负责实现；表现层与引擎层只依赖这些接口，
/// 测试中可用内存假实现替换。
library;

import '../entities/account_scope.dart';
import '../entities/card.dart';
import '../entities/feed.dart';
import '../entities/feed_snapshot.dart';
import '../entities/feedback.dart';
import '../entities/repository_result.dart';
import '../entities/server.dart';
import '../entities/session.dart';
import '../ports/audio_track_player.dart';

/// 服务端发现与认证。
abstract interface class AuthRepository {
  /// `GET /v1/server-info`（公开）。
  Future<ServerInfo> fetchServerInfo(String baseUrl);

  /// `POST /v1/auth/login`。
  Future<AuthResponse> login(String baseUrl, LoginRequest request);

  /// `POST /v1/auth/register`。
  Future<AuthResponse> register(String baseUrl, RegisterRequest request);

  /// `POST /v1/auth/refresh`（刷新当前会话访问令牌）。
  Future<AuthResponse> refreshToken();

  /// `GET /v1/me`（需当前会话已认证）。
  Future<UserProfile> me();
}

/// 信息流、卡组、统计与深度解析拉取。
abstract interface class FeedRepository {
  /// `GET /v1/feed`。首次请求不带 [sessionId] / [cursor]，翻页时回传上一页的值。
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  });

  /// `GET /v1/feed?mode=practice`。提前练习未到期的卡片，不缓存。
  Future<RepositoryResult<FeedPage>> fetchPractice({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  });

  /// `GET /v1/feed?mode=discover`。只浏览社区预览，不缓存，也不产生复习。
  Future<RepositoryResult<FeedPage>> fetchDiscover({String? sessionId, String? cursor, String? requestId, int? limit});

  /// `GET /v1/decks`（获取卡组列表）。
  Future<RepositoryResult<List<Deck>>> fetchDecks();

  /// `GET /v1/stats`（获取学习统计，可选按 [deckId] 过滤）。
  Future<RepositoryResult<LearningStats>> fetchStats({String? deckId});

  /// `GET /v1/starred`（获取重点收藏卡片列表，可选按 [deckId] 过滤）。
  Future<RepositoryResult<List<LearnCard>>> fetchStarredCards({String? deckId});

  /// `POST /v1/cards/{card_id}/explain`（获取或追问 AI 深度解析）。
  Future<RepositoryResult<CardExplanation>> explainCard(
    LearnCard card, {
    String? question,
    String? locale,
    String? requestId,
    ExplainTask? task,
  });

  /// `GET /v1/decks/{deck_id}/export`（导出卡组内容包）。
  Future<RepositoryResult<DeckPack>> exportDeck(String deckId);
}

/// 把今天要学的卡片提前存到手机上，断网时继续学习。
abstract interface class OfflineStudy {
  /// 从服务端取回接下来要学的卡片并保存，替换之前保存的卡片。
  Future<void> save();

  /// 这张卡片已经作答；[answered] 为 false 表示撤回。
  void mark(String cardId, {required bool answered});
}

/// 埋点上报。
abstract interface class FeedbackRepository {
  /// `POST /v1/feedback`。
  Future<FeedbackAck> submit(FeedbackBatch batch);
}

/// 资产（音频 / 图片）获取与本地磁盘缓存，缓存键为 `sha256`。
abstract interface class AssetRepository {
  /// 已缓存时同步返回本地文件路径，否则返回 null。
  String? cachedPath(String sha256);

  /// 下载（若未缓存）并返回本地文件路径；同一 sha256 并发调用只下载一次。
  Future<String> fetch(AssetRef asset);

  /// 更新当前窗口钉住的资产集合（容量淘汰时跳过钉住的文件）。
  void setPinned(Iterable<String> sha256s);

  /// 将资产 URL 解析为绝对地址（`/` 开头的相对路径拼接服务端 base URL）。
  Uri resolveUrl(AssetRef asset);
}

/// 会话与偏好设置的本地持久化。
abstract interface class SessionStore {
  /// 读取已保存的会话。
  Session? loadSession();

  /// 保存会话。
  Future<void> saveSession(Session session);

  /// 清除会话（登出）。
  Future<void> clearSession();

  /// 读取只用于撤销的凭据；不得恢复为当前会话。
  List<Session> loadPendingRevocations();

  /// 完整替换待撤销集合，独立于当前会话清除。
  Future<void> savePendingRevocations(List<Session> sessions);

  /// 读取设置。
  AppSettings loadSettings();

  /// 保存设置。
  Future<void> saveSettings(AppSettings settings);

  /// 读取（不存在则生成并保存）客户端安装 ID。
  String clientId();

  /// 上次使用的自托管服务器地址。
  String? lastServerUrl();

  /// 保存上次使用的自托管服务器地址。
  Future<void> saveLastServerUrl(String url);

  /// 读取服务端与账户对应的学习禁读标记。
  bool cachedStudyDenied(AccountScope scope);

  /// 撤回前持久化禁读，直到服务端确认当前政策已接受。
  Future<void> saveCachedStudyDecision(AccountScope scope, {required bool denied});

  /// 读取最近一次缓存的信息流首页快照（用于断网离线恢复）。
  FeedSnapshot? loadCachedFeedPage({required AccountScope scope, String? deckId, int? limit});

  /// 最近在本机作答的卡片及作答时间；重新打开快照时不再出现。
  Map<String, DateTime> loadAnsweredCards(AccountScope scope);

  /// 覆盖保存最近作答的卡片。
  Future<void> saveAnsweredCards(AccountScope scope, Map<String, DateTime> answered);

  /// 清除此账户的所有信息流快照，保留反馈队列与其他账户数据。
  Future<void> eraseCachedData(AccountScope scope);

  /// 保存最近一次拉取的信息流首页快照。
  Future<void> saveCachedFeedPage(
    FeedPage page, {
    required AccountScope scope,
    required DateTime acquiredAt,
    String? deckId,
    int? limit,
  });
}

/// 埋点待上报队列的本地持久化。
abstract interface class FeedbackQueueStore {
  /// 读取全部待上报项。
  Future<List<QueuedFeedback>> load();

  /// 覆盖保存全部待上报项。
  Future<void> save(List<QueuedFeedback> items);
}

/// 可选缓存状态及失效通知；下载完成尚未通过完整性验证时不暴露路径。
abstract interface class AssetReadinessSource {
  AudioReadiness? assetStage(String digest);
  Stream<String> get invalidatedAssets;
}
