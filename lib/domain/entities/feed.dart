/// 信息流与预加载清单协议模型（镜像 `memoswish-protocol/src/feed.rs`）。
library;

import '../../core/json.dart';
import 'card.dart';
import 'community.dart';

/// 某张卡进入信息流的原因（可变奖赏机制的可观测性）。
enum FeedReason {
  /// FSRS 到期复习。
  due,

  /// 新卡。
  new_,

  /// 重点卡强化。
  reinforce,

  /// 可变奖赏惊喜卡。
  surprise;

  /// 协议字符串。
  String get wire => this == FeedReason.new_ ? 'new' : name;

  /// 从协议字符串解析；未知值回退为 [new_]。
  static FeedReason fromWire(String? value) =>
      FeedReason.values.firstWhere((e) => e.wire == value, orElse: () => FeedReason.new_);
}

/// 信息流中的一项。
class FeedItem {
  /// 构造信息流项。
  const FeedItem({
    required this.slot,
    required this.reason,
    required this.card,
    this.deliveryId,
    this.retrievability,
    this.communityReportTarget,
    this.lapses = 0,
  });

  /// 从 JSON 解析。
  factory FeedItem.fromJson(JsonMap json) => FeedItem(
    slot: json.reqInt('slot'),
    reason: FeedReason.fromWire(json.optString('reason')),
    card: json.reqObject('card', LearnCard.fromJson),
    deliveryId: json.optString('delivery_id'),
    retrievability: json.optDouble('retrievability'),
    communityReportTarget: json.optObject('community_report_target', CommunityCardTarget.fromJson),
    lapses: json['lapses'] == null ? 0 : json.reqInt('lapses'),
  );

  /// 会话内全局递增序号，埋点必须原样回传。
  final int slot;

  /// 入流原因。
  final FeedReason reason;

  /// 卡片。
  final LearnCard card;

  /// 服务端对当前投递修订核验的逐卡报告目标。
  final CommunityCardTarget? communityReportTarget;

  /// 记住后又忘记的次数；旧服务端不提供，按 0 处理。
  final int lapses;

  /// FSRS 可提取度（可选）。
  final double? retrievability;

  /// 服务端投递身份；旧缓存缺省为空。
  final String? deliveryId;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{'card': card.toJson(), 'reason': reason.wire, 'slot': slot};
    putIfNotNull(map, 'retrievability', retrievability);
    putIfNotNull(map, 'delivery_id', deliveryId);
    putIfNotNull(map, 'community_report_target', communityReportTarget?.toJson());
    if (lapses > 0) map['lapses'] = lapses;
    return map;
  }
}

/// 预加载清单中的一项。
class PrefetchEntry {
  /// 构造预加载项。
  const PrefetchEntry({required this.slot, required this.cardId, required this.priority, required this.assets});

  /// 从 JSON 解析。
  factory PrefetchEntry.fromJson(JsonMap json) => PrefetchEntry(
    slot: json.reqInt('slot'),
    cardId: json.reqString('card_id'),
    priority: json.reqInt('priority'),
    assets: json.objectList('assets', AssetRef.fromJson),
  );

  /// 对应的信息流 slot。
  final int slot;

  /// 卡片 ID。
  final String cardId;

  /// 优先级（越小越先下载）。
  final int priority;

  /// 需要下载的资产。
  final List<AssetRef> assets;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'assets': assets.map((a) => a.toJson()).toList(),
    'card_id': cardId,
    'priority': priority,
    'slot': slot,
  };
}

/// 预加载清单（Pre-fetch Manifest）。
class PrefetchManifest {
  /// 构造清单。
  const PrefetchManifest({
    required this.windowBefore,
    required this.windowAfter,
    required this.entries,
    this.expiresAt,
  });

  /// 从 JSON 解析。
  factory PrefetchManifest.fromJson(JsonMap json) => PrefetchManifest(
    windowBefore: json.reqInt('window_before'),
    windowAfter: json.reqInt('window_after'),
    entries: json.objectList('entries', PrefetchEntry.fromJson),
    expiresAt: json.optDateTime('expires_at'),
  );

  /// 建议向前保留的卡片数。
  final int windowBefore;

  /// 建议向后预加载的卡片数。
  final int windowAfter;

  /// 预加载项。
  final List<PrefetchEntry> entries;

  /// 过期时间（可选）。
  final DateTime? expiresAt;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{
      'entries': entries.map((e) => e.toJson()).toList(),
      'window_after': windowAfter,
      'window_before': windowBefore,
    };
    putIfNotNull(map, 'expires_at', expiresAt == null ? null : formatRfc3339(expiresAt!));
    return map;
  }
}

/// 本页之后还有多少可学；已发到手机但还没有上传答案的卡片不计入。
class StudyProgress {
  const StudyProgress({
    required this.due,
    required this.fresh,
    required this.practice,
    this.nextDueAt,
    this.later = 0,
    this.lastReviewAt,
  });

