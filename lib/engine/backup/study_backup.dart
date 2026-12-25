/// 把卡组、媒体和学习进度存成一个文件，并在同一个或另一个服务端恢复。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' as crypto;

import '../../core/errors.dart';
import '../../core/json.dart';
import '../../core/logging.dart';
import '../../domain/domain.dart';
import '../../domain/ports/study_backup.dart';

/// 所选文件不是本应用的备份，或者来自更新的版本。
class BackupUnreadable implements Exception {
  const BackupUnreadable({this.newer = false});
  final bool newer;
}

/// 正在处理第几个卡组。
typedef BackupStep = ({int done, int total, String deck});

class BackupSummary {
  int decks = 0;

  /// 没有带上图片和声音的卡组。
  final withoutMedia = <String>[];
  final failed = <String>[];

  /// 恢复时有进度的卡片数；备份时是带进度保存的卡片数。
  int progressCards = 0;

  /// 恢复前就已经有的卡组。
  int alreadyHere = 0;
}

class StudyBackup {
  const StudyBackup(this._repository);
  final StudyBackupRepository _repository;

  static const _log = Logger('backup');
  static const _version = 1;
  static const _exportLimit = 5000;

  /// 服务端一次导入的卡片数和大小上限；更大的卡组分成几个，大小留出余地。
  static const _cardsPerPack = 500;
  static const _bytesPerPack = 6 * 1024 * 1024;
  static const _titleLimit = 200;

  /// 第一行是文件说明，之后每行一个卡组。
  Stream<String> save(DateTime now, BackupSummary summary, void Function(BackupStep step) onStep) async* {
    final decks = await _repository.decks();
    final paused = await _pausedDecks();
    yield jsonEncode({'memoswish_backup': _version, 'created_at': now.toIso8601String(), 'decks': decks.length});
    for (final (index, deck) in decks.indexed) {
      onStep((done: index, total: decks.length, deck: deck.title));
      final List<JsonMap> lines;
      try {
        lines = await _saveDeck(deck, summary, paused: paused.contains(deck.id));
      } on ApiException catch (error, stack) {
        if (error.isUnauthorized) rethrow;
        _log.warning('Failed to back up a deck', error, stack);
        summary.failed.add(deck.title);
        continue;
      }
      summary.decks++;
      for (final line in lines) {
        yield jsonEncode(line);
      }
    }
  }

  Future<Set<String>> _pausedDecks() async {
    if (!_repository.supportsProgress) return const {};
    final list = await _repository.studyList();
    return {
      for (final deck in list.decks)
        if (!deck.inStudyList) deck.deckId,
    };
  }

  Future<List<JsonMap>> _saveDeck(Deck deck, BackupSummary summary, {required bool paused}) async {
    // 先取进度再取内容：其间新加的卡片只会排在最后，不影响已有序号。
    var progress = _repository.supportsProgress ? await _repository.progress(deck.id) : null;
    List<JsonMap>? packs;
    for (var attempt = 0; packs == null; attempt++) {
      if (attempt == 3) {
        throw const ApiException(statusCode: 409, code: 'conflict', message: 'The deck kept changing');
      }
      final List<JsonMap> read;
      try {
        read = [await _repository.exportForBackup(deck.id, media: true)];
      } on ApiException catch (error) {
        // 图片和声音超过 8 MB、卡片超过 500 张或有文件缺失时，服务端不能给出自带媒体的内容包。
        if (!const {400, 404, 409, 413, 422, 501}.contains(error.statusCode)) rethrow;
        packs = _withoutMedia(await _completeContent(deck.id));
        summary.withoutMedia.add(deck.title);
        break;
      }
      // 自带媒体的内容包只能按序号对应进度；其间删过卡片时序号会错位，重新读取。
      final after = progress == null ? null : await _repository.progress(deck.id);
      if (_samePositions(progress, after)) packs = read;
      progress = after;
    }
    final ids = [
      for (final pack in packs)
        for (final card in asJsonList(asJsonMap(pack['content'])['cards'])) asJsonMap(card).reqString('id'),
    ];
    final entries = <String, CardProgress>{};
    if (progress != null) {
      final known = ids.toSet();
      final aligned = (progress.cardCount ?? 0) <= ids.length;
      for (final card in progress.cards) {
        final position = card.position;
        final id = known.contains(card.cardId)
            ? card.cardId
            : (aligned && position != null && position < ids.length ? ids[position] : null);
        if (id != null) entries[id] = card.withId(id);
      }
    }
    summary.progressCards += entries.values.where((card) => card.reps > 0).length;
    return [
      for (final pack in packs)
        {
          'pack': pack,
          // 分成几份时包内的标题带编号，可能还截短过；恢复时用原来的标题找已有的卡组。
          if (packs.length > 1) 'title': deck.title,
          if (progress != null)
            'progress': DeckProgress(
              cards: [
                for (final card in asJsonList(asJsonMap(pack['content'])['cards'])) ?entries[asJsonMap(card)['id']],
              ],
            ).toJson(),
          if (paused) 'paused': true,
        },
    ];
  }

