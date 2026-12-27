/// 所有完成都核验原会话所有权；退役不会把结果提交到新账户。
library;

import 'dart:convert';
import 'dart:math';

import '../../core/errors.dart';
import '../../core/json.dart';
import '../../domain/domain.dart';
import '../../domain/ports/study_backup.dart';
import '../../domain/repositories/content_repository.dart';
import 'memoswish_api.dart';

class ApiContentRepository implements ContentRepository, StudyBackupRepository {
  ApiContentRepository(this.api, {required this.onMutation, this.supportsProgress = false});
  final MemoswishApi api;
  final Future<void> Function() onMutation;
  @override
  final bool supportsProgress;
  bool _retired = false;
  final Set<Future<void>> _pending = {};

  /// 没收到回复的新建请求：要新建的内容，和发出请求前已经见过的卡组与卡片。后者不可能是那次新建的。
  final Map<String, Set<String>> _unconfirmed = {};
  final Set<String> _seen = {};

  /// 回复丢失时服务器可能已经建好。再次提交同样的内容时先找已有的那一份，不再多建。
  Future<T> _createOnce<T>(
    String key,
    String Function(T value) id,
    Future<T?> Function(Set<String> known) find,
    Future<T> Function() create,
  ) async {
    final known = _unconfirmed[key] ?? {..._seen};
    if (_unconfirmed.containsKey(key)) {
      final existing = await find(known);
      if (existing != null) {
        _unconfirmed.remove(key);
        _seen.add(id(existing));
        return existing;
      }
    }
    try {
      final value = await create();
      _unconfirmed.remove(key);
      _seen.add(id(value));
      return value;
    } on NetworkException {
      _unconfirmed[key] = known;
      rethrow;
    }
  }

  Future<Deck?> _emptyDeck(Set<String> known, String title, String description, String language) async =>
      (await api.decks())
          .where(
            (deck) =>
                !known.contains(deck.id) &&
                deck.cardCount == 0 &&
                deck.title.trim() == title.trim() &&
                deck.description.trim() == description.trim() &&
                deck.language.trim() == language.trim(),
          )
          .firstOrNull;

  Future<LearnCard?> _sameCard(Set<String> known, CardSave command) async {
    final draft = command.card;
    final deck = (await api.decks()).where((deck) => deck.id == draft.deckId).firstOrNull;
    if (deck == null) return null;
    final front = jsonEncode(draft.front.toJson()), back = jsonEncode(draft.back.toJson());
    final tags = draft.tags.toSet();
    LearnCard? newest;
    // 新卡片排在最后，只看末尾几张；以前写过的同样内容排在前面，取最后一张。
    for (var offset = max(0, deck.cardCount - 20); ;) {
      final page = await api.contentCards(deck.id, offset: offset);
      if (page.isEmpty) return newest;
      for (final card in page) {
        final publication = card.content?.publication;
        if (!known.contains(card.id) &&
            card.revision == 1 &&
            jsonEncode(card.front.toJson()) == front &&
            jsonEncode(card.back.toJson()) == back &&
            (publication == null || (publication == 'published') == command.publish) &&
            (draft.language == null || card.language == draft.language) &&
            card.tags.length == tags.length &&
            tags.containsAll(card.tags)) {
          newest = card;
        }
      }
      offset += page.length;
    }
  }

  Future<T> _run<T>(Future<T> Function() operation, {bool mutation = false}) async {
    if (_retired || api.isOfflineDemo) {
      throw const RequestException('Authoring session is unavailable');
    }
    final work = () async {
      // 发出写请求前关闭旧快照准入，丢响应或退役也不能恢复本机旧页。
      if (mutation) {
        await onMutation();
      }
      if (_retired) {
        throw const RequestException('Authoring session retired');
      }
      final value = await operation();
      if (_retired) throw const RequestException('Authoring session retired');
      if (mutation) await onMutation();
      if (_retired) throw const RequestException('Authoring session retired');
      return value;
    }();
    final tracked = work.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _pending.add(tracked);
    try {
      return await work;
    } finally {
      _pending.remove(tracked);
    }
  }

  Future<void> retire() async {
    _retired = true;
    await Future.wait(_pending.toList());
  }

  @override
  Future<List<Deck>> decks() async {
    final decks = await _run(api.decks);
    _seen.addAll(decks.map((deck) => deck.id));
    return decks;
  }

