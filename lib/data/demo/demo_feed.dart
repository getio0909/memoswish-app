/// 多学科演示卡片与离线示例信息流（词汇、Rust 代码、物理公式、中文成语）。
library;

import '../../domain/domain.dart';

/// 构建包含多学科卡片的演示信息流页（可按 [deckId] 过滤）。
FeedPage buildDemoFeedPage({String? deckId}) {
  final allItems = <FeedItem>[
    FeedItem(slot: 0, reason: FeedReason.new_, card: demoCards[0]),
    FeedItem(slot: 1, reason: FeedReason.due, card: demoCards[1], retrievability: 0.82),
    FeedItem(slot: 2, reason: FeedReason.reinforce, card: demoCards[2], retrievability: 0.74),
    FeedItem(slot: 3, reason: FeedReason.surprise, card: demoCards[3]),
  ];
  final items = deckId == null ? allItems : allItems.where((i) => i.card.deckId == deckId).toList();
  return FeedPage(
    sessionId: 'sess_demo',
    items: items,
    nextCursor: 's:${items.length}',
    prefetch: PrefetchManifest(
      windowBefore: 3,
      windowAfter: 5,
      entries: [
        for (final item in items)
          PrefetchEntry(slot: item.slot, cardId: item.card.id, priority: item.slot, assets: item.card.assets),
      ],
    ),
    generatedAt: DateTime.utc(2026, 9, 21, 16, 13, 20),
  );
}

/// 跨学科演示卡组列表。
final List<Deck> demoDecks = [
  Deck(
    id: 'deck-en-b2',
    title: 'English Vocabulary Starter',
    description: 'High-frequency B2 words.',
    language: 'en-US',
    tags: const ['english', 'b2'],
    cardCount: 1,
    createdAt: DateTime.utc(2026, 9, 21, 14, 13, 20),
  ),
  Deck(
    id: 'deck-rust-core',
    title: 'Rust Core Idioms',
    description: 'Essential Rust syntax and error handling.',
    language: 'en-US',
    tags: const ['rust'],
    cardCount: 1,
    createdAt: DateTime.utc(2026, 9, 21, 14, 13, 25),
  ),
  Deck(
    id: 'deck-physics-101',
    title: 'Modern Physics 101',
    description: 'Foundational equations of modern physics.',
    language: 'zh-CN',
    tags: const ['physics'],
    cardCount: 1,
    createdAt: DateTime.utc(2026, 9, 21, 14, 13, 30),
  ),
  Deck(
    id: 'deck-zh-idiom',
    title: '中华经典成语',
    description: '源自先秦诸子百家的成语故事。',
    language: 'zh-CN',
    tags: const ['chinese', 'idiom'],
    cardCount: 1,
    createdAt: DateTime.utc(2026, 9, 21, 14, 13, 35),
  ),
];

/// 构建演示 / 离线模式下的学习统计。
LearningStats buildDemoLearningStats({String? deckId}) {
  final cards = deckId == null ? demoCards : demoCards.where((c) => c.deckId == deckId).toList();
  final total = cards.length;
  final seen = total > 0 ? (total * 0.75).ceil() : 0;
  final due = total > 1 ? 1 : 0;
  final starred = total > 0 ? 1 : 0;
  return LearningStats(
    totalCards: total,
    seenCards: seen,
    dueCards: due,
    starredCards: starred,
    averageRetrievability: total == 0 ? 0.0 : 0.85,
    totalExposures: total * 3,
  );
}

/// 构建演示 / 离线模式下的重点收藏卡片列表。
List<LearnCard> buildDemoStarredCards({String? deckId}) {
  final cards = deckId == null ? [demoCards.first] : demoCards.where((c) => c.deckId == deckId).toList();
  return cards;
}

/// 构建演示 / 离线模式下的卡组内容包。
DeckPack buildDemoDeckPack(String deckId) {
  final deck = demoDecks.firstWhere((d) => d.id == deckId, orElse: () => demoDecks.first);
  final cards = demoCards.where((c) => c.deckId == deck.id).toList();
  return DeckPack(
    version: '1.0',
    deck: deck,
    cards: cards.isEmpty ? [demoCards.first] : cards,
    exportedAt: DateTime.utc(2026, 9, 21, 16, 18, 20),
  );
}

/// 为指定卡片生成离线启发式 AI 深度解析（支持追问 [question]）。
CardExplanation buildDemoCardExplanation(LearnCard card, {String? question, String? locale}) {
  final q = question?.trim();
  final frontTitle = card.front.title;
  final backTitle = card.back.title.isNotEmpty ? card.back.title : card.back.primaryText;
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
    generatedAt: DateTime.utc(2026, 9, 21, 16, 16, 40),
  );
}

