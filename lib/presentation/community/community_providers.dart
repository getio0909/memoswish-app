import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../connect/connect_controller.dart';
import '../providers.dart';

final communityAccountProvider = Provider<bool>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null || !session.isOpaque || session.isAccountOnly) return false;
  final version = session.serverInfo.protocolVersion.split('.');
  return session.serverInfo.protocolMajor == 2 && (int.tryParse(version.elementAtOrNull(1) ?? '') ?? 0) >= 23;
});

final communityRepositoryProvider = Provider<CommunityRepository>(
  (ref) => CommunityRepository(ref.watch(apiProvider)!),
);

final guestRepositoryProvider = Provider.autoDispose<CommunityRepository>((ref) {
  final api = ref.watch(apiFactoryProvider)(ref.watch(publicServerUrlProvider)!);
  ref.onDispose(api.close);
  return CommunityRepository(api);
});

final communityPreferenceProvider = AsyncNotifierProvider.autoDispose<CommunityPreference, bool>(
  CommunityPreference.new,
  retry: (_, _) => null,
);

class CommunityPreference extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    if (!ref.watch(communityAccountProvider)) return true;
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
  (ref) => ref.watch(communityAccountProvider) && ref.watch(communityPreferenceProvider).asData?.value == false,
);

enum CommunityAction { save, add, follow, unfollow, publish, agent, catalog, detail }

typedef GuestIntent = ({String server, CommunityAction action, String? deckId, int? version});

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

class CommunityRevision extends Notifier<int> {
  @override
  int build() => 0;
  void changed() => state++;
}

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
