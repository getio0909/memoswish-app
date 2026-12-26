import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../l10n/localization.dart';
import 'reading_layout.dart';

/// 输入框的名称固定写在框的上方，点按、填写和报错时都不移动，也不改变字号。
///
/// 框里只放示例（`hintText`）。说明 [helper] 与错误 [error] 写在框的下方，和名称、框的左边对齐；
/// 出错时错误取代说明，框线变色。[child] 自己不写 `labelText`、`helperText` 和 `errorText`。
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, this.helper, this.error, required this.child});

  /// 对话框标题已经写明名称时留空。
  final String? label;
  final String? helper;
  final String? error;
  final Widget child;

  /// 用于 `buildCounter`：快写满时才显示字数。
  static Widget? counter(
    BuildContext context, {
    required int currentLength,
    required bool isFocused,
    required int? maxLength,
  }) => currentLength < maxLength! * 0.8 ? null : Text('$currentLength/$maxLength');

  /// 点名称等于点输入框。
  static void _focusField(BuildContext context) {
    void visit(Element element) {
      if (element is StatefulElement && element.state is EditableTextState) {
        final field = (element.state as EditableTextState).widget;
        if (field.focusNode.canRequestFocus) field.focusNode.requestFocus();
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final input = theme.inputDecorationTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        // 名称由输入框自己播报，这里不重复。
        if (label case final label?)
          ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _focusField(context),
              child: Text(label, style: ReadingLayout.groupHeading(context)),
            ),
          ),
        Semantics(
          label: label,
          validationResult: error == null ? SemanticsValidationResult.none : SemanticsValidationResult.invalid,
          child: Theme(
            data: error == null
                ? theme
                : theme.copyWith(
                    inputDecorationTheme: input.copyWith(
                      enabledBorder: input.errorBorder,
                      focusedBorder: input.focusedErrorBorder,
                    ),
                  ),
            child: child,
          ),
        ),
        if (error case final error?)
          FieldNote(error, error: true)
        else if (helper case final helper?)
          FieldNote(helper),
      ],
    );
  }
}

/// 输入框或一组选项下方的小字；错误出现时读屏会播报。
class FieldNote extends StatelessWidget {
  const FieldNote(this.text, {super.key, this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: error,
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: error ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 密码框：默认遮住，点眼睛可以看自己写了什么。
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.fieldKey,
    required this.label,
    required this.controller,
    this.helper,
    this.error,
    this.isNew = false,
    this.textInputAction,
    this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final TextEditingController controller;
  final String? helper;
  final String? error;
  final bool isNew;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return LabeledField(
      label: widget.label,
      helper: widget.helper,
      error: widget.error,
      child: TextField(
        key: widget.fieldKey,
        controller: widget.controller,
        obscureText: !_shown,
        enableSuggestions: false,
        autocorrect: false,
        textInputAction: widget.textInputAction,
        // 「下一项」默认会停在框里的「显示密码」上并收起键盘，这里再往后走一步。
        onEditingComplete: widget.textInputAction == TextInputAction.next
            ? () => FocusScope.of(context)
                ..nextFocus()
                ..nextFocus()
            : null,
        autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
        onChanged: widget.onChanged,
        decoration: InputDecoration(
          suffixIcon: IconButton(
            tooltip: _shown ? s.hidePassword : s.showPassword,
            icon: Icon(_shown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => _shown = !_shown),
          ),
        ),
      ),
    );
  }
}
