/// 内容管理与学习读取分离，不缓存或离线重放作者命令。
library;

import '../domain.dart';

abstract interface class ContentRepository {
  Future<List<Deck>> decks();
  Future<Deck> createDeck(String title, String description, String language);
  Future<Deck> editDeck(Deck deck, DeckEdit edit);
  Future<List<LearnCard>> cards(String deckId, {int offset = 0});
  Future<LearnCard> card(String id);
  Future<LearnCard> save(CardSave command);
  Future<LearnCard> publish(LearnCard card, bool publish);
  Future<List<StarterDeck>> starters();
  Future<Deck> install(String id, String key);
  Future<Deck> importPack(ContentImport input);
  Future<Deck> importApkg(ContentApkgImport input);
  Future<List<ContentReport>> reports(String id, {int offset = 0});
  Future<ContentReport> report(LearnCard card, String text, List<String> sources);
  Future<List<CardRevision>> revisions(String id, {int before = 4294967296});
}
