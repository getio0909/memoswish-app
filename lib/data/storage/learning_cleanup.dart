/// 关闭范围的墓碑同时驱动旧 preferences、资产与导出副本的启动恢复。
library;

import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/edition.dart';
import '../../domain/entities/account_scope.dart';
import 'learning_database.dart';
import 'prefs_stores.dart';

class LearningCleanup {
  const LearningCleanup({
    required this.database,
    required this.prefs,
    required this.edition,
    required this.assets,
    required this.eraseExport,
  });
  final LearningDatabase database;
  final SharedPreferences prefs;
  final EditionConfiguration edition;
  final Directory assets;
  final Future<void> Function(AccountScope) eraseExport;
  Future<void> resume() async {
    final rows = await (await database.database).query('scopes', where: 'closed=1 AND external_cleanup=1');
    for (final row in rows) {
      final scope = AccountScope.fromEncoding(row['scope'] as String);
      await PrefsSessionStore(prefs, prefix: edition.preferencePrefix).eraseCachedData(scope);
      await PrefsFeedbackQueueStore(prefs, scope: scope, prefix: edition.preferencePrefix).erase();
      final directory = Directory('${assets.path}/scoped-v2/${scopeKey(scope)}');
      if (await FileSystemEntity.type(directory.path, followLinks: false) == FileSystemEntityType.directory) {
        await directory.delete(recursive: true);
      }
      await eraseExport(scope);
      await PrefsScopeRegistry(prefs, prefix: edition.preferencePrefix).forget(scope);
      await database.finishExternalCleanup(scope);
    }
  }
}
