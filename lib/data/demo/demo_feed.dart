/// 不连接服务器也能试用的演示卡片：用界面的语言讲解，正面只有问题。
library;

import '../../domain/domain.dart';
import '../../domain/local_card_explanation.dart';

/// 构建演示信息流页（可按 [deckId] 过滤）。
FeedPage buildDemoFeedPage({String? deckId, String language = 'en'}) {
  final allItems = [
    for (final (slot, card) in demoCardsIn(language).indexed) FeedItem(slot: slot, reason: FeedReason.new_, card: card),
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

/// 构建演示 / 离线模式下的学习统计。
LearningStats buildDemoLearningStats({String? deckId, String language = 'en'}) {
  final cards = demoCardsIn(language).where((c) => deckId == null || c.deckId == deckId).toList();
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
List<LearnCard> buildDemoStarredCards({String? deckId, String language = 'en'}) {
  final cards = demoCardsIn(language);
  return deckId == null ? [cards.first] : cards.where((c) => c.deckId == deckId).toList();
}

/// 构建演示 / 离线模式下的卡组内容包。
DeckPack buildDemoDeckPack(String deckId, {String language = 'en'}) {
  final decks = demoDecksIn(language);
  final deck = decks.firstWhere((d) => d.id == deckId, orElse: () => decks.first);
  final cards = demoCardsIn(language).where((c) => c.deckId == deck.id).toList();
  return DeckPack(version: '1.0', deck: deck, cards: cards, exportedAt: DateTime.utc(2026, 9, 21, 16, 18, 20));
}

/// 为演示卡片提供固定时间的本地要点。
CardExplanation buildDemoCardExplanation(LearnCard card, {String? question, String? locale}) =>
    buildLocalCardExplanation(
      card,
      question: question,
      locale: locale,
      generatedAt: DateTime.utc(2026, 9, 21, 16, 16, 40),
    );

/// 界面语言对应的演示卡组；没有这种语言时用英文。
List<Deck> demoDecksIn(String language) => _decks[language] ?? demoDecks;

/// 界面语言对应的演示卡片；没有这种语言时用英文。
List<LearnCard> demoCardsIn(String language) => _cards[language] ?? demoCards;

final List<Deck> demoDecks = _decks['en']!;
final List<LearnCard> demoCards = _cards['en']!;

final _created = DateTime.utc(2026, 9, 21, 14, 13, 20);

Deck _deck(String id, String language, String title, String description) =>
    Deck(id: id, title: title, description: description, language: language, cardCount: 1, createdAt: _created);

LearnCard _card(
  String id,
  String deckId, {
  required String language,
  String template = 'term',
  required CardFace front,
  required CardFace back,
}) => LearnCard(
  id: id,
  deckId: deckId,
  template: template,
  language: language,
  front: front,
  back: back,
  revision: 1,
  createdAt: _created,
  updatedAt: _created,
);

const _serendipity = CardFace(title: 'serendipity', titleLang: 'en-US', subtitle: '/ˌserənˈdɪpəti/');
const _massEnergy = MathBlock(latex: 'E = mc^2', display: true);
const _tryOperator = CodeBlock(
  language: 'rust',
  source:
      'fn read_port(s: &str) -> Result<u16, ParseIntError> {\n'
      '    let port = s.trim().parse::<u16>()?;\n'
      '    Ok(port)\n'
      '}',
  highlightLines: [2],
);

final Map<String, List<Deck>> _decks = {
  'en': [
    _deck('deck-en-b2', 'en-US', 'Words worth knowing', 'English words to enjoy using.'),
    _deck('deck-capitals', 'en-US', 'Capitals people mix up', 'The ones that are not the biggest city.'),
    _deck('deck-physics-101', 'en-US', 'Physics in one line', 'What the famous formulas say.'),
    _deck('deck-spanish', 'es-ES', 'First Spanish words', 'Words for getting around.'),
    _deck('deck-rust-core', 'en-US', 'Rust basics', 'Small pieces of Rust and what they do.'),
  ],
  'zh': [
    _deck('deck-en-b2', 'en-US', '英语单词', '值得记住的英语单词。'),
    _deck('deck-capitals', 'zh-CN', '容易记错的首都', '首都不一定是最大的城市。'),
    _deck('deck-physics-101', 'zh-CN', '一句话物理', '有名的公式说了什么。'),
    _deck('deck-zh-idiom', 'zh-CN', '成语故事', '出自古书的成语。'),
    _deck('deck-rust-core', 'zh-CN', 'Rust 入门', '几行 Rust 代码和它的作用。'),
  ],
};

final Map<String, List<LearnCard>> _cards = {
  'en': [
    _card(
      'demo-vocab-serendipity',
      'deck-en-b2',
      language: 'en-US',
      front: _serendipity,
      back: const CardFace(
        title: 'Finding something good without looking for it',
        blocks: [QuoteBlock(text: 'It was pure serendipity that we met.', lang: 'en-US')],
      ),
    ),
    _card(
      'demo-capital-australia',
      'deck-capitals',
      template: 'qa',
      language: 'en-US',
      front: const CardFace(title: 'What is the capital of Australia?'),
      back: const CardFace(
        title: 'Canberra',
        blocks: [
          TextBlock(text: 'Many people say Sydney. Canberra was built as a compromise between Sydney and Melbourne.'),
        ],
      ),
    ),
    _card(
      'demo-physics-mass-energy',
      'deck-physics-101',
      template: 'formula',
      language: 'en-US',
      front: const CardFace(
        title: 'What does this formula say?',
        subtitle: 'Albert Einstein · 1905',
        blocks: [_massEnergy],
      ),
      back: const CardFace(
        title: 'Mass is a form of energy',
        blocks: [
          TextBlock(text: '**E** is energy, **m** is mass and **c** is the speed of light.'),
          TableBlock(
            header: ['Symbol', 'Unit'],
            rows: [
              ['E', 'J'],
              ['m', 'kg'],
              ['c', 'm/s'],
            ],
          ),
        ],
      ),
    ),
    _card(
      'demo-spanish-library',
      'deck-spanish',
      language: 'es-ES',
      front: const CardFace(title: 'la biblioteca', titleLang: 'es-ES'),
      back: const CardFace(
        title: 'the library',
        blocks: [
          QuoteBlock(text: '¿Dónde está la biblioteca?', lang: 'es-ES'),
          TextBlock(text: 'Where is the library? A bookshop is **la librería**.'),
        ],
      ),
    ),
    _card(
      'demo-code-rust-try',
      'deck-rust-core',
      template: 'code',
      language: 'en-US',
      front: const CardFace(title: 'What does `?` do in Rust?', blocks: [_tryOperator]),
      back: const CardFace(
        title: 'Unwraps the value, or returns the error early',
        blocks: [
          ListBlock(
            ordered: true,
            items: ['`Ok(v)`: carries on with `v`', '`Err(e)`: converts the error and returns it'],
          ),
        ],
      ),
    ),
  ],
  'zh': [
    _card(
      'demo-vocab-serendipity',
      'deck-en-b2',
      language: 'en-US',
      front: _serendipity,
      back: const CardFace(
        title: '意外发现美好事物的运气',
        blocks: [
          QuoteBlock(text: 'It was pure serendipity that we met.', lang: 'en-US'),
          TextBlock(text: '我们相遇纯属机缘巧合。'),
        ],
      ),
    ),
    _card(
      'demo-capital-australia',
      'deck-capitals',
      template: 'qa',
      language: 'zh-CN',
      front: const CardFace(title: '澳大利亚的首都是哪里？'),
      back: const CardFace(
        title: '堪培拉',
        blocks: [TextBlock(text: '很多人会答悉尼。悉尼和墨尔本争着当首都，最后在两座城市之间新建了堪培拉。')],
      ),
    ),
    _card(
      'demo-physics-mass-energy',
      'deck-physics-101',
      template: 'formula',
      language: 'zh-CN',
      front: const CardFace(title: '质能方程说了什么？', subtitle: '爱因斯坦 · 1905', blocks: [_massEnergy]),
      back: const CardFace(
        title: '质量也是一种能量',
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
    ),
    _card(
      'demo-chinese-idiom',
      'deck-zh-idiom',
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
    ),
    _card(
      'demo-code-rust-try',
      'deck-rust-core',
      template: 'code',
      language: 'zh-CN',
      front: const CardFace(title: 'Rust 里的 `?` 有什么作用？', blocks: [_tryOperator]),
      back: const CardFace(
        title: '取出成功的值，出错时提前返回',
        blocks: [
          ListBlock(ordered: true, items: ['`Ok(v)`：取出 `v` 继续执行', '`Err(e)`：转换错误类型并立刻返回']),
        ],
      ),
    ),
  ],
};
