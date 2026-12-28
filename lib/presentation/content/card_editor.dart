/// 写卡片和改卡片的页面；问题报告和修改记录各有一页。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../../domain/repositories/content_repository.dart';
import '../accessibility/motion.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/confirm.dart';
import '../layout/deck_labels.dart';
import '../layout/form_page.dart';
import '../layout/labeled_field.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import 'card_editor_controller.dart';

/// 出错时说清楚能做什么；服务端原文不给学习者看。
String contentErrorText(AppLocalizations s, Object error) => switch (error) {
  ApiException(statusCode: 409) => s.contentConflict,
  ApiException(statusCode: 404) => s.contentGone,
  // 服务端对 Anki 文件的四种说明都是固定的句子。
  ApiException(:final message) when message.contains('Anki file exceeds') => s.contentFileTooLarge(10),
  ApiException(:final message) when message.contains('Anki file has more cards') => s.ankiTooMany,
  ApiException(:final message) when message.contains('Anki file comes from a newer') => s.ankiTooNew,
  ApiException(:final message) when message.contains('Anki file has no cards') => s.ankiNoCards,
  ApiException(statusCode: 501, :final message) when message.contains('portable') => s.contentExportTooBig,
  ApiException(statusCode: 400 || 403 || 422) => s.contentError,
  NetworkException() || ApiException(isUnauthorized: true) => localizedError(s, error),
  FormatException() || ProtocolException() => s.contentFormatError,
  _ => s.contentError,
};

class CardEditorPage extends StatefulWidget {
  const CardEditorPage({
    super.key,
    required this.repository,
    required this.deckId,
    required this.canEdit,
    this.initial,
    this.onBack,
    this.onDeleted,
    this.onMoved,
    this.onSaved,
    this.onDone,
  });

  final ContentRepository repository;
  final String deckId;
  final bool canEdit;
  final LearnCard? initial;

  /// 所在工作区负责返回，未保存时由它先询问。
  final VoidCallback? onBack;

  /// 删除成功后由所在工作区移除卡片并返回卡组清单。
  final ValueChanged<LearnCard>? onDeleted;

  /// 移到另一个卡组以后，由所在工作区从清单里去掉。
  final void Function(LearnCard card, Deck target)? onMoved;

  /// 每张保存成功的卡片，含双向学习时对调出的第二张。
  final ValueChanged<LearnCard>? onSaved;

  /// 保存完成，不再继续添加。
  final VoidCallback? onDone;

  @override
  State<CardEditorPage> createState() => CardEditorPageState();
}

class CardEditorPageState extends State<CardEditorPage> {
  late CardEditorController _editor;
  final _frontFocus = FocusNode();
  final _frontKey = GlobalKey();

  /// 关闭时存成草稿，学习里不出现。
  late bool _study = widget.initial?.published ?? true;

  /// 对调的卡片存好后关闭；存失败时保留，下次保存再试。
  bool _twoWay = false;
  late final TextEditingController _front, _frontBody, _back, _backBody, _sources, _attribution, _rights;
  late List<Object?> _saved;

  /// 换回来的旧版本；里面的图片、代码等不在输入框里，也算没保存的修改。
  LearnCard? _restored;
  String? _resolving;

  /// 没能发出的报告留在这里，再次打开时还在。
  String _reportText = '';
  bool _busy = false, _missing = false;
  Object? _failure;

  @override
  void initState() {
    super.initState();
    _editor = CardEditorController(widget.repository, deckId: widget.deckId, initial: widget.initial);
    _front = TextEditingController(text: _editor.frontTitle);
    _frontBody = TextEditingController(text: _editor.frontText);
    _back = TextEditingController(text: _editor.backTitle);
    _backBody = TextEditingController(text: _editor.backText);
    final origin = widget.initial?.content?.provenance;
    _sources = TextEditingController(text: origin?.sources.join('\n'));
    _attribution = TextEditingController(text: origin?.attribution);
    _rights = TextEditingController(text: origin?.rights);
    _saved = _values;
  }

