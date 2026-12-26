part of 'memoswish_api.dart';

/// 与同一实例和凭据世代绑定，访客使用独立的无凭据客户端。
class CommunityRepository {
  CommunityRepository(this._api);
  final MemoswishApi _api;

  /// `preferredLanguage` 自协议 2.36 起可用；旧服务端以 400 拒绝。
  Future<AnonymousCommunityFeed> anonymousFeed({String? cursor, String? preferredLanguage}) async {
    if (_api.authHeaders.isNotEmpty) throw StateError('Anonymous feed requires an anonymous client');
    return AnonymousCommunityFeed.fromJson(
      asJsonMap(
        await _api._get(
          'v1/community/feed',
          query: AnonymousCommunityFeedQuery(
            cursor: cursor,
            limit: AppConfig.feedPageLimit,
            preferredCommunityLanguage: preferredLanguage,
          ).toJson(),
        ),
      ),
    );
  }

  /// 2.38 之前的服务端只有混排页先复习到期的卡片；社区预览由调用方去掉。
  Future<FeedPage> mixedFeed(FeedQuery query) async => CommunityFeedPage(
    MixedFeedPage.fromJson(
      asJsonMap(await _api._get('v1/feed', query: {...query.toJson(), 'include_community': true})),
    ),
  );

  /// 只浏览社区预览，不含本人的卡片，也不产生复习；自协议 2.38 起可用。
  Future<FeedPage> discoverFeed({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? preferredLanguage,
  }) async {
    final query = FeedQuery(
      mode: 'discover',
      includeCommunity: true,
      sessionId: sessionId,
      cursor: cursor,
      requestId: requestId,
      limit: limit,
      preferredCommunityLanguage: preferredLanguage,
    );
    return CommunityFeedPage(MixedFeedPage.fromJson(asJsonMap(await _api._get('v1/feed', query: query.toJson()))));
  }

  Future<AccountFeedPreferences> preferences() async =>
      AccountFeedPreferences.fromJson(asJsonMap(await _api._get('v1/me/feed-preferences')));

  Future<AccountFeedPreferences> setPreferences(bool onlyOwn) async => AccountFeedPreferences.fromJson(
    asJsonMap(
      await _api._write(
        'PATCH',
        'v1/me/feed-preferences',
        AccountFeedPreferenceUpdate(onlyOwnKnowledge: onlyOwn).toJson(),
      ),
    ),
  );

  Future<PublicCatalogPage> catalog(PublicCatalogQuery query, {CancelToken? cancelToken}) async =>
      PublicCatalogPage.fromJson(
        asJsonMap(await _api._get('v1/community/decks', query: query.toJson(), cancelToken: cancelToken)),
      );
  Future<PublicCatalogPage> search(
    String q, {
    String? language,
    String? tag,
    String? difficulty,
    String? cursor,
    int? limit,
    CancelToken? cancelToken,
  }) => catalog(
    PublicCatalogQuery(q: q, language: language, tag: tag, difficulty: difficulty, cursor: cursor, limit: limit),
    cancelToken: cancelToken,
  );

  Future<PublicDeckDetail> detail(String id) async =>
      PublicDeckDetail.fromJson(asJsonMap(await _api._get('v1/community/decks/${Uri.encodeComponent(id)}')));
  Uri shareLink(String id) => _api.resolve('c/${Uri.encodeComponent(id)}');

  Future<CommunityForkReceipt> fork(CommunityFork command) async =>
      CommunityForkReceipt.fromJson(asJsonMap(await _api._post('v1/community/forks', command.toJson())));
  Future<CommunityForkReceipt?> currentFork(String id, {String? deckId}) async {
    final raw = await _api._get('v1/community/forks/${Uri.encodeComponent(id)}', query: {'deck_id': ?deckId});
    return raw == null ? null : CommunityForkReceipt.fromJson(asJsonMap(raw));
  }

  Future<CommunityForkDiff> forkDiff(CommunityForkUpdate command, {String? cursor}) async => CommunityForkDiff.fromJson(
    asJsonMap(
      await _api._get(
        'v1/community/fork-diff',
        query: CommunityForkDiffQuery(
          command.deckId,
          command.publicDeckId,
          command.publicVersion,
          cursor: cursor,
        ).toJson()..removeWhere((_, value) => value == null),
      ),
    ),
  );

