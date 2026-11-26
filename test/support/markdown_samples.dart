/// 同一组恶意内容贯穿预算、紧凑卡片和初始富文本阅读页回归。
final hostileMarkdown = <String, String>{
  'spaced quotes at depth 33': '${'> ' * 33}x',
  'reviewer 7987-unit reproduction': '${('${'>' * 32} ') * 242}x',
  'footnote definition conceals quotes': '[^note]: ${('${'>' * 32} ') * 242}x',
  'task checkbox conceals quotes': '- [ ] ${('${'>' * 32} ') * 242}x',
  'nested unordered lists': List.generate(33, (i) => '${'  ' * i}- item').join('\n'),
  'nested ordered lists': List.generate(33, (i) => '${'   ' * i}1. item').join('\n'),
  'nested emphasis': '${'*a **b ' * 17}x${'** *' * 17}',
  'split emphasis delimiter consumption': '${'*' * 33}x${'*a' * 33}',
  'nested links and emphasis': '${'[**' * 33}x${'**](https://example.com)' * 33}',
  'mixed quote list and emphasis': '${'> - ' * 12}**[x](https://example.com)**',
};