  @override
  void dispose() {
    _editor.dispose();
    _frontFocus.dispose();
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  List<TextEditingController> get _fields => [_front, _frontBody, _back, _backBody, _sources, _attribution, _rights];

  List<Object?> get _values => [for (final field in _fields) field.text, _study, _restored];

  /// 有没保存的改动；返回前询问。
  bool get dirty {
    final values = _values;
    return widget.canEdit && [for (var i = 0; i < values.length; i++) values[i] != _saved[i]].contains(true);
  }

  void _sync() {
    _front.text = _editor.frontTitle;
    _frontBody.text = _editor.frontText;
    _back.text = _editor.backTitle;
    _backBody.text = _editor.backText;
  }

  List<String> get _sourceLines =>
      _sources.text.split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty).toList();

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await work();
    } catch (error) {
      if (mounted) _failure = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) =>
      ScaffoldMessenger.of(context).showMotionSnackBar(SnackBar(content: Text(message)), tone: MessageTone.success);

  /// 另存进别的卡组，当前写的内容一起保存。
  Future<void> _move(LearnCard card) async {
    List<Deck>? decks;
    await _run(() async => decks = await widget.repository.decks());
    if (decks == null || !mounted) return;
    final s = stringsOf(context);
    final others = [
      for (final deck in decks!)
        if (deck.id != card.deckId) deck,
    ];
    if (others.isEmpty) return _toast(s.contentMoveNone);
    final chosen = await showChoiceSheet<Deck>(
      context,
      title: s.contentMove,
      selected: null,
      options: [
        for (final deck in others) SheetOption(deck, shortDeckTitle(context, deck.title), icon: Icons.style_outlined),
      ],
    );
    if (chosen != null && mounted) await _save(moveTo: chosen.value);
  }

  Future<void> _save({bool another = false, Deck? moveTo}) async {
    if (!_editor.rich && _front.text.trim().isEmpty && _frontBody.text.trim().isEmpty) {
      setState(() => _missing = true);
      _frontFocus.requestFocus();
      return;
    }
    var done = false;
    await _run(() async {
      _editor.frontTitle = _front.text;
      _editor.frontText = _frontBody.text;
      _editor.backTitle = _back.text;
      _editor.backText = _backBody.text;
      final old = _editor.source?.content?.provenance;
      final result = await _editor.save(
        publish: _study,
        reportId: _resolving,
        moveTo: moveTo?.id,
        provenance: ContentProvenance(
          method: old?.method ?? (_editor.source == null ? 'manual' : 'unknown'),
          sources: _sourceLines,
          attribution: _attribution.text,
          rights: _rights.text,
          sourceId: old?.sourceId,
          sourceIdIsDigest: old?.sourceIdIsDigest ?? false,
          sourceRevision: old?.sourceRevision,
          providerClaim: old?.providerClaim,
          sourceGenerationClaim: old?.sourceGenerationClaim,
          sourcePublicationClaim: old?.sourcePublicationClaim,
        ),
      );
      if (!mounted) return;
      if (result == null) {
        _failure = _editor.error;
        return;
      }
      _resolving = null;
      _missing = false;
      _sync();
      _saved = _values;
      if (moveTo != null) {
        widget.onMoved?.call(result, moveTo);
        return;
      }
      widget.onSaved?.call(result);
      if (_twoWay) {
        final reverse = await _editor.saveReverse(publish: _study);
        if (!mounted) return;
        if (reverse == null) {
          _failure = _editor.error;
          return;
        }
        widget.onSaved?.call(reverse);
      }
      if (another) {
        _next();
      } else {
        done = true;
      }
      _toast(another ? stringsOf(context).contentSavedNext : stringsOf(context).contentSaved);
    });
    if (done && mounted) widget.onDone?.call();
  }

  /// 连续添加：换成空白卡片并回到正面，来源和双向选择沿用。
  void _next() {
    _editor.dispose();
    _editor = CardEditorController(widget.repository, deckId: widget.deckId);
    _sync();
    _saved = _values;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _frontFocus.requestFocus();
    });
  }

  /// 删除前确认；冲突时沿用保存冲突的最新版本对照，不自动重试删除。
  Future<void> _delete(LearnCard card) async {
    if (!await confirmAction(
          context,
          title: (s) => s.contentDeleteCard,
          message: (s) => s.contentDeleteCardConfirm,
          action: (s) => s.contentDeleteCard,
          actionKey: const ValueKey('delete-card-confirm'),
        ) ||
        !mounted) {
      return;
    }
    var deleted = false;
    await _run(() async {
      deleted = await _editor.delete(card);
      if (!deleted) _failure = _editor.error;
    });
    if (deleted && mounted) widget.onDeleted?.call(card);
  }

  Future<void> _report(LearnCard card) async {
    final text = await showAppSheet<String>(
      context,
      title: stringsOf(context).contentReport,
      builder: (_) => _ReportForm(initial: _reportText, onChanged: (text) => _reportText = text),
    );
    if (text == null || !mounted) return;
    await _run(() async {
      await widget.repository.report(card, text, _sourceLines);
      _reportText = '';
      if (mounted) _toast(stringsOf(context).contentReportSent);
    });
  }

  Future<void> _openReports(LearnCard card) async {
    final report = await Navigator.of(context, rootNavigator: true).push<String>(
      motionPageRoute<String>(
        context,
        builder: (_) => CardReportsPage(repository: widget.repository, card: card, canEdit: widget.canEdit),
      ),
    );
    if (report != null && mounted) setState(() => _resolving = report);
  }

  Future<void> _openHistory(LearnCard card) async {
    final earlier = await Navigator.of(context, rootNavigator: true).push<LearnCard>(
      motionPageRoute<LearnCard>(
        context,
        builder: (_) => CardHistoryPage(repository: widget.repository, card: card),
      ),
    );
    if (earlier == null || !mounted) return;
    setState(() {
      _editor.restore(earlier);
      _restored = earlier;
      _sync();
    });
    _toast(stringsOf(context).contentRestored);
  }

  void _more(LearnCard card) {
    final s = stringsOf(context);
    unawaited(
      showActionSheet(
        context,
        title: s.cardMoreActions,
        actions: [
          if (widget.canEdit && widget.onMoved != null)
            SheetAction(
              s.contentMove,
              () => _move(card),
              key: const ValueKey('move-card'),
              icon: Icons.drive_file_move_outlined,
            ),
          SheetAction(
            s.contentReport,
            () => _report(card),
            key: const ValueKey('card-report'),
            icon: Icons.flag_outlined,
          ),
          SheetAction(
            s.contentReports,
            () => _openReports(card),
            key: const ValueKey('card-reports'),
            icon: Icons.rate_review_outlined,
          ),
          if (widget.canEdit)
            SheetAction(
              s.contentHistory,
              () => _openHistory(card),
              key: const ValueKey('card-history'),
              icon: Icons.history,
            ),
          if (widget.canEdit && widget.onDeleted != null)
            SheetAction(
              s.contentDeleteCard,
              () => _delete(card),
              key: const ValueKey('delete-card'),
              icon: Icons.delete_outline,
              danger: true,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context), card = _editor.source;
    final edit = widget.canEdit;
    return FormPage(
      title: card == null
          ? s.contentAddCard
          : edit
          ? s.contentEditCard
          : s.contentCard,
      leading: widget.onBack == null ? null : BackButton(onPressed: widget.onBack),
      busy: _busy,
      actions: [
        if (card != null)
          IconButton(
            key: const ValueKey('card-menu'),
            tooltip: s.cardMoreActions,
            onPressed: _busy ? null : () => _more(card),
            icon: const Icon(Icons.more_horiz),
          ),
      ],
      error: _failure == null || _editor.current != null ? null : contentErrorText(s, _failure!),
      primary: !edit
          ? null
          : FilledButton(key: const ValueKey('card-save'), onPressed: _busy ? null : _save, child: Text(s.saveAction)),
      secondary: !edit || card != null
          ? null
          : OutlinedButton(
              key: const ValueKey('save-another'),
              onPressed: _busy ? null : () => _save(another: true),
              child: Text(s.contentSaveAnother),
            ),
      children: [
        if (_editor.current case final current?) ..._conflict(s, current),
        if (_editor.rich) Notice(message: s.contentRich),
        if (_resolving != null) Notice(message: s.contentCorrecting),
        for (final (key, front, title, body) in [
          (_frontKey, true, _front, _frontBody),
          (null, false, _back, _backBody),
        ])
          Column(
            key: key,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              _field(
                title,
                front ? s.contentFront : s.contentBack,
                key: ValueKey(front ? 'card-front' : 'card-back'),
                error: front && _missing && _front.text.trim().isEmpty ? s.contentFrontMissing : null,
              ),
              // 含图片、代码等内容的一面只改标题；没有文字可看时不留一个填不了的框。
              if (!_locked(front) || body.text.isNotEmpty)
                _field(
                  body,
                  front ? s.contentFrontBody : s.contentBackBody,
                  key: ValueKey(front ? 'card-front-more' : 'card-back-more'),
                  body: true,
                  locked: _locked(front),
                ),
            ],
          ),
        if (edit)
          SectionCard.rows(
            children: [
              SettingSwitch(
                key: const ValueKey('card-study'),
                title: s.contentStudyCard,
                hint: _study ? null : s.contentStudyCardOff,
                value: _study,
                onChanged: _busy ? null : (value) => setState(() => _study = value),
              ),
              if (!_editor.rich && card == null)
                SettingSwitch(
                  key: const ValueKey('card-two-way'),
                  title: s.contentTwoWay,
                  hint: s.contentTwoWayHint,
                  value: _twoWay,
                  onChanged: _busy ? null : (value) => setState(() => _twoWay = value),
                ),
            ],
          ),
        SectionCard.rows(children: [_origin(s, card)]),
      ],
    );
  }

  bool _locked(bool front) {
    final card = _editor.source;
    return card != null && !CardEditorController.simple(front ? card.front : card.back);
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    required Key key,
    bool body = false,
    bool locked = false,
    String? error,
  }) => LabeledField(
    label: label,
    error: error,
    child: TextField(
      key: key,
      controller: controller,
      focusNode: controller == _front ? _frontFocus : null,
      autofocus: controller == _front && widget.initial == null,
      readOnly: !widget.canEdit,
      enabled: !locked,
      textInputAction: body ? TextInputAction.newline : TextInputAction.next,
      minLines: 1,
      maxLines: body ? 5 : 2,
      maxLength: body ? 8000 : 200,
      buildCounter: LabeledField.counter,
      onChanged: _missing && controller == _front ? (_) => setState(() {}) : null,
    ),
  );

  Widget _origin(AppLocalizations s, LearnCard? card) {
    final style = Theme.of(context).textTheme.bodySmall;
    final content = card?.content;
    return ExpansionTile(
      key: const ValueKey('card-details'),
      title: Text(s.contentOrigin),
      subtitle: Text(s.contentOriginHint, style: style),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      initiallyExpanded: !widget.canEdit,
      maintainState: true,
      shape: const Border(),
      collapsedShape: const Border(),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(s.contentClaims, style: style),
            if (content?.observedGeneration case final value?) Text(s.contentServerGeneration(value), style: style),
            if (content?.provenance.sourceGenerationClaim case final value?)
              Text(s.contentImportedGeneration(value), style: style),
            LabeledField(
              label: s.contentProvenance,
              helper: s.contentProvenanceHint,
              child: TextField(
                key: const ValueKey('card-sources'),
                controller: _sources,
                readOnly: !widget.canEdit,
                minLines: 1,
                maxLines: 3,
              ),
            ),
            LabeledField(
              label: s.contentAttribution,
              child: TextField(controller: _attribution, readOnly: !widget.canEdit),
            ),
            LabeledField(
              label: s.contentRights,
              child: TextField(controller: _rights, readOnly: !widget.canEdit),
            ),
          ],
        ),
      ],
    );
  }

  /// 服务端的版本和本地输入并排保留，由本人决定用哪一份。
  List<Widget> _conflict(AppLocalizations s, LearnCard current) => [
    Notice(message: s.contentConflict, tone: NoticeTone.error),
    ConflictCard(
      title: s.contentServerVersion,
      lines: _faceLines(current),
      onReload: _busy
          ? null
          : () => setState(() {
              _editor.reload();
              _sync();
              final origin = _editor.source?.content?.provenance;
              _sources.text = origin?.sources.join('\n') ?? '';
              _attribution.text = origin?.attribution ?? '';
              _rights.text = origin?.rights ?? '';
              _study = _editor.source?.published ?? _study;
              _saved = _values;
              _resolving = null;
              _failure = null;
            }),
      onReapply: _busy
          ? null
          : () => setState(() {
              _editor.reapply();
              _failure = null;
            }),
    ),
  ];
}

