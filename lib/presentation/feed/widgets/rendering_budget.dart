/// 富文本预算只约束本地展示，超过预算时保留完整原文。
abstract final class RenderingBudget {
  static const markdownUnits = 16384;
  static const codeUnits = 8192;
  static const codeLines = 200;
  static const codeLineUnits = 512;
  static const mathUnits = 2048;
  static const nesting = 32;
  static const tableCells = 400;

  static final _listMarker = RegExp(r'(?:[-+*]|[0-9]{1,9}[.)])(?=[ \t]|$)');
  static final _footnoteMarker = RegExp(r'\[\^[^\] \x00\t]+\]:[ \t]*');
  static final _taskMarker = RegExp(r'\[[ xX]\](?=[ \t])');
  static final _inlineMarker = RegExp(r'\*+|_+|~+|\[|\]');

  /// 解析前保守估算整个段落的深度上界，不依赖递归解析或连续分隔符。
  static bool markdown(String source) {
    if (source.length > markdownUnits || RegExp(r'[>*_`]{33}|^ {64}', multiLine: true).hasMatch(source)) return false;
    var blockDepth = 0;
    var inlineMarkers = 0;
    var brackets = 0;
    for (final line in source.split(RegExp(r'\r\n?|\n'))) {
      var offset = 0;
      var prefixDepth = 0;
      while (offset < line.length) {
        final unit = line.codeUnitAt(offset);
        if (unit == 32 || unit == 9) {
          // 缩进按列保守计数，列表容器和条目各占一层。
          prefixDepth += unit == 9 ? 4 : 1;
          offset++;
        } else if (unit == 62) {
          prefixDepth++;
          offset++;
          if (offset < line.length && line.codeUnitAt(offset) == 32) offset++;
        } else {
          final list = _listMarker.matchAsPrefix(line, offset);
          // 脚注定义和任务框也会被上游剥去，再递归解析其后的块前缀。
          final marker = list ?? _footnoteMarker.matchAsPrefix(line, offset) ?? _taskMarker.matchAsPrefix(line, offset);
          if (marker == null) break;
          prefixDepth += list != null ? 2 : 1;
          offset = marker.end;
          if (offset < line.length && line.codeUnitAt(offset) == 32) offset++;
        }
        if (prefixDepth > nesting) return false;
      }
      final content = line.substring(offset);
      if (content.trim().isEmpty) {
        blockDepth = 0;
        inlineMarkers = 0;
        brackets = 0;
        continue;
      }
      if (prefixDepth > blockDepth) blockDepth = prefixDepth;
      for (final marker in _inlineMarker.allMatches(content)) {
        final unit = content.codeUnitAt(marker.start);
        if (unit == 91) brackets++;
        if (unit == 93 && brackets > 0) brackets--;
        if (brackets > nesting) return false;
        // 每个分隔字符均计数，覆盖同一连续标记分多次消耗的嵌套情形。
        inlineMarkers += marker.end - marker.start;
      }
      if (blockDepth + (inlineMarkers + 1) ~/ 2 > nesting) return false;
    }
    return true;
  }

  static bool code(String source) =>
      source.length <= codeUnits &&
      '\n'.allMatches(source).length < codeLines &&
      source.split('\n').every((line) => line.length <= codeLineUnits);

  static bool math(String source) {
    if (source.isEmpty || source.length > mathUnits) return false;
    var depth = 0;
    for (final unit in source.codeUnits) {
      if (unit == 123) depth++;
      if (unit == 125) depth--;
      if (depth > nesting || depth < 0) return false;
    }
    return depth == 0;
  }
}