  static bool _samePositions(DeckProgress? before, DeckProgress? after) {
    if (before == null || after == null) return true;
    if ((after.cardCount ?? 0) < (before.cardCount ?? 0)) return false;
    final positions = {for (final card in after.cards) card.cardId: card.position};
    return before.cards.every((card) => positions[card.cardId] == card.position);
  }

  /// 服务端一次最多导出 5,000 张卡片，其余逐页补上。
  Future<JsonMap> _completeContent(String deckId) async {
    final content = await _repository.exportForBackup(deckId, media: false);
    final cards = [...asJsonList(content['cards'])];
    if (cards.length < _exportLimit) return content;
    while (true) {
      final page = await _repository.cards(deckId, offset: cards.length);
      if (page.isEmpty) return {...content, 'cards': cards};
      cards.addAll(page.map((card) => card.toJson()));
    }
  }

  /// 去掉文件引用，再按服务端上限分成几个内容包。
  static List<JsonMap> _withoutMedia(JsonMap content) {
    final cards = asJsonList(content['cards'])
        .map(asJsonMap)
        .where((card) => (card['content'] as Map?)?['publication'] != 'archived')
        .map(_cardWithoutMedia)
        .toList();
    final deck = asJsonMap(content['deck']);
    final groups = <List<JsonMap>>[[]];
    var bytes = 0;
    for (final card in cards) {
      final size = utf8.encode(jsonEncode(card)).length;
      if (groups.last.length == _cardsPerPack || (groups.last.isNotEmpty && bytes + size > _bytesPerPack)) {
        groups.add([]);
        bytes = 0;
      }
      groups.last.add(card);
      bytes += size;
    }
    String title(int part) {
      final title = deck.reqString('title');
      if (groups.length == 1) return title;
      final suffix = ' (${part + 1}/${groups.length})';
      return '${String.fromCharCodes(title.runes.take(_titleLimit - suffix.length)).trimRight()}$suffix';
    }

    // 去掉媒体后不再需要 1.2 格式。
    final version = content['version'] == '1.0' ? '1.0' : '1.1';
    return [
      for (final (part, group) in groups.indexed)
        {
          'version': version == '1.0' ? '2.0' : '2.1',
          'media': <Object?>[],
          'content': {
            ...content,
            'version': version,
            'deck': {...deck, 'title': title(part), 'card_count': group.length},
            'cards': group,
          },
        },
    ];
  }

