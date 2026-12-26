import 'package:flutter/material.dart';

import '../layout/app_sheet.dart';
import '../layout/setting_row.dart';
import 'app_localizations.dart';
import 'localization.dart';

class InterfaceLanguageTile extends StatelessWidget {
  const InterfaceLanguageTile({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  String _label(AppLocalizations s, String locale) => switch (locale) {
    'zh' => s.localeZh,
    'en' => s.localeEn,
    _ => s.themeSystem,
  };

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return SettingChoice<String>(
      icon: Icons.language_outlined,
      title: s.languageLabel,
      value: value,
      options: [
        for (final locale in ['system', 'zh', 'en']) SheetOption(locale, _label(s, locale)),
      ],
      onChanged: onChanged,
    );
  }
}
