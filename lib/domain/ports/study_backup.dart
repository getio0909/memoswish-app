/// 备份和搬家用到的服务端读写与文件读写。
library;

import '../../core/json.dart';
import '../domain.dart';

abstract interface class StudyBackupRepository {
  /// 服务端能否读取和恢复学习进度；旧服务端只能备份卡片。
  bool get supportsProgress;
  Future<List<Deck>> decks();

  /// [media] 为 false 时返回不带图片和声音的内容，没有大小限制。
  Future<JsonMap> exportForBackup(String deckId, {required bool media});

  /// 同一 [requestId] 重复导入时返回第一次导入的卡组。
  Future<Deck> importFromBackup(JsonMap pack, String requestId);
  Future<DeckProgress> progress(String deckId);
  Future<DeckProgressReceipt> restoreProgress(String deckId, DeckProgress progress);
  Future<List<LearnCard>> cards(String deckId, {int offset = 0});
  Future<LearnCard> publish(LearnCard card, bool publish);
  Future<StudyList> studyList();
  Future<void> setStudyDeck(String deckId, StudyDeckCommand command);
}

/// 备份文件逐行读写，不把所有卡组同时放进内存。
abstract interface class BackupFiles {
  /// 用户取消选择时返回 null。
  Future<Stream<String>?> pickLines();

  /// 写成文件并交给系统分享或保存；用户取消保存时返回 false。
  Future<bool> shareLines(String fileName, Stream<String> lines);
}
