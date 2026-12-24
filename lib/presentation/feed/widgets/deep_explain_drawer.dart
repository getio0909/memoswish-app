/// 长按呼出的解析抽屉，展示卡片要点或已确认来源的 AI 解析。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/domain.dart';
import '../../../domain/local_card_explanation.dart';
import '../../../engine/ai/explanation_request_ids.dart';
import '../../../engine/ai/study_ai.dart';
import '../../accessibility/motion.dart';
import '../../ai/ai_providers.dart';
import '../../ai/ai_settings_screen.dart';
import '../../content/content_providers.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';
import '../../providers.dart';
import '../../theme.dart';
import 'card_metadata.dart';
import 'code_block.dart';

/// 弹出卡片解析抽屉。
Future<void> showDeepExplainDrawer(BuildContext context, LearnCard card, {Deck? deck, String? sentence}) {
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: motionStyleOf(context),
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (context) => DeepExplainDrawer(card: card, deck: deck, sentence: sentence),
  );
}

Future<String?> showStudySentenceDialog(BuildContext context) =>
    showDialog<String>(context: context, builder: (_) => const _SentenceDialog());

/// 交互式解析抽屉组件。
class DeepExplainDrawer extends ConsumerStatefulWidget {
  /// 构造。
  const DeepExplainDrawer({super.key, required this.card, this.deck, this.sentence});

  /// 目标卡片。
  final LearnCard card;
  final Deck? deck;
  final String? sentence;

  @override
  ConsumerState<DeepExplainDrawer> createState() => _DeepExplainDrawerState();
}

class _DeepExplainDrawerState extends ConsumerState<DeepExplainDrawer> {
  final TextEditingController _questionController = TextEditingController();
  CardExplanation? _explanation;
  String? _askedQuestion;
  bool _loading = true;
  Object? _error;
  bool _demo = false;
  bool _serverFallback = false;
  bool _saving = false;
  bool? _saved;
  bool _byoFailed = false;
  String? _byoText;
  StudyAiAction _action = StudyAiAction.explain;
  int _requestGeneration = 0;
  final _requestIds = ExplanationRequestIds();

  Session? _session;
  bool get _current => mounted && identical(_session, ref.read(sessionProvider));

  @override
  void initState() {
    super.initState();
    _session = ref.read(sessionProvider);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requestGeneration != 0) return;
    final sentence = widget.sentence;
    unawaited(
      _loadExplanation(
        question: sentence,
        action: sentence == null ? StudyAiAction.explain : StudyAiAction.checkSentence,
      ),
    );
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  /// 服务端返回本地解释和未结回执：外部结果可能稍后由执行角色发布。
  bool get _awaitingServerResult {
    final explanation = _explanation;
    return explanation != null && !explanation.usesAi && _byoText == null && _unsettled(explanation);
  }

  static bool _unsettled(CardExplanation explanation) => switch (explanation.operation?.disposition) {
    ExplainDisposition.pending || ExplainDisposition.unresolved => true,
    _ => false,
  };

