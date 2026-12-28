/// 内容管理与学习读取分离，不缓存或离线重放作者命令。
library;

import '../domain.dart';

abstract interface class ContentRepository {
  Future<List<Deck>> decks();
  Future<Deck> createDeck(String title, String description, String language);
  Future<Deck> editDeck(Deck deck, DeckEdit edit);

  /// 删除卡组及其中的卡片，不可恢复。
  Future<void> deleteDeck(Deck deck);

  /// [query] 只比对看得见的文字；服务端不支持时不要传。
  Future<List<LearnCard>> cards(String deckId, {int offset = 0, String query = ''});

  /// 往已有卡组里添加一批卡片，跳过组内已有的。
  Future<DeckCardsAdded> addCards(String deckId, DeckCardsAdd input);
  Future<LearnCard> card(String id);
  Future<LearnCard> save(CardSave command);
  Future<LearnCard> publish(LearnCard card, bool publish);

  /// 携带调用方看到的版本删除；版本已变化时返回冲突且不删除。
  Future<void> delete(LearnCard card);
  Future<List<StarterDeck>> starters();
  Future<Deck> install(String id, String key);
  Future<Deck> importPack(ContentImport input);
  Future<ApkgImportResult> importApkg(ContentApkgImport input);

  /// 自包含媒体的可移植卡组包，可写成文件再导入。
  Future<PortableDeckPack> exportPortable(String deckId);

  /// 卡组里全部卡片的文字内容，不下载图片和声音。
  Future<List<LearnCard>> allCards(String deckId);
  Future<List<ContentReport>> reports(String id, {int offset = 0});
  Future<ContentReport> report(LearnCard card, String text, List<String> sources);
  Future<List<CardRevision>> revisions(String id, {int before = 4294967296});
}