  static JsonMap _cardWithoutMedia(JsonMap card) {
    JsonMap face(Object? value) {
      final face = {...asJsonMap(value)}..remove('title_pronunciation_audio');
      face['blocks'] = [
        for (final block in asJsonList(face['blocks'] ?? const <Object?>[]).map(asJsonMap))
          if (block['type'] != 'image') {...block}..remove('pronunciation_audio'),
      ];
      return face;
    }

    return {
        ...card,
        'front': face(card['front']),
        'back': face(card['back']),
        'visual': {...asJsonMap(card['visual'])}..remove('image'),
      }
      ..remove('tts')
      ..remove('bgm');
  }

  /// 已有的卡组不重复导入，只补上进度；复习过的卡片保持这里的进度。
  Future<BackupSummary> restore(Stream<String> lines, void Function(BackupStep step) onStep) async {
    final summary = BackupSummary();
    final existing = <String, List<Deck>>{};
    for (final deck in await _repository.decks()) {
      (existing[deck.title.trim()] ??= []).add(deck);
    }
    // 一个大卡组的几个部分依次对照同一个卡组，只读取一次。
    (String, Map<String, List<String>>)? lastRead;
    Future<Map<String, List<String>>> cardsOf(Deck deck) async {
      if (lastRead case (final id, final cards) when id == deck.id) return cards;
      final cards = await _cardsByText(deck);
      lastRead = (deck.id, cards);
      return cards;
    }

    var total = 0;
    var index = -1;
    await for (final line in lines) {
      if (line.trim().isEmpty) continue;
      index++;
      if (index == 0) {
        total = _readHeader(line);
        continue;
      }
      final JsonMap entry;
      final JsonMap pack;
      final String title;
      final int count;
      try {
        entry = asJsonMap(jsonDecode(line));
        pack = asJsonMap(entry['pack']);
        final deck = asJsonMap(asJsonMap(pack['content'])['deck']);
        title = deck.reqString('title');
        count = deck.reqInt('card_count');
      } catch (_) {
        throw const BackupUnreadable();
      }
      onStep((done: index - 1, total: math.max(total, index), deck: title));
      try {
        final candidates = [...?existing[title.trim()], ...?existing[entry.optString('title')?.trim()]];
        final known = await _findExisting({...candidates}, pack, cardsOf);
        // 编号取自内容，中断后再选同一个文件不会多出一份。
        final requestId = 'backup-${crypto.sha256.convert(utf8.encode(line))}'.substring(0, 48);
        final deck = known?.deck ?? await _import(pack, requestId, count);
        await _restoreState(deck, entry, pack, ids: known?.ids, summary: summary);
        known == null ? summary.decks++ : summary.alreadyHere++;
      } on ApiException catch (error, stack) {
        if (error.isUnauthorized) rethrow;
        _log.warning('Failed to restore a deck', error, stack);
        summary.failed.add(title);
      }
    }
    if (index < 0) throw const BackupUnreadable();
    return summary;
  }

  /// 备份里至少一半卡片在同名卡组中有内容相同的卡片，才算同一个；返回备份内 ID 到这里的 ID。
  static Future<({Deck deck, Map<String, String> ids})?> _findExisting(
    Set<Deck> candidates,
    JsonMap pack,
    Future<Map<String, List<String>>> Function(Deck deck) cardsOf,
  ) async {
    if (candidates.isEmpty) return null;
    final saved = [
      for (final card in asJsonList(asJsonMap(pack['content'])['cards']).map(asJsonMap))
        (id: card.reqString('id'), text: _textOf(card)),
    ];
    for (final deck in candidates) {
      final here = await cardsOf(deck);
      final present = {for (final same in here.values) ...same};
      final ids = <String, String>{};
      final used = <String, int>{};
      for (final card in saved) {
        // 在原来的服务端上，ID 比内容更可靠。
        if (present.contains(card.id)) {
          ids[card.id] = card.id;
          continue;
        }
        final index = used.update(card.text, (count) => count + 1, ifAbsent: () => 0);
        if (here[card.text]?.elementAtOrNull(index) case final id?) ids[card.id] = id;
      }
      if (ids.length * 2 >= saved.length) return (deck: deck, ids: ids);
    }
    return null;
  }