  Future<void> _loadExplanation({
    String? question,
    StudyAiAction action = StudyAiAction.explain,
    bool retry = false,
  }) async {
    if (!_current || _saving) return;
    final generation = ++_requestGeneration;
    final request = StudyAiRequest(
      widget.card,
      stringsOf(context).localeName,
      action: action,
      input: question?.trim(),
      deck: widget.deck,
    );
    setState(() {
      _loading = true;
      _explanation = null;
      _byoText = null;
      _error = null;
      _serverFallback = false;
      _saved = null;
      _askedQuestion = request.input;
      _action = action;
    });
    bool current() => _current && generation == _requestGeneration;
    final result = await runStudyAi(
      request,
      byoReady: () async {
        try {
          return (await ref.read(byoAiSettingsProvider.future)).ready;
        } on Object {
          return false;
        }
      },
      serverAllowed: () => ref.read(serverAiConsentProvider.future),
      complete: (messages) => ref.read(byoAiServiceProvider).complete(messages, current: current),
      serverExplain: (request) => ref
          .read(feedRepositoryProvider)
          .explainCard(
            request.card,
            question: request.input,
            locale: request.locale,
            requestId: _requestIds.next(request, retry: retry),
            task: request.task,
          ),
      current: current,
      serverTasks: _session?.serverInfo.supportsStudyInsights == true,
    );
    if (!current() || result == null) return;
    // 内置规则写不出例句，也查不了句子；未结回执除外，稍后仍可取回 AI 结果。
    final builtin = switch (result.explanation) {
      final explanation? => !explanation.usesAi && !_unsettled(explanation),
      null => false,
    };
    final taskUnavailable =
        action != StudyAiAction.explain && !result.demo && (builtin || result.source == StudyAiProvider.keyPoints);
    setState(() {
      _loading = false;
      _demo = result.demo || _session?.mode == ConnectionMode.demo;
      _error = result.failure ?? (taskUnavailable ? const _TaskUnavailable() : null);
      _byoFailed = result.source == StudyAiProvider.byo;
      _byoText = result.text;
      _explanation = taskUnavailable
          ? null
          : result.explanation ??
                (result.text == null && action == StudyAiAction.explain
                    ? buildLocalCardExplanation(
                        request.card,
                        question: request.input,
                        locale: request.locale,
                        generatedAt: ref.read(clockProvider).nowUtc(),
                      )
                    : null);
      _serverFallback = result.source == StudyAiProvider.server && !_demo && _explanation?.usesAi == false;
    });
  }

  void _submitCustomQuestion() {
    final text = _questionController.text.trim();
    if (text.isEmpty || _loading || _saving) return;
    _questionController.clear();
    unawaited(_loadExplanation(question: text));
  }

  Future<void> _checkSentence() async {
    final sentence = await showStudySentenceDialog(context);
    if (_current && sentence != null) await _loadExplanation(question: sentence, action: StudyAiAction.checkSentence);
  }

