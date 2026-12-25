/// 所有完成都核验原会话所有权；退役不会把结果提交到新账户。
library;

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
  Future<List<Deck>> decks() => _run(api.decks);
  @override
  Future<Deck> createDeck(String title, String description, String language) =>
      _run(() => api.createContentDeck(title, description, language), mutation: true);
  @override
  Future<Deck> editDeck(Deck deck, DeckEdit edit) => _run(() => api.editContentDeck(deck.id, edit), mutation: true);
  @override
  Future<void> deleteDeck(Deck deck) => _run(() => api.deleteDeck(deck.id), mutation: true);
  @override
  Future<List<LearnCard>> cards(String deckId, {int offset = 0}) =>
      _run(() => api.contentCards(deckId, offset: offset));
  @override
  Future<LearnCard> card(String id) => _run(() => api.card(id));
  @override
  Future<LearnCard> save(CardSave command) => _run(() => api.saveContentCard(command), mutation: true);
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
  Future<Deck> importApkg(ContentApkgImport input) => _run(() => api.importContentApkg(input), mutation: true);
  @override
  Future<PortableDeckPack> exportPortable(String deckId) => _run(() => api.exportPortableDeck(deckId));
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