  factory StudyProgress.fromJson(JsonMap json) => StudyProgress(
    due: json.reqInt('due'),
    fresh: json.reqInt('new'),
    practice: json.reqInt('practice'),
    nextDueAt: json['next_due_at'] == null ? null : json.reqDateTime('next_due_at'),
    later: json['later'] == null ? 0 : json.reqInt('later'),
    lastReviewAt: json['last_review_at'] == null ? null : json.reqDateTime('last_review_at'),
  );

  final int due;

  /// 今天还能学的新卡，已按每日上限计算。
  final int fresh;

  /// 尚未到期、可以提前练习的卡片。
  final int practice;
  final DateTime? nextDueAt;

  /// 已经到期、但超出今天复习名额而留到以后的卡片，自协议 2.43 起提供。
  final int later;

  /// 最近一次复习的时间；从没学过或服务端早于协议 2.43 时为空。
  final DateTime? lastReviewAt;

  JsonMap toJson() => {
    'due': due,
    'new': fresh,
    'practice': practice,
    if (nextDueAt != null) 'next_due_at': formatRfc3339(nextDueAt!),
    if (later > 0) 'later': later,
    if (lastReviewAt != null) 'last_review_at': formatRfc3339(lastReviewAt!),
  };
}

/// `GET /v1/feed` 响应。
class FeedPage {
  /// 构造信息流页。
  const FeedPage({
    required this.sessionId,
    required this.items,
    required this.nextCursor,
    required this.prefetch,
    required this.generatedAt,
    this.mode,
    this.policyVersion,
    this.progress,
  });

  /// 从 JSON 解析。
  factory FeedPage.fromJson(JsonMap json) => FeedPage(
    sessionId: json.reqString('session_id'),
    items: json.objectList('items', FeedItem.fromJson),
    nextCursor: json.reqString('next_cursor'),
    prefetch: json.reqObject('prefetch', PrefetchManifest.fromJson),
    generatedAt: json.reqDateTime('generated_at'),
    mode: json.optString('mode'),
    policyVersion: json.optString('policy_version'),
    progress: json['progress'] == null ? null : json.reqObject('progress', StudyProgress.fromJson),
  );

  /// 换成另一组卡片，保留会话与清单；预加载清单只留下仍在页内的卡片。
  FeedPage withItems(List<FeedItem> items, {List<PrefetchEntry>? entries}) {
    final slots = items.map((item) => item.slot).toSet();
    return FeedPage(
      sessionId: sessionId,
      items: items,
      nextCursor: nextCursor,
      prefetch: PrefetchManifest(
        windowBefore: prefetch.windowBefore,
        windowAfter: prefetch.windowAfter,
        entries: [
          for (final entry in entries ?? prefetch.entries)
            if (slots.contains(entry.slot)) entry,
        ],
        expiresAt: prefetch.expiresAt,
      ),
      generatedAt: generatedAt,
      mode: mode,
      policyVersion: policyVersion,
      progress: progress,
    );
  }

  /// 刷流会话 ID（翻页与埋点需回传）。
  final String sessionId;

  /// 卡片项。
  final List<FeedItem> items;

  /// 下一页游标。
  final String nextCursor;

  /// 预加载清单。
  final PrefetchManifest prefetch;

  /// 生成时间。
  final DateTime generatedAt;

  /// 未知模式原样保存；调用方仅将 learning 视为可归因页。
  final String? mode;

  /// 发放策略的不可变指纹。
  final String? policyVersion;

  /// 只在学习与练习模式返回；为空表示服务端没有终点的旧信息流。
  final StudyProgress? progress;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    if (mode != null) 'mode': mode,
    if (policyVersion != null) 'policy_version': policyVersion,
    if (progress != null) 'progress': progress!.toJson(),
    'generated_at': formatRfc3339(generatedAt),
    'items': items.map((i) => i.toJson()).toList(),
    'next_cursor': nextCursor,
    'prefetch': prefetch.toJson(),
    'session_id': sessionId,
  };
}

/// 信息流请求；首次身份由调用方在发送前生成并在重试时保留。
class FeedQuery {
  const FeedQuery({
    this.includeCommunity,
    this.preferredCommunityLanguage,
    this.mode,
    this.sessionId,
    this.cursor,
    this.requestId,
    this.limit,
    this.deckId,
    this.utcOffsetMinutes,
    this.reviewLimit,
  });

  factory FeedQuery.fromJson(JsonMap json) => FeedQuery(
    includeCommunity: json['include_community'] == null ? null : json.reqBool('include_community'),
    preferredCommunityLanguage: json.optString('preferred_community_language'),
    mode: json.optString('mode'),
    sessionId: json.optString('session_id'),
    cursor: json.optString('cursor'),
    requestId: json.optString('request_id'),
    limit: json['limit'] == null ? null : json.reqInt('limit'),
    deckId: json.optString('deck_id'),
    utcOffsetMinutes: json['utc_offset_minutes'] == null ? null : json.reqInt('utc_offset_minutes'),
    reviewLimit: json['review_limit'] == null ? null : json.reqInt('review_limit'),
  );