List<String> _faceLines(LearnCard card) => [
  card.front.title,
  card.front.primaryText,
  card.back.title,
  card.back.primaryText,
].where((line) => line.trim().isNotEmpty).toList();

/// 别处保存的版本，和两种处理办法。
class ConflictCard extends StatelessWidget {
  const ConflictCard({
    super.key,
    required this.title,
    required this.lines,
    required this.onReload,
    required this.onReapply,
  });

  final String title;
  final List<String> lines;
  final VoidCallback? onReload;
  final VoidCallback? onReapply;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return SectionCard(
      title: title,
      padding: const EdgeInsets.all(16),
      spacing: 12,
      children: [
        SelectableText(lines.join('\n')),
        Wrap(
          spacing: ReadingLayout.gap,
          runSpacing: ReadingLayout.gap,
          children: [
            OutlinedButton(onPressed: onReapply, child: Text(s.contentReapply)),
            TextButton(onPressed: onReload, child: Text(s.contentReload)),
          ],
        ),
      ],
    );
  }
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final text = _text.text.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          LabeledField(
            label: s.contentReportText,
            child: TextField(
              key: const ValueKey('card-report-text'),
              controller: _text,
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              // 服务端上限是 2048 字节，全用汉字也不会超出。
              maxLength: 680,
              buildCounter: LabeledField.counter,
              onChanged: (text) {
                widget.onChanged(text);
                setState(() {});
              },
            ),
          ),
          FilledButton(
            key: const ValueKey('card-report-send'),
            onPressed: text.isEmpty ? null : () => Navigator.pop(context, text),
            child: Text(s.contentReportSend),
          ),
        ],
      ),
    );
  }
}

