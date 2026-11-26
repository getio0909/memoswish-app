/// 仅导入完整归属的 v2 封套；提交标记先于旧键清理。
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/json.dart';
import '../../domain/ports/learning_store.dart';
import 'learning_outbox.dart';
import 'prefs_stores.dart';

class LegacyFeedbackMigration {
  const LegacyFeedbackMigration(this.prefs, {this.prefix = '', this.remove});
  final Future<bool> Function(String)? remove;
  final SharedPreferences prefs;
  final String prefix;
  Future<void> migrate(SqlLearningOutbox store) async {
    final key = '${prefix}ltk.feedback_queue.v2.${scopeKey(store.scope)}';
    final raw = prefs.getString(key);
    if (raw == null) return;
    if (utf8.encode(raw).length > store.scopeBytes) throw const LearningStoreException(LearningStoreFailure.capacity);
    final digest = sha256.convert(utf8.encode(raw)).toString();
    await store.db.transaction((tx) async {
      await store.check(tx);
      final scopeRow = (await tx.query('scopes', where: 'scope=?', whereArgs: [store.scope.encoding])).single;
      if (scopeRow['legacy_closed'] == 1) return;
      final prior = await tx.query(
        'legacy_migrations',
        where: 'scope=? AND source_key=?',
        whereArgs: [store.scope.encoding, key],
      );
      if (prior.isNotEmpty) {
        if (prior.single['digest'] != digest) throw const LearningStoreException(LearningStoreFailure.conflict);
        return;
      }
      final data = asJsonMap(jsonDecode(raw));
      if (data['scope'] != store.scope.encoding || data['items'] is! List) {
        throw const FormatException('Legacy queue ownership mismatch');
      }
      if (asJsonList(data['items']).length > store.maxPending) {
        throw const LearningStoreException(LearningStoreFailure.capacity);
      }
      final items = asJsonList(data['items']).map((v) => decodeStoredFeedback(asJsonMap(v))).toList();
      for (final item in items) {
        await store.insert(tx, item.eventId, 'feedback', jsonEncode(item.toJson()));
      }
      await tx.insert('legacy_migrations', {'scope': store.scope.encoding, 'source_key': key, 'digest': digest});
    });
    // 再次检查原始来源，避免删除期间被外部旧 writer 改写的数据。
    if (prefs.getString(key) != raw) throw const LearningStoreException(LearningStoreFailure.conflict);
    if (!await (remove ?? prefs.remove)(key)) throw const LearningStoreException(LearningStoreFailure.unavailable);
  }
}