  Future<Map<String, List<String>>> _cardsByText(Deck deck) async {
    final cards = <String, List<String>>{};
    for (var offset = 0; ;) {
      final page = await _repository.cards(deck.id, offset: offset);
      if (page.isEmpty) return cards;
      for (final card in page) {
        (cards[_textOf(card.toJson())] ??= []).add(card.id);
      }
      offset += page.length;
    }
  }

  /// 卡片两面的文字，不含图片和声音；用来认出内容相同的卡片。
  static String _textOf(JsonMap card) {
    final plain = _cardWithoutMedia(card);
    return jsonEncode([
      for (final side in ['front', 'back']) CardFace.fromJson(asJsonMap(plain[side])).toJson(),
    ]);
  }

  /// 编号对应的卡组后来被删除，或编号属于以前的登录时，换一个编号重新导入。
  Future<Deck> _import(JsonMap pack, String requestId, int count) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final deck = await _repository.importFromBackup(pack, attempt == 1 ? requestId : '$requestId-$attempt');
        if (count == 0 || attempt == 10 || (await _repository.cards(deck.id)).isNotEmpty) return deck;
      } on ApiException catch (error) {
        if (attempt == 10 || !const {404, 409}.contains(error.statusCode)) rethrow;
      }
    }
  }

  static int _readHeader(String line) {
    final JsonMap header;
    try {
      header = asJsonMap(jsonDecode(line));
    } catch (_) {
      throw const BackupUnreadable();
    }
    final version = header['memoswish_backup'];
    if (version is! int) throw const BackupUnreadable();
    if (version > _version) throw const BackupUnreadable(newer: true);
    return header['decks'] as int? ?? 0;
  }

  Future<void> _restoreState(
    Deck deck,
    JsonMap entry,
    JsonMap pack, {
    required Map<String, String>? ids,
    required BackupSummary summary,
  }) async {
    final saved = entry['progress'];
    if (saved != null && _repository.supportsProgress) {
      final entries = DeckProgress.fromJson(asJsonMap(saved)).cards;
      final progress = DeckProgress(
        cards: ids == null
            ? entries
            : [
                for (final card in entries)
                  if (ids[card.cardId] case final id?) card.withId(id),
              ],
      );
      if (progress.cards.isNotEmpty) {
        summary.progressCards += (await _repository.restoreProgress(deck.id, progress)).restored;
      }
    }
    // 上次可能在这里中断，所以已有的卡组也检查；用户自己改过的卡片和设置保持不变。
    await _withdrawDrafts(deck, pack, ids);
    if (entry['paused'] == true && _repository.supportsProgress) {
      final here = (await _repository.studyList()).decks.where((item) => item.deckId == deck.id).firstOrNull;
      if (here != null && here.inStudyList && here.revision == 0) {
        await _repository.setStudyDeck(deck.id, StudyDeckCommand(expectedRevision: here.revision, inStudyList: false));
      }
    }
  }

  /// 导入会发布所有卡片；原来的草稿重新撤回，不进入学习。
  Future<void> _withdrawDrafts(Deck deck, JsonMap pack, Map<String, String>? ids) async {
    final drafts = {
      for (final card in asJsonList(asJsonMap(pack['content'])['cards']).map(asJsonMap))
        if ((card['content'] as Map?)?['publication'] == 'draft') card.reqString('id'),
    };
    if (drafts.isEmpty) return;
    final here = {for (final id in drafts) ?ids?[id]};
    for (var offset = 0; ;) {
      final page = await _repository.cards(deck.id, offset: offset);
      if (page.isEmpty) return;
      for (final card in page) {
        final untouched = card.revision == 1 && card.content?.publication == 'published';
        final draft = ids == null ? drafts.contains(card.content?.provenance.sourceId) : here.contains(card.id);
        if (untouched && draft) await _repository.publish(card, false);
      }
      offset += page.length;
    }
  }
}