  final String? sessionId;
  final String? cursor;
  final String? requestId;
  final String? mode;
  final int? limit;
  final String? deckId;
  final bool? includeCommunity;
  final String? preferredCommunityLanguage;

  /// 按本地学习日（凌晨 4 点起）判断到期，自协议 2.40 起生效；旧服务端忽略它，仍精确到时刻。
  final int? utcOffsetMinutes;

  /// 今天最多复习多少张到期卡片，自协议 2.43 起只在学习队列生效。
  final int? reviewLimit;

  JsonMap toJson() {
    final map = <String, dynamic>{};
    putIfNotNull(map, 'session_id', sessionId);
    putIfNotNull(map, 'cursor', cursor);
    putIfNotNull(map, 'request_id', requestId);
    putIfNotNull(map, 'mode', mode);
    putIfNotNull(map, 'limit', limit);
    putIfNotNull(map, 'deck_id', deckId);
    putIfNotNull(map, 'include_community', includeCommunity);
    putIfNotNull(map, 'preferred_community_language', preferredCommunityLanguage);
    putIfNotNull(map, 'utc_offset_minutes', utcOffsetMinutes);
    putIfNotNull(map, 'review_limit', reviewLimit);
    return map;
  }
}

/// 学习统计（`GET /v1/stats` 与 MCP `learning_stats`）。
class LearningStats {
  /// 构造学习统计。
  const LearningStats({
    required this.totalCards,
    required this.seenCards,
    required this.dueCards,
    required this.starredCards,
    required this.averageRetrievability,
    required this.totalExposures,
  });

  /// 从 JSON 解析。
  factory LearningStats.fromJson(JsonMap json) => LearningStats(
    totalCards: json.reqInt('total_cards'),
    seenCards: json.reqInt('seen_cards'),
    dueCards: json.reqInt('due_cards'),
    starredCards: json.reqInt('starred_cards'),
    averageRetrievability: json.reqDouble('average_retrievability'),
    totalExposures: json.reqInt('total_exposures'),
  );

  /// 卡片总数。
  final int totalCards;

  /// 已学习卡片数。
  final int seenCards;

  /// 到期需复习卡片数。
  final int dueCards;

  /// 双击重点收藏卡片数。
  final int starredCards;

  /// 已学卡片的平均当前可提取率（0~1）。
  final double averageRetrievability;

  /// 累计曝光次数。
  final int totalExposures;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'average_retrievability': averageRetrievability,
    'due_cards': dueCards,
    'seen_cards': seenCards,
    'starred_cards': starredCards,
    'total_cards': totalCards,
    'total_exposures': totalExposures,
  };
}

/// 某个本地日期的数量。
class DailyCount {
  const DailyCount({required this.date, required this.count});

  factory DailyCount.fromJson(JsonMap json) => DailyCount(date: json.reqString('date'), count: json.reqInt('count'));

  /// 形如 `2026-12-24` 的本地日期。
  final String date;
  final int count;

  JsonMap toJson() => {'count': count, 'date': date};
}

/// `GET /v1/stats/activity` 响应，协议 2.37 起提供。
class LearningActivity {
  const LearningActivity({
    required this.today,
    required this.streakDays,
    required this.reviews,
    required this.upcoming,
  });

  factory LearningActivity.fromJson(JsonMap json) => LearningActivity(
    today: json.reqString('today'),
    streakDays: json.reqInt('streak_days'),
    reviews: json.objectList('reviews', DailyCount.fromJson),
    upcoming: json.objectList('upcoming', DailyCount.fromJson),
  );

  final String today;
  final int streakDays;

  /// 截至今天的逐日复习次数，从早到晚。
  final List<DailyCount> reviews;

  /// 从今天起逐日到期的卡片数。
  final List<DailyCount> upcoming;

  JsonMap toJson() => {
    'reviews': reviews.map((day) => day.toJson()).toList(),
    'streak_days': streakDays,
    'today': today,
    'upcoming': upcoming.map((day) => day.toJson()).toList(),
  };
}

/// `GET /v1/stats/activity` 查询参数。
class LearningActivityQuery {
  const LearningActivityQuery({this.days, this.utcOffsetMinutes, this.deckId});

  factory LearningActivityQuery.fromJson(JsonMap json) => LearningActivityQuery(
    days: json['days'] as int?,
    utcOffsetMinutes: json['utc_offset_minutes'] as int?,
    deckId: json.optString('deck_id'),
  );

  final int? days;
  final int? utcOffsetMinutes;
  final String? deckId;

  JsonMap toJson() => {'days': ?days, 'deck_id': ?deckId, 'utc_offset_minutes': ?utcOffsetMinutes};
}
