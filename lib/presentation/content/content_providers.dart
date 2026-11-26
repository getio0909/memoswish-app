/// 内容会话与学习快照的最小组合点。
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/content_repository.dart';
import '../../data/storage/prefs_stores.dart';
import '../../domain/repositories/content_repository.dart';
import '../providers.dart';

final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  final api = ref.watch(apiProvider);
  final scope = ref.watch(accountScopeProvider);
  if (api == null || scope == null) throw StateError('No authoring session');
  final resources = ref.read(sessionResourcesProvider);
  final prefs = ref.read(sharedPreferencesProvider);
  final prefix = ref.read(editionProvider).preferencePrefix;
  final repository = ApiContentRepository(
    api,
    onMutation: () async {
      if (!ref.mounted || ref.read(accountScopeProvider) != scope) return;
      await ref.read(feedSnapshotStoreProvider).retire();
      await PrefsSessionStore(prefs, prefix: prefix).eraseCachedData(scope);
      if (ref.mounted && ref.read(accountScopeProvider) == scope) {
        ref.invalidate(feedSnapshotStoreProvider);
      }
    },
  );
  resources.register(repository.retire);
  ref.onDispose(() {
    resources.unregister(repository.retire);
    unawaited(repository.retire());
  });
  return repository;
});