  Future<CommunityForkOverlap> forkOverlap(CommunityFork command) async =>
      CommunityForkOverlap.fromJson(asJsonMap(await _api._get('v1/community/fork-overlap', query: command.toJson())));

  Future<CommunityForkUpdateReceipt> updateFork(CommunityForkUpdate command) async =>
      CommunityForkUpdateReceipt.fromJson(asJsonMap(await _api._post('v1/community/fork-updates', command.toJson())));

  Future<CommunitySubscriptionsPage> subscriptions({String? cursor}) async => CommunitySubscriptionsPage.fromJson(
    asJsonMap(await _api._get('v1/community/subscriptions', query: {'cursor': ?cursor})),
  );
  Future<void> subscribe(CommunitySubscription command) async {
    await _api._write('PUT', 'v1/community/subscription', command.toJson());
  }

  Future<void> hide(CommunityHide command) async {
    await _api._write('PUT', 'v1/community/hidden-deck', command.toJson());
  }

  Future<void> block(CommunityBlock command) async {
    await _api._write('PUT', 'v1/community/blocked-author', command.toJson());
  }

  /// 只返回本人保存的不透明 ID；撤展或下架后仍可用 `hidden: false` 取消隐藏。
  Future<CommunityHiddenDecksPage> hiddenDecks({String? cursor}) async => CommunityHiddenDecksPage.fromJson(
    asJsonMap(await _api._get('v1/community/hidden-decks', query: CommunityListQuery(cursor: cursor).toJson())),
  );

  /// 只返回本人保存的不透明作者 ID；用 `blocked: false` 解除屏蔽。
  Future<CommunityBlockedAuthorsPage> blockedAuthors({String? cursor}) async => CommunityBlockedAuthorsPage.fromJson(
    asJsonMap(await _api._get('v1/community/blocked-authors', query: CommunityListQuery(cursor: cursor).toJson())),
  );

  Future<void> report(CommunityReport command) async {
    await _api._post('v1/community/reports', command.toJson());
  }

  Future<CommunityCardReportsPage> ownerCardReports({String? cursor, int? limit}) async =>
      CommunityCardReportsPage.fromJson(
        asJsonMap(await _api._get('v1/community/owner/card-reports', query: {'cursor': ?cursor, 'limit': ?limit})),
      );

  Future<CommunityAuthorProfile> profile() async =>
      CommunityAuthorProfile.fromJson(asJsonMap(await _api._get('v1/community/author-profile')));
  Future<void> rememberAuthor(String pseudonym) async {
    await _api._write(
      'PATCH',
      'v1/community/author-profile',
      CommunityAuthorProfileUpdate(pseudonym: pseudonym).toJson(),
    );
  }

  Future<List<CommunityProposalPreview>> pending() async =>
      asJsonList(await _api._get('v1/community/proposals'))
          .map((v) => CommunityProposalPreview.fromJson(asJsonMap(v)))
          .toList();

  /// 本人公开、目前仍可见的卡组；仅在服务端声明 `published-decks-v1` 时可用。
  Future<List<PublishedDeck>> published() async =>
      asJsonList(await _api._get('v1/community/published')).map((v) => PublishedDeck.fromJson(asJsonMap(v))).toList();
  Future<CommunityProposalPreview> propose(CommunityProposalRequest request) async =>
      CommunityProposalPreview.fromJson(asJsonMap(await _api._post('v1/community/proposals', request.toJson())));
  Future<PublicDeckDetail> approve(CommunityApproval approval) async =>
      PublicDeckDetail.fromJson(asJsonMap(await _api._post('v1/community/approvals', approval.toJson())));

  /// 本人拒绝暂存提案，服务端删除预览；已批准的提案不受影响。
  Future<void> discardProposal(String proposalId) async {
    await _api._delete('v1/community/proposals/${Uri.encodeComponent(proposalId)}');
  }

  /// 以期望版本撤展，版本已变化时服务端返回冲突且不改变目录。
  Future<void> unpublish(CommunityUnpublish command) async {
    await _api._post('v1/community/unpublish', command.toJson());
  }
}