  @override
  Future<Deck> createDeck(String title, String description, String language) => _run(
    () => _createOnce(
      jsonEncode([title, description, language]),
      (deck) => deck.id,
      (known) => _emptyDeck(known, title, description, language),
      () => api.createContentDeck(title, description, language),
    ),
    mutation: true,
  );
  @override
  Future<Deck> editDeck(Deck deck, DeckEdit edit) => _run(() => api.editContentDeck(deck.id, edit), mutation: true);
  @override
  Future<void> deleteDeck(Deck deck) => _run(() => api.deleteDeck(deck.id), mutation: true);
  @override
  Future<List<LearnCard>> cards(String deckId, {int offset = 0, String query = ''}) async {
    final cards = await _run(() => api.contentCards(deckId, offset: offset, query: query));
    _seen.addAll(cards.map((card) => card.id));
    return cards;
  }

  @override
  Future<LearnCard> card(String id) => _run(() => api.card(id));
  @override
  Future<LearnCard> save(CardSave command) => _run(
    () => command.card.id != null
        ? api.saveContentCard(command)
        : _createOnce(
            jsonEncode(command.toJson()),
            (card) => card.id,
            (known) => _sameCard(known, command),
            () => api.saveContentCard(command),
          ),
    mutation: true,
  );
  @override
  Future<LearnCard> publish(LearnCard card, bool publish) => _run(
    () => api.publishContentCard(card.id, PublicationCommand(expectedRevision: card.revision, publish: publish)),
    mutation: true,
  );
  @override
  Future<void> delete(LearnCard card) => _run(() async {
    await api.deleteCard(card);
  }, mutation: true);
  @override
  Future<List<StarterDeck>> starters() => _run(api.contentStarters);
  @override
  Future<Deck> install(String id, String key) => _run(() => api.installContentStarter(id, key), mutation: true);
  @override
  Future<Deck> importPack(ContentImport input) => _run(() => api.importContent(input), mutation: true);
  @override
  Future<ApkgImportResult> importApkg(ContentApkgImport input) =>
      _run(() => api.importContentApkg(input), mutation: true);
  @override
  Future<DeckCardsAdded> addCards(String deckId, DeckCardsAdd input) =>
      _run(() => api.addDeckCards(deckId, input), mutation: true);
  @override
  Future<PortableDeckPack> exportPortable(String deckId) => _run(() => api.exportPortableDeck(deckId));
  @override
  Future<List<LearnCard>> allCards(String deckId) async {
    final content = await _run(() => api.exportDeckForBackup(deckId, media: false));
    final cards = asJsonList(content['cards']).map((card) => LearnCard.fromJson(asJsonMap(card))).toList();
    // 服务端一次最多给出 5,000 张，其余逐页补上。
    while (cards.length >= 5000) {
      final page = await _run(() => api.contentCards(deckId, offset: cards.length));
      if (page.isEmpty) break;
      cards.addAll(page);
    }
    return cards;
  }

  @override
  Future<List<ContentReport>> reports(String id, {int offset = 0}) =>
      _run(() => api.contentReports(id, offset: offset));
  @override
  Future<ContentReport> report(LearnCard card, String text, List<String> sources) => _run(
    () => api.reportContent(card.id, ReportCreate(observedRevision: card.revision, text: text, sources: sources)),
  );
  @override
  Future<List<CardRevision>> revisions(String id, {int before = 4294967296}) =>
      _run(() => api.contentRevisions(id, before: before));

  @override
  Future<JsonMap> exportForBackup(String deckId, {required bool media}) =>
      _run(() => api.exportDeckForBackup(deckId, media: media));
  @override
  Future<Deck> importFromBackup(JsonMap pack, String requestId) =>
      _run(() => api.importDeckFromBackup(pack, requestId: requestId), mutation: true);
  @override
  Future<DeckProgress> progress(String deckId) => _run(() => api.deckProgress(deckId));
  @override
  Future<DeckProgressReceipt> restoreProgress(String deckId, DeckProgress progress) =>
      _run(() => api.restoreDeckProgress(deckId, progress), mutation: true);
  @override
  Future<StudyList> studyList() => _run(api.studyList);
  @override
  Future<void> setStudyDeck(String deckId, StudyDeckCommand command) =>
      _run(() => api.setStudyDeck(deckId, command), mutation: true);
}
