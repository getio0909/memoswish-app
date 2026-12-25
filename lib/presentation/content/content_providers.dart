/// 内容会话与学习快照的最小组合点。
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/api/content_repository.dart';
import '../../data/storage/deck_files.dart';
import '../../data/storage/prefs_stores.dart';
import '../../domain/ports/study_backup.dart';
import '../../domain/repositories/content_repository.dart';
import '../providers.dart';

final contentRepositoryProvider = Provider<ContentRepository>((ref) => ref.watch(_apiContentRepositoryProvider));

/// 备份与内容管理共用一个会话实例；测试分别替换。
final studyBackupRepositoryProvider = Provider<StudyBackupRepository>(
  (ref) => ref.watch(_apiContentRepositoryProvider),
);

final _apiContentRepositoryProvider = Provider<ApiContentRepository>((ref) {
  final api = ref.watch(apiProvider);
  final scope = ref.watch(accountScopeProvider);
  if (api == null || scope == null) throw StateError('No authoring session');
  final resources = ref.read(sessionResourcesProvider);
  final prefs = ref.read(sharedPreferencesProvider);
  final repository = ApiContentRepository(
    api,
    supportsProgress: ref.watch(sessionProvider)?.serverInfo.supportsStudyProgress ?? false,
    onMutation: () async {
      if (!ref.mounted || ref.read(accountScopeProvider) != scope) return;
      await ref.read(feedSnapshotStoreProvider).retire();
      await PrefsSessionStore(prefs).eraseCachedData(scope);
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

/// 卡组文件的系统选择与分享；会话结束时删除留在分享目录中的导出副本。
final deckFileTransferProvider = Provider<DeckFileTransfer>((ref) => ref.watch(_systemDeckFilesProvider));
final backupFilesProvider = Provider<BackupFiles>((ref) => ref.watch(_systemDeckFilesProvider));

final _systemDeckFilesProvider = Provider<SystemDeckFileTransfer>((ref) {
  // 续期会退役旧实例但账户范围不变，因此按会话重建。
  ref.watch(sessionProvider);
  final transfer = SystemDeckFileTransfer(
    shareFile: (path) async {
      if (Platform.isLinux) return saveDeckExportCopy(path);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1)),
      );
      return true;
    },
  );
  final resources = ref.read(sessionResourcesProvider);
  resources.register(transfer.erase);
  ref.onDispose(() {
    resources.unregister(transfer.erase);
    unawaited(transfer.erase().catchError((Object _) {}));
  });
  return transfer;
});