  Future<void> _saveExamples(String text) async {
    if (!_current || _saving) return;
    setState(() {
      _saving = true;
      _saved = null;
    });
    try {
      final repository = ref.read(contentRepositoryProvider);
      final decks = await repository.decks();
      if (!mounted || !_current) return;
      final deck = await showDialog<Deck>(
        context: context,
        builder: (context) {
          final s = stringsOf(context);
          return SimpleDialog(
            title: Text(s.byoAiPrivateCopy),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Text(decks.isEmpty ? s.byoAiNoDeck : s.byoAiSaveNotice),
              ),
              for (final deck in decks)
                ListTile(minTileHeight: 48, title: Text(deck.title), onTap: () => Navigator.pop(context, deck)),
              TextButton(
                style: ReadingLayout.buttonStyle,
                onPressed: () => Navigator.pop(context),
                child: Text(s.cancelAction),
              ),
            ],
          );
        },
      );
      if (!mounted || !_current || deck == null) return;
      final s = stringsOf(context);
      // 将生成文本转义后保存为新草稿，避免图片或链接在卡面上变成可操作内容。
      final plain = text.replaceAllMapped(
        RegExp(r'[\x21-\x2f\x3a-\x40\x5b-\x60\x7b-\x7e]'),
        (match) => String.fromCharCode(92) + match[0]!,
      );
      await repository.save(
        CardSave(
          card: CardDraft(
            deckId: deck.id,
            language: widget.card.language,
            front: CardFace(
              title: String.fromCharCodes('${s.byoAiExamples} · ${widget.card.front.title}'.runes.take(200)),
            ),
            back: CardFace(
              title: s.byoAiDisclosure,
              blocks: [TextBlock(text: plain)],
            ),
          ),
          provenance: const ContentProvenance(method: 'provider', sourceGenerationClaim: 'byo-ai'),
        ),
      );
      if (_current) setState(() => _saved = true);
    } on Object {
      if (_current) setState(() => _saved = false);
    } finally {
      if (_current) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(_session, ref.watch(sessionProvider))) return const SizedBox.shrink();
    final card = widget.card;
    final accent = readableAccent(
      parseHexColor(card.visual.accent, Theme.of(context).colorScheme.primary),
      Theme.of(context).colorScheme.surface,
    );
    final explanation = _explanation;
    final usesAi = _byoText != null || (explanation?.usesAi ?? false);
    final byo = ref.watch(byoAiSettingsProvider).asData?.value.ready == true;
    final studyTasks = byo || ref.watch(serverStudyTasksProvider);
    final s = stringsOf(context);
    final points = explanation?.keyPoints.map((point) => visibleExplanationPoint(point, card)).nonNulls.toList();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: FractionallySizedBox(
        heightFactor: 0.94,
        child: FocusTraversalGroup(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(alignment: AlignmentDirectional.centerEnd, child: CloseButton()),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Icon(usesAi ? Icons.auto_awesome : Icons.subject, color: accent),
                    const SizedBox(width: 8),
                    Semantics(
                      header: true,
                      child: Text(switch (_action) {
                        StudyAiAction.explain => usesAi ? s.deepExplainTitle : s.keyPointsTitle,
                        StudyAiAction.moreExamples => s.byoAiExamples,
                        StudyAiAction.checkSentence => s.byoAiCheck,
                      }, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                if (_demo) Text(stringsOf(context).demoModeBadge),
                if (explanation?.provider == 'builtin-heuristic') ...[
                  Text(s.privacyHeuristic),
                  if (_serverFallback) Text(s.privacyHeuristicExternalFallback),
                ],
                const SizedBox(height: 16),
                Text(card.front.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                if (card.front.subtitle != null && card.front.subtitle!.isNotEmpty)
                  Text(card.front.subtitle!, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 12),
                if (card.back.title.isNotEmpty)
                  Text(
                    card.back.title,
                    style: TextStyle(fontSize: 18, color: accent, fontWeight: FontWeight.w700),
                  ),
                if (card.back.subtitle != null && card.back.subtitle!.isNotEmpty)
                  Text(card.back.subtitle!, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                for (final block in card.back.blocks) ...[
                  const SizedBox(height: 10),
                  ContentBlockView(block: block, accent: accent, textAlign: TextAlign.start),
                ],
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: CardCommunityCredit(card: card),
                ),
                const SizedBox(height: 20),
                if (studyTasks)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        style: ReadingLayout.buttonStyle,
                        onPressed: _loading || _saving ? null : _loadExplanation,
                        child: Text(s.byoAiExplain),
                      ),
                      if (supportsAiExamples(card, widget.deck))
                        OutlinedButton(
                          style: ReadingLayout.buttonStyle,
                          onPressed: _loading || _saving
                              ? null
                              : () => _loadExplanation(action: StudyAiAction.moreExamples),
                          child: Text(s.byoAiExamples),
                        ),
                      if (studyLanguage(card, widget.deck) != null)
                        OutlinedButton(
                          style: ReadingLayout.buttonStyle,
                          onPressed: _loading || _saving ? null : _checkSentence,
                          child: Text(s.byoAiCheck),
                        ),
                    ],
                  ),
                if (_askedQuestion != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: accent.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.help_outline, size: 16, color: accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _askedQuestion!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_loading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                        const SizedBox(width: 10),
                        Text(
                          stringsOf(context).explainLoading,
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  )
                else ...[
                  if (_error != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(switch (_error) {
                        _TaskUnavailable() => s.aiTaskUnavailable,
                        final error => _byoFailed ? byoAiError(s, error) : localizedError(s, error!),
                      }, key: const ValueKey('explanation-error')),
                    ),
                    TextButton(
                      style: ReadingLayout.buttonStyle,
                      onPressed: () => _loadExplanation(question: _askedQuestion, action: _action, retry: true),
                      child: Text(s.retry),
                    ),
                  ],
                  // 付费请求仍在执行角色处理时，用同一请求 ID 取回结果，不会再次计费。
                  if (_error == null && _awaitingServerResult) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(s.explainStillPreparing, key: const ValueKey('explanation-pending')),
                    ),
                    TextButton(
                      style: ReadingLayout.buttonStyle,
                      onPressed: () => _loadExplanation(question: _askedQuestion, action: _action, retry: true),
                      child: Text(s.explainCheckAgain),
                    ),
                  ],
                  if (usesAi) Text(_byoText != null ? s.byoAiPhoneSource : s.byoAiServerSource),
                  if (_byoText case final text?) ...[
                    SelectableText(text, key: const ValueKey('byo-ai-result')),
                    if (_action == StudyAiAction.moreExamples &&
                        _session?.mode != ConnectionMode.demo &&
                        _session?.serverInfo.contentLifecycle == true)
                      OutlinedButton(
                        style: ReadingLayout.buttonStyle,
                        onPressed: _saving || _saved == true ? null : () => _saveExamples(text),
                        child: Text(s.byoAiPrivateCopy),
                      ),
                    if (_saved case final saved?)
                      Semantics(liveRegion: true, child: Text(saved ? s.byoAiCopySaved : s.genericError)),
                  ],
                ],
                if (!_loading && explanation != null) ...[
                  _SectionCard(
                    icon: Icons.bolt,
                    title: stringsOf(context).explainSummary,
                    accent: accent,
                    child: Text(explanation.summary, style: const TextStyle(fontSize: 15, height: 1.45)),
                  ),
                  const SizedBox(height: 12),
                  if (points != null && points.isNotEmpty) ...[
                    _SectionCard(
                      icon: Icons.auto_awesome_motion,
                      title: stringsOf(context).explainKeyPoints,
                      accent: accent,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final point in points)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '• ',
                                    style: TextStyle(color: accent, fontWeight: FontWeight.bold),
                                  ),
                                  Expanded(child: Text(point, style: const TextStyle(height: 1.4))),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (explanation.analogy.isNotEmpty)
                    _SectionCard(
                      icon: Icons.lightbulb_outline,
                      title: stringsOf(context).explainAnalogy,
                      accent: Theme.of(context).colorScheme.secondary,
                      child: Text(explanation.analogy, style: const TextStyle(height: 1.45)),
                    ),
                  if (explanation.followUpQuestions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      stringsOf(context).explainFollowUps,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final q in explanation.followUpQuestions)
                          ActionChip(
                            avatar: Icon(Icons.chat_bubble_outline, size: 15, color: accent),
                            label: Text(q, style: const TextStyle(fontSize: 12)),
                            onPressed: () => _loadExplanation(question: q),
                          ),
                      ],
                    ),
                  ],
                ],
                const SizedBox(height: 16),
                if (_action == StudyAiAction.explain)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('explain-question-field'),
                          controller: _questionController,
                          textInputAction: TextInputAction.send,
                          decoration: InputDecoration(
                            labelText: stringsOf(context).explainQuestionHint,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          ),
                          onSubmitted: (_) => _submitCustomQuestion(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        key: const ValueKey('explain-send-button'),
                        tooltip: stringsOf(context).explainAsk,
                        style: ReadingLayout.buttonStyle,
                        onPressed: _loading ? null : _submitCustomQuestion,
                        icon: const Icon(Icons.send, size: 18),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 服务端只返回了内置要点，没有完成例句或句子检查。
class _TaskUnavailable implements Exception {
  const _TaskUnavailable();
}

class _SentenceDialog extends StatefulWidget {
  const _SentenceDialog();

  @override
  State<_SentenceDialog> createState() => _SentenceDialogState();
}

class _SentenceDialogState extends State<_SentenceDialog> {
  String _sentence = '';

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return AlertDialog(
      scrollable: true,
      title: Text(s.byoAiCheck),
      content: TextField(
        key: const ValueKey('byo-ai-sentence'),
        decoration: InputDecoration(labelText: s.byoAiSentence),
        maxLength: studyAiSentenceLimit,
        minLines: 2,
        maxLines: 4,
        enableIMEPersonalizedLearning: false,
        onChanged: (value) => setState(() => _sentence = value.trim()),
      ),
      actions: [
        TextButton(
          style: ReadingLayout.buttonStyle,
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancelAction),
        ),
        FilledButton(
          key: const ValueKey('byo-ai-check-submit'),
          style: ReadingLayout.buttonStyle,
          onPressed: _sentence.isEmpty ? null : () => Navigator.pop(context, _sentence),
          child: Text(s.byoAiCheck),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.icon, required this.title, required this.accent, required this.child});

  final IconData icon;
  final String title;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
