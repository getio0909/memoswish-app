import 'entities/card.dart';

/// 仅从已显示的卡片内容提取本地要点。
CardExplanation buildLocalCardExplanation(
  LearnCard card, {
  String? question,
  String? locale,
  required DateTime generatedAt,
}) {
  final q = question?.trim();
  final frontTitle = card.front.title;
  final backTitle = card.back.title.isNotEmpty ? card.back.title : card.back.primaryText;
  if (locale?.startsWith('en') == true) {
    return CardExplanation(
      cardId: card.id,
      summary: backTitle.isEmpty ? frontTitle : '$frontTitle: $backTitle',
      keyPoints: [
        if (card.front.primaryText.isNotEmpty) card.front.primaryText,
        if (card.back.primaryText.isNotEmpty) card.back.primaryText,
      ],
      analogy: 'Recall the answer in your own words before turning the card over.',
      provider: 'builtin-heuristic',
      generatedAt: generatedAt,
    );
  }
  final baseSummary = backTitle.isNotEmpty ? '$frontTitle：$backTitle' : '$frontTitle 的核心概念拆解。';
  final summary = (q != null && q.isNotEmpty) ? '针对「$q」：$baseSummary' : baseSummary;

  final keyPoints = <String>[
    if (card.front.subtitle != null && card.front.subtitle!.isNotEmpty) '核心提示 / 标注：${card.front.subtitle}',
    if (card.front.primaryText.isNotEmpty) '正面语境：${card.front.primaryText}',
    if (card.back.primaryText.isNotEmpty) '释义展开：${card.back.primaryText}',
    if (card.tags.isNotEmpty) '关联标签：${card.tags.map((t) => '#$t').join(' ')}',
  ];
  if (keyPoints.isEmpty) {
    keyPoints.add('结合正反面内容建立主动回忆线索。');
  }

  final analogy = switch (card.template) {
    'code' => '就像流水线上的自动安检门：正常包裹直接放行，异常包裹立刻退回起点。',
    'formula' => '把复杂现象压缩成一把万能钥匙，抓住了量纲关系就抓住了物理直觉。',
    _ => '就像去书店找工具书，却在旁边书架偶遇了改变视野的灵感。',
  };

  final followUps = <String>['$frontTitle 在真实场景中怎么应用？', '$frontTitle 最容易混淆的近似概念是什么？', '如何用一句话向初学者解释 $frontTitle？'];

  return CardExplanation(
    cardId: card.id,
    summary: summary,
    keyPoints: keyPoints,
    analogy: analogy,
    followUpQuestions: followUps,
    provider: 'builtin-heuristic',
    generatedAt: generatedAt,
  );
}
