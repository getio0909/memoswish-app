import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/logging.dart';
import '../../data/api/api_repositories.dart';
import '../../data/api/memoswish_api.dart';
import '../../data/cache/asset_disk_cache.dart';
import '../../data/storage/prefs_stores.dart';
import '../../domain/domain.dart';
import '../connect/connect_controller.dart';
import '../content/content_providers.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';
import '../settings/server_info_provider.dart';

final communityAccountProvider = Provider<bool>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null || !session.isOpaque || session.isAccountOnly) return false;
  final version = session.serverInfo.protocolVersion.split('.');
  return session.serverInfo.protocolMajor == 2 && (int.tryParse(version.elementAtOrNull(1) ?? '') ?? 0) >= 23;
});

Future<bool> _discoverCardReports(MemoswishApiFactory factory, String server) async {
  final api = factory(server);
  try {
    final info = await api.serverInfo();
    return info.protocolMajor == AppConfig.supportedProtocolMajor && info.communityCardReports == true;
  } finally {
    api.close();
  }
}

final guestCardReportsProvider = FutureProvider.autoDispose<bool>((ref) async {
  final server = ref.watch(publicServerUrlProvider);
  return server != null && await _discoverCardReports(ref.watch(apiFactoryProvider), server);
}, retry: (_, _) => null);

final communityCardReportsProvider = FutureProvider.autoDispose<bool>((ref) async {
  if (!ref.watch(communityAccountProvider) || ref.watch(studyAccessProvider) != StudyAccess.confirmed) return false;
  final server = ref.watch(sessionProvider)!.baseUrl;
  return _discoverCardReports(ref.watch(apiFactoryProvider), server);
}, retry: (_, _) => null);

final communityForkLookupProvider = Provider<bool>((ref) {
  if (!ref.watch(communityAccountProvider)) return false;
  final version = ref.watch(sessionProvider)!.serverInfo.protocolVersion.split('.');
  return (int.tryParse(version.elementAtOrNull(1) ?? '') ?? 0) >= 26;
});

final communityForkUpdatesProvider = Provider<bool>(
  (ref) => ref.watch(communityForkLookupProvider) && ref.watch(sessionProvider)?.user?.role == 'owner',
);

typedef CommunityCopyLookup = ({String publicDeckId, String? deckId});

final currentCommunityForkProvider = FutureProvider.autoDispose.family<CommunityForkReceipt?, CommunityCopyLookup>((
  ref,
  key,
) {
  ref.watch(communityRevisionProvider);
  return ref.watch(communityRepositoryProvider).currentFork(key.publicDeckId, deckId: key.deckId);
}, retry: (_, _) => null);

final communityRepositoryProvider = Provider<CommunityRepository>(
  (ref) => CommunityRepository(ref.watch(apiProvider)!),
);

final guestServerInfoProvider = FutureProvider.autoDispose<ServerInfo>((ref) {
  final api = ref.watch(apiFactoryProvider)(ref.watch(publicServerUrlProvider)!);
  ref.onDispose(api.close);
  return api.serverInfo();
}, retry: (_, _) => null);

final guestRepositoryProvider = Provider.autoDispose<CommunityRepository>((ref) {
  final api = ref.watch(apiFactoryProvider)(ref.watch(publicServerUrlProvider)!);
  ref.onDispose(api.close);
  return CommunityRepository(api);
});

/// 访客录音与各账户缓存分开，并按服务器隔离。
final guestAssetRepositoryProvider = Provider<AssetRepository>((ref) {
  final server = ref.watch(publicServerUrlProvider);
  if (server == null) throw StateError('No public community server');
  final api = ref.watch(apiFactoryProvider)(server);
  final root = ref.watch(assetCacheDirectoryProvider);
  final identity = crypto.sha256.convert(utf8.encode(server));
  final cache = AssetDiskCache(api: api, directory: Directory('${root.path}/community-guest/$identity'));
  ref.onDispose(() {
    api.close();
    unawaited(cache.retire());
  });
  return cache;
});

final communityPreferenceProvider = AsyncNotifierProvider.autoDispose<CommunityPreference, bool>(
  CommunityPreference.new,
  retry: (_, _) => null,
);