/// 跨学科演示卡片列表：英语词汇、Rust 代码、物理公式、中文成语。
final List<LearnCard> demoCards = [
  LearnCard(
    id: 'demo-vocab-serendipity',
    deckId: 'deck-en-b2',
    template: 'term',
    language: 'en-US',
    front: const CardFace(
      title: 'serendipity',
      subtitle: '/ˌserənˈdɪpəti/',
      blocks: [TextBlock(text: 'Finding something good without looking for it.')],
    ),
    back: const CardFace(
      title: '意外发现美好事物的运气',
      blocks: [
        QuoteBlock(text: 'It was pure serendipity that we met.'),
        TextBlock(text: '我们相遇纯属机缘巧合。'),
      ],
    ),
    tags: const ['english', 'b2'],
    attributes: const {'cefr': 'B2', 'pos': 'noun'},
    visual: const CardVisual(background: '#101018', accent: '#FE2C55'),
    revision: 1,
    createdAt: DateTime.utc(2026, 9, 21, 14, 13, 20),
    updatedAt: DateTime.utc(2026, 9, 21, 14, 13, 20),
  ),
  LearnCard(
    id: 'demo-code-rust-try',
    deckId: 'deck-rust-core',
    template: 'code',
    language: 'en-US',
    front: const CardFace(
      title: 'What does `?` do in Rust?',
      subtitle: 'Error propagation operator',
      blocks: [
        CodeBlock(
          language: 'rust',
          source: 'fn read_port(s: &str) -> Result<u16, ParseIntError> {\n    let port = s.trim().parse::<u16>()?;\n    Ok(port)\n}',
          highlightLines: [2],
        ),
      ],
    ),
    back: const CardFace(
      title: 'Unwraps Ok/Some or returns Err/None early',
      blocks: [
        TextBlock(text: '自动调用 `From::from` 转换错误类型并提前返回。'),
        ListBlock(ordered: true, items: ['匹配 `Ok(v)` 时解包继续执行', '匹配 `Err(e)` 时经 `From` 转换并立刻 `return`']),
      ],
    ),
    tags: const ['rust', 'error-handling'],
    attributes: const {'edition': '2024', 'topic': 'Result'},
    visual: const CardVisual(background: '#0D131A', accent: '#FF6B35'),
    revision: 1,
    createdAt: DateTime.utc(2026, 9, 21, 14, 13, 25),
    updatedAt: DateTime.utc(2026, 9, 21, 14, 13, 25),
  ),
  LearnCard(
    id: 'demo-physics-mass-energy',
    deckId: 'deck-physics-101',
    template: 'formula',
    language: 'zh-CN',
    front: const CardFace(
      title: '质能方程说了什么？',
      subtitle: 'Albert Einstein · 1905',
      blocks: [MathBlock(latex: 'E = mc^2', display: true)],
    ),
    back: const CardFace(
      title: '质量与能量可以相互转化',
      blocks: [
        TextBlock(text: '**E** 是能量，**m** 是质量，**c** 是光速。'),
        TableBlock(
          header: ['符号', '单位'],
          rows: [
            ['E', 'J'],
            ['m', 'kg'],
            ['c', 'm/s'],
          ],
        ),
      ],
    ),
    tags: const ['physics', 'relativity'],
    attributes: const {'field': 'physics', 'year': 1905},
    visual: const CardVisual(background: '#0B1021', accent: '#25F4EE'),
    revision: 1,
    createdAt: DateTime.utc(2026, 9, 21, 14, 13, 30),
    updatedAt: DateTime.utc(2026, 9, 21, 14, 13, 30),
  ),
  LearnCard(
    id: 'demo-chinese-idiom',
    deckId: 'deck-zh-idiom',
    template: 'term',
    language: 'zh-CN',
    front: const CardFace(
      title: '庖丁解牛',
      subtitle: 'páo dīng jiě niú',
      blocks: [QuoteBlock(text: '彼节者有间，而刀刃者无厚；以无厚入有间，恢恢乎其于游刃必有余地矣。', source: '《庄子·养生主》')],
    ),
    back: const CardFace(
      title: '比喻经过反复实践，掌握客观规律后做事得心应手',
      blocks: [
        TextBlock(text: '近义词：**游刃有余**、驾轻就熟。'),
        LinkBlock(
          url: 'https://zh.wikisource.org/wiki/%E8%8E%8A%E5%AD%90/%E9%A4%8A%E7%94%9F%E4%B8%BB',
          title: '《庄子·养生主》原文',
        ),
      ],
    ),
    tags: const ['chinese', 'idiom'],
    attributes: const {'dynasty': '战国', 'author': '庄周'},
    visual: const CardVisual(background: '#171219', accent: '#F59E0B'),
    revision: 1,
    createdAt: DateTime.utc(2026, 9, 21, 14, 13, 35),
    updatedAt: DateTime.utc(2026, 9, 21, 14, 13, 35),
  ),
];