/// 一页一页读取的清单；问题报告和修改记录共用。
abstract class _PagedState<W extends StatefulWidget, T> extends State<W> {
  List<T> items = [];
  bool hasMore = false, busy = false;
  Object? error;

  Future<List<T>> fetch(T? last);

  @override
  void initState() {
    super.initState();
    unawaited(load(first: true));
  }

  Future<void> load({bool first = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await fetch(first ? null : items.lastOrNull);
      if (!mounted) return;
      items = first ? result : [...items, ...result];
      hasMore = result.length == 50;
    } catch (failure) {
      if (mounted) error = failure;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// 清单前后的公共部分：出错重试、空清单和加载更多。
  Widget page(AppLocalizations s, {required String title, required String empty, required List<Widget> children}) =>
      FormPage(
        title: title,
        busy: busy,
        children: [
          if (error != null)
            Notice(
              message: contentErrorText(s, error!),
              tone: NoticeTone.error,
              action: s.contentRetry,
              onAction: () => load(first: items.isEmpty),
            )
          else if (items.isEmpty && !busy)
            Text(empty, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ...children,
          if (hasMore)
            Center(
              child: TextButton(
                key: const ValueKey('list-more'),
                onPressed: busy ? null : load,
                child: Text(s.contentMore),
              ),
            ),
        ],
      );
}

/// 别人和自己报告过的问题；编辑者可以带着其中一条回去修改。
class CardReportsPage extends StatefulWidget {
  const CardReportsPage({super.key, required this.repository, required this.card, required this.canEdit});

  final ContentRepository repository;
  final LearnCard card;
  final bool canEdit;

  @override
  State<CardReportsPage> createState() => _CardReportsPageState();
}

class _CardReportsPageState extends _PagedState<CardReportsPage, ContentReport> {
  @override
  Future<List<ContentReport>> fetch(ContentReport? last) =>
      widget.repository.reports(widget.card.id, offset: last == null ? 0 : items.length);

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return page(
      s,
      title: s.contentReports,
      empty: s.contentReportsEmpty,
      children: [
        if (items.isNotEmpty)
          SectionCard.rows(
            children: [
              for (final report in items)
                SettingRow(
                  title: report.text,
                  hint: [
                    s.communityVersion(report.observedRevision),
                    if (report.correctedRevision case final fixed?) '${s.contentCorrected} $fixed',
                    if (!report.evidenceAvailable) s.contentEvidenceMissing,
                  ].join(' · '),
                  action: widget.canEdit && report.correctedRevision == null
                      ? OutlinedButton(
                          key: ValueKey(('fix-report', report.id)),
                          style: ReadingLayout.compactButtonStyle,
                          onPressed: () => Navigator.pop(context, report.id),
                          child: Text(s.contentCorrect),
                        )
                      : null,
                ),
            ],
          ),
      ],
    );
  }
}

class CardHistoryPage extends StatefulWidget {
  const CardHistoryPage({super.key, required this.repository, required this.card});

  final ContentRepository repository;
  final LearnCard card;

  @override
  State<CardHistoryPage> createState() => _CardHistoryPageState();
}

class _CardHistoryPageState extends _PagedState<CardHistoryPage, CardRevision> {
  @override
  Future<List<CardRevision>> fetch(CardRevision? last) => last == null
      ? widget.repository.revisions(widget.card.id)
      : widget.repository.revisions(widget.card.id, before: last.revision);

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return page(
      s,
      title: s.contentHistory,
      empty: s.contentHistoryEmpty,
      children: [
        for (final revision in items)
          SectionCard(
            title: s.communityVersion(revision.revision),
            padding: const EdgeInsets.all(16),
            children: [
              SelectableText(_faceLines(revision.card).join('\n')),
              if (revision.revision != widget.card.revision)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    key: ValueKey(('use-version', revision.revision)),
                    style: ReadingLayout.compactButtonStyle,
                    onPressed: () => Navigator.pop(context, revision.card),
                    child: Text(s.contentRestore),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