class CommunityPreference extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    if (!ref.watch(communityAccountProvider) || ref.watch(studyAccessProvider) != StudyAccess.confirmed) return true;
    return (await ref.watch(communityRepositoryProvider).preferences()).onlyOwnKnowledge;
  }

  Future<void> save(bool value) async {
    if (state.isLoading) return;
    final session = ref.read(sessionProvider);
    final repo = ref.read(communityRepositoryProvider);
    state = const AsyncLoading();
    try {
      final result = await repo.setPreferences(value);
      if (ref.mounted && identical(session, ref.read(sessionProvider))) {
        state = AsyncData(result.onlyOwnKnowledge);
      }
    } catch (error, stack) {
      if (ref.mounted && identical(session, ref.read(sessionProvider))) state = AsyncError(error, stack);
    }
  }
}

final communityVisibleProvider = Provider<bool>(
  (ref) =>
      ref.watch(communityAccountProvider) &&
      ref.watch(studyAccessProvider) == StudyAccess.confirmed &&
      ref.watch(communityPreferenceProvider).asData?.value == false,
);

enum CommunityAction { save, add, follow, unfollow, publish, agent, catalog, detail, reportCard }

typedef GuestIntent = ({String server, CommunityAction action, String? deckId, int? version, String? cardId});

class PendingCommunityIntent extends Notifier<GuestIntent?> {
  @override
  GuestIntent? build() => null;
  void set(GuestIntent? value) => state = value;
  GuestIntent? take() {
    final value = state;
    state = null;
    return value;
  }
}

final pendingCommunityIntentProvider = NotifierProvider<PendingCommunityIntent, GuestIntent?>(
  PendingCommunityIntent.new,
);

class CommunityStudySelection extends Notifier<({Session session, String deckId})?> {
  @override
  ({Session session, String deckId})? build() => null;

  void select(Session session, String deckId) {
    state = (session: session, deckId: deckId);
    state = null;
  }
}

final communityStudySelectionProvider = NotifierProvider<CommunityStudySelection, ({Session session, String deckId})?>(
  CommunityStudySelection.new,
);

class CommunityRevision extends Notifier<int> {
  @override
  int build() => 0;
  void changed() => state++;
}

/// 本人加入或更新的副本变化时递增；公开目录没有变化，列表不必重新加载。
final communityCopyRevisionProvider = NotifierProvider<CommunityRevision, int>(CommunityRevision.new);

/// 目录的多选状态；null 表示不在选择。换搜索或筛选时保留已选的卡组。
class CatalogSelection extends Notifier<Map<String, PublicDeckSummary>?> {
  @override
  Map<String, PublicDeckSummary>? build() {
    ref.watch(accountScopeProvider);
    return null;
  }

  void start([PublicDeckSummary? first]) => state = first == null ? {} : {first.publicDeckId: first};
  void clear() => state = null;

  /// 没能加入的卡组保持选中，加入期间退出过选择也一样，方便直接再试。
  void keep(Iterable<PublicDeckSummary> decks) =>
      state = {...?state, for (final deck in decks) deck.publicDeckId: deck};

  void toggle(PublicDeckSummary deck) {
    final id = deck.publicDeckId;
    final current = state ?? const {};
    state = current.containsKey(id) ? {...current}.withoutKey(id) : {...current, id: deck};
  }

  void remove(String id) {
    final current = state;
    if (current != null) state = {...current}.withoutKey(id);
  }
}

extension on Map<String, PublicDeckSummary> {
  Map<String, PublicDeckSummary> withoutKey(String id) => this..remove(id);
}

final catalogSelectionProvider = NotifierProvider<CatalogSelection, Map<String, PublicDeckSummary>?>(
  CatalogSelection.new,
);

typedef CommunityRemoval = ({String? publicDeckId, String? publicAuthorId});

/// 刚隐藏、屏蔽或撤展的内容；已打开的列表原地移除，不等待重新读取。
class CommunityRemovals extends Notifier<CommunityRemoval?> {
  @override
  CommunityRemoval? build() => null;

  void deck(String publicDeckId) => _notify((publicDeckId: publicDeckId, publicAuthorId: null));
  void author(String publicAuthorId) => _notify((publicDeckId: null, publicAuthorId: publicAuthorId));

  void _notify(CommunityRemoval removal) {
    state = removal;
    state = null;
  }
}

