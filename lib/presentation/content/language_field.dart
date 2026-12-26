import 'package:flutter/material.dart';

import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/deck_labels.dart';
import '../layout/labeled_field.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';

/// 常见语言直接选择；其他语言填写代码。
class LanguageField extends StatefulWidget {
  const LanguageField({super.key, required this.controller, this.onChanged});

  final TextEditingController controller;
  final VoidCallback? onChanged;

  @override
  State<LanguageField> createState() => _LanguageFieldState();
}

class _LanguageFieldState extends State<LanguageField> {
  late bool _other = !deckLanguages.containsKey(widget.controller.text);

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        SectionCard.rows(
          children: [
            SettingChoice<String>(
              key: const ValueKey('deck-language'),
              title: s.contentLanguage,
              value: _other ? '' : widget.controller.text,
              options: [
                for (final MapEntry(:key, :value) in deckLanguages.entries) SheetOption(key, value),
                SheetOption('', s.catalogOtherLanguage),
              ],
              onChanged: (value) {
                setState(() {
                  _other = value.isEmpty;
                  widget.controller.text = value;
                });
                widget.onChanged?.call();
              },
            ),
          ],
        ),
        if (_other)
          LabeledField(
            label: s.contentLanguageCode,
            child: TextField(
              key: const ValueKey('deck-language-code'),
              controller: widget.controller,
              maxLength: 64,
              buildCounter: LabeledField.counter,
            ),
          ),
      ],
    );
  }
}
