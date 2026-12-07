/// 长按呼出的交互式 AI 深度解析抽屉（展示背面内容、结构化解析、类比与追问对话）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/card.dart';
import '../../../domain/entities/repository_result.dart';
import '../../accessibility/motion.dart';
import '../../l10n/localization.dart';
import '../../providers.dart';
import '../../theme.dart';
import 'card_metadata.dart';
import 'code_block.dart';

/// 弹出 AI 深度解析抽屉。
Future<void> showDeepExplainDrawer(BuildContext context, LearnCard card) {
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: reduceMotionOf(context) ? AnimationStyle.noAnimation : null,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (context) => DeepExplainDrawer(card: card),
  );
}

/// 交互式 AI 深度解析抽屉组件。
class DeepExplainDrawer extends ConsumerStatefulWidget {
  /// 构造。
  const DeepExplainDrawer({super.key, required this.card});

  /// 目标卡片。
  final LearnCard card;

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
  int _requestGeneration = 0;

  Object? _session;
  bool get _current => mounted && identical(_session, ref.read(sessionProvider));

  @override
  void initState() {
    super.initState();
    _session = ref.read(sessionProvider);
    unawaited(_loadExplanation());
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _loadExplanation({String? question}) async {
    if (!_current) return;
    final generation = ++_requestGeneration;
    final trimmed = question?.trim();
    if (_current) {
      setState(() {
        _loading = true;
        _explanation = null;
        _error = null;
        if (trimmed != null && trimmed.isNotEmpty) {
          _askedQuestion = trimmed;
        }
      });
    }
    final result = await ref
        .read(feedRepositoryProvider)
        .explainCard(widget.card, question: trimmed, locale: widget.card.language);
    if (!_current || generation != _requestGeneration) return;
    setState(() {
      _loading = false;
      _demo = result is Demo<CardExplanation>;
      switch (result) {
        case RepositoryData<CardExplanation>(:final value):
          _explanation = value;
        case Failed<CardExplanation>(:final error):
          _error = error;
      }
    });
  }

  void _submitCustomQuestion() {
    final text = _questionController.text.trim();
    if (text.isEmpty || _loading) {
      return;
    }
    _questionController.clear();
    unawaited(_loadExplanation(question: text));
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
                    Icon(Icons.auto_awesome, color: accent),
                    const SizedBox(width: 8),
                    Text(
                      stringsOf(context).deepExplainTitle,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    if (explanation != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          explanation.provider,
                          style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
                if (_demo) Text(stringsOf(context).demoModeBadge),
                if (explanation?.provider == 'builtin-heuristic')
                  Text(stringsOf(context).privacyHeuristic, key: const ValueKey('heuristic-disclosure')),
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
                else if (_error != null) ...[
                  Text(localizedError(stringsOf(context), _error!), key: const ValueKey('explanation-error')),
                  TextButton(
                    onPressed: () => _loadExplanation(question: _askedQuestion),
                    child: Text(stringsOf(context).retry),
                  ),
                ] else if (explanation != null) ...[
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