final communityRemovalsProvider = NotifierProvider<CommunityRemovals, CommunityRemoval?>(CommunityRemovals.new);

final communityRevisionProvider = NotifierProvider<CommunityRevision, int>(CommunityRevision.new);

final subscriptionsProvider = FutureProvider.autoDispose<Map<String, CommunitySubscriptionEntry>>((ref) async {
  final repo = ref.watch(communityRepositoryProvider);
  final entries = <String, CommunitySubscriptionEntry>{};
  final seen = <String>{};
  String? cursor;
  do {
    final page = await repo.subscriptions(cursor: cursor);
    for (final item in page.items) {
      entries[item.deck.publicDeckId] = item;
    }
    cursor = page.nextCursor;
    if (cursor != null && !seen.add(cursor)) throw const FormatException('Repeated subscription cursor');
  } while (cursor != null && ref.mounted);
  return entries;
});

typedef CommunityCopy = ({String deckId, int version});

final communityCopiesProvider = NotifierProvider<CommunityCopies, Map<String, CommunityCopy>>(CommunityCopies.new);

class CommunityCopies extends Notifier<Map<String, CommunityCopy>> {
  @override
  Map<String, CommunityCopy> build() {
    ref.watch(accountScopeProvider);
    return const {};
  }

  void remember(CommunityForkReceipt receipt) {
    final id = receipt.publicDeckId;
    if ((state[id]?.version ?? 0) <= receipt.publicVersion) {
      state = {...state, id: (deckId: receipt.deckId, version: receipt.publicVersion)};
    }
  }
}

final communityVersionNoticesProvider = NotifierProvider<CommunityVersionNotices, int>(CommunityVersionNotices.new);

class CommunityVersionNotices extends Notifier<int> {
  @override
  int build() => 0;

  PrefsSessionStore get _store => PrefsSessionStore(ref.read(sharedPreferencesProvider));

  int acknowledged(AccountScope? scope, String id) =>
      scope == null ? 0 : _store.acknowledgedCommunityVersion(scope, id);

  Future<void> acknowledge(AccountScope? scope, String id, int version) async {
    if (scope == null || scope != ref.read(accountScopeProvider) || version <= acknowledged(scope, id)) return;
    final saved = _store.acknowledgeCommunityVersion(scope, id, version);
    state++;
    try {
      await saved;
    } catch (_) {
      const Logger('community').warning('Could not persist community version notice');
    }
  }
}

/// 本人在当前源工作区的公开作者 ID，用于在预览中识别自己的作品；只有可发布的角色读取。
final ownCommunityAuthorProvider = FutureProvider.autoDispose<String?>((ref) async {
  if (!ref.watch(communityAccountProvider) || !{'owner', 'admin'}.contains(ref.watch(sessionProvider)?.user?.role)) {
    return null;
  }
  ref.watch(communityRevisionProvider);
  return (await ref.watch(communityRepositoryProvider).profile()).author?.publicAuthorId;
}, retry: (_, _) => null);

final publicSourceProvider = FutureProvider.autoDispose.family<PublicDeckDetail, String>((ref, id) {
  ref.watch(communityRevisionProvider);
  return ref.watch(communityRepositoryProvider).detail(id);
}, retry: (_, _) => null);

/// 已公开的卡组；旧服务端不能列出时为空。
final publishedDecksProvider = FutureProvider.autoDispose<List<PublishedDeck>?>((ref) async {
  ref.watch(communityRevisionProvider);
  if (ref.watch(currentServerInfoProvider)?.supportsPublishedDecks != true) return null;
  return ref.watch(communityRepositoryProvider).published();
}, retry: (_, _) => null);

/// 自己公开的作品对应的原卡组，用来直接打开学习。原卡组删掉后不再出现，照常可以加入。
final ownSourceDecksProvider = FutureProvider.autoDispose<Map<String, String>>((ref) async {
  final published = await ref.watch(publishedDecksProvider.future);
  if (published == null || published.isEmpty) return const {};
  final existing = {for (final deck in await ref.watch(contentRepositoryProvider).decks()) deck.id};
  return {
    for (final deck in published)
      if (existing.contains(deck.sourceDeckId)) deck.publicDeckId: deck.sourceDeckId,
  };
}, retry: (_, _) => null);
