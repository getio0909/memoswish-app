/// 编辑器只在显式操作后更换 CAS 基线，冲突不会自动覆盖。
library;

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../../domain/repositories/content_repository.dart';

class CardEditorController {
  CardEditorController(this.repository, {required this.deckId, LearnCard? initial}) : source = initial {
    _load(initial);
  }
  final ContentRepository repository;
  final String deckId;
  LearnCard? source, current;
  String frontTitle = '', frontText = '', backTitle = '', backText = '';
  bool busy = false, retired = false;
  Object? error;
  static bool simple(CardFace face) => face.blocks.length <= 1 && face.blocks.every((b) => b is TextBlock);
  bool get rich => source != null && (!simple(source!.front) || !simple(source!.back));
  void _load(LearnCard? card) {
    frontTitle = card?.front.title ?? '';
    frontText = card?.front.primaryText ?? '';
    backTitle = card?.back.title ?? '';
    backText = card?.back.primaryText ?? '';
  }

  CardFace _face(CardFace? original, String title, String text) => CardFace(
    title: title,
    titleLang: title.trim().isEmpty ? null : original?.titleLang,
    subtitle: original?.subtitle,
    blocks: original != null && !simple(original)
        ? original.blocks
        : [if (text.isNotEmpty) TextBlock(text: text, lang: (original?.blocks.firstOrNull as TextBlock?)?.lang)],
  );
  Future<LearnCard?> save({required bool publish, String? reportId, ContentProvenance? provenance}) async {
    if (busy || retired) return null;
    busy = true;
    error = null;
    try {
      final c = source;
      final result = await repository.save(
        CardSave(
          card: CardDraft(
            id: c?.id,
            expectedRevision: c?.revision,
            deckId: c?.deckId ?? deckId,
            template: c?.template,
            language: c?.language,
            front: _face(c?.front, frontTitle, frontText),
            back: _face(c?.back, backTitle, backText),
            tags: c?.tags ?? const [],
            attributes: c?.attributes ?? const {},
            ducking: c?.ducking,
            visual: c?.visual,
          ),
          publish: publish,
          reportId: reportId,
          provenance: provenance ?? (c == null ? const ContentProvenance(method: 'manual') : null),
        ),
      );
      if (retired) return null;
      source = result;
      current = null;
      _load(result);
      return result;
    } catch (e) {
      if (!retired) {
        error = e;
        if (e is ApiException && e.statusCode == 409 && source != null) {
          try {
            final latest = await repository.card(source!.id);
            if (!retired) current = latest;
          } catch (_) {}
        }
      }
      return null;
    } finally {
      busy = false;
    }
  }

  /// 只删除编辑器当前基线；冲突时读取最新版本供对照，不覆盖也不重试。
  Future<bool> delete(LearnCard card) async {
    if (busy || retired) return false;
    busy = true;
    error = null;
    try {
      await repository.delete(card);
      return !retired;
    } catch (e) {
      if (!retired) {
        error = e;
        if (e is ApiException && e.statusCode == 409) {
          try {
            final latest = await repository.card(card.id);
            if (!retired) current = latest;
          } catch (_) {}
        }
      }
      return false;
    } finally {
      busy = false;
    }
  }

  /// 把当前正反面对调后存成另一张卡片；失败时已保存的卡片不受影响，可再次尝试。
  Future<LearnCard?> saveReverse({required bool publish}) async {
    final original = source;
    if (busy || retired || original == null) return null;
    busy = true;
    error = null;
    try {
      final result = await repository.save(
        CardSave(
          card: CardDraft(
            deckId: original.deckId,
            language: original.language,
            front: original.back,
            back: original.front,
            tags: original.tags,
          ),
          publish: publish,
          provenance: original.content?.provenance ?? const ContentProvenance(method: 'manual'),
        ),
      );
      return retired ? null : result;
    } catch (e) {
      if (!retired) error = e;
      return null;
    } finally {
      busy = false;
    }
  }

  void reload() {
    if (current == null || retired) return;
    source = current;
    current = null;
    error = null;
    _load(source);
  }

  void reapply() {
    if (current == null || retired) return;
    source = current;
    current = null;
    error = null;
  }

  void dispose() {
    retired = true;
    source = null;
    current = null;
    frontTitle = '';
    frontText = '';
    backTitle = '';
    backText = '';
  }
}
