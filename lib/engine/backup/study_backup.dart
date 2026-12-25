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

  /// 服务端一次导入的卡片数上限；更大的卡组分成几个。
  static const _cardsPerPack = 500;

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
    final progress = _repository.supportsProgress ? await _repository.progress(deck.id) : null;
    List<JsonMap> packs;
    try {
      packs = [await _repository.exportForBackup(deck.id, media: true)];
    } on ApiException catch (error) {
      // 图片和声音超过 8 MB、卡片超过 500 张或有文件缺失时，服务端不能给出自带媒体的内容包。
      if (!const {400, 404, 409, 413, 422, 501}.contains(error.statusCode)) rethrow;
      packs = _withoutMedia(await _repository.exportForBackup(deck.id, media: false));
      summary.withoutMedia.add(deck.title);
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

  /// 去掉文件引用，再按服务端上限分成几个内容包。
  static List<JsonMap> _withoutMedia(JsonMap content) {
    final cards = asJsonList(content['cards'])
        .map(asJsonMap)
        .where((card) => (card['content'] as Map?)?['publication'] != 'archived')
        .map(_cardWithoutMedia)
        .toList();
    final deck = asJsonMap(content['deck']);
    final parts = math.max(1, (cards.length / _cardsPerPack).ceil());
    // 去掉媒体后不再需要 1.2 格式。
    final version = content['version'] == '1.0' ? '1.0' : '1.1';
    return [
      for (var part = 0; part < parts; part++)
        {
          'version': version == '1.0' ? '2.0' : '2.1',
          'media': <Object?>[],
          'content': {
            ...content,
            'version': version,
            'deck': {
              ...deck,
              if (parts > 1) 'title': '${deck['title']} (${part + 1}/$parts)',
              'card_count': math.min(_cardsPerPack, cards.length - part * _cardsPerPack),
            },
            'cards': cards.skip(part * _cardsPerPack).take(_cardsPerPack).toList(),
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

  /// 已有的同名同数量卡组不重复导入，只补上进度；复习过的卡片保持这里的进度。
  Future<BackupSummary> restore(Stream<String> lines, void Function(BackupStep step) onStep) async {
    final summary = BackupSummary();
    final existing = {for (final deck in await _repository.decks()) (deck.title.trim(), deck.cardCount): deck};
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
        final known = existing[(title.trim(), count)];
        // 编号取自内容，中断后再选同一个文件不会多出一份。
        final requestId = 'backup-${crypto.sha256.convert(utf8.encode(line))}'.substring(0, 48);
        final deck = known ?? await _repository.importFromBackup(pack, requestId);
        await _restoreState(deck, entry, pack, imported: known == null, summary: summary);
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
    required bool imported,
    required BackupSummary summary,
  }) async {
    final saved = entry['progress'];
    if (saved != null && _repository.supportsProgress) {
      final progress = DeckProgress.fromJson(asJsonMap(saved));
      if (progress.cards.isNotEmpty) {
        summary.progressCards += (await _repository.restoreProgress(deck.id, progress)).restored;
      }
    }
    if (!imported) return;
    await _withdrawDrafts(deck, pack);
    if (entry['paused'] == true && _repository.supportsProgress) {
      final here = (await _repository.studyList()).decks.where((item) => item.deckId == deck.id).firstOrNull;
      if (here != null && here.inStudyList) {
        await _repository.setStudyDeck(deck.id, StudyDeckCommand(expectedRevision: here.revision, inStudyList: false));
      }
    }
  }

  /// 导入会发布所有卡片；原来的草稿重新撤回，不进入学习。
  Future<void> _withdrawDrafts(Deck deck, JsonMap pack) async {
    final drafts = {
      for (final card in asJsonList(asJsonMap(pack['content'])['cards']).map(asJsonMap))
        if ((card['content'] as Map?)?['publication'] == 'draft') card.reqString('id'),
    };
    if (drafts.isEmpty) return;
    for (var offset = 0; ;) {
      final page = await _repository.cards(deck.id, offset: offset);
      if (page.isEmpty) return;
      for (final card in page) {
        if (drafts.contains(card.content?.provenance.sourceId)) await _repository.publish(card, false);
      }
      offset += page.length;
    }
  }
}
