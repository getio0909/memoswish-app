import 'package:flutter/material.dart';

/// 把测试字体换到整个主题：正文样式，以及由它派生、自带字体的对话框和占位文字。
ThemeData withFont(ThemeData theme, String family, {List<String>? fallback}) {
  TextStyle? apply(TextStyle? style) => style?.copyWith(fontFamily: family, fontFamilyFallback: fallback);
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamily: family, fontFamilyFallback: fallback),
    chipTheme: theme.chipTheme.copyWith(labelStyle: apply(theme.chipTheme.labelStyle)),
    dialogTheme: theme.dialogTheme.copyWith(
      titleTextStyle: apply(theme.dialogTheme.titleTextStyle),
      contentTextStyle: apply(theme.dialogTheme.contentTextStyle),
    ),
    inputDecorationTheme: theme.inputDecorationTheme.copyWith(hintStyle: apply(theme.inputDecorationTheme.hintStyle)),
  );
}
