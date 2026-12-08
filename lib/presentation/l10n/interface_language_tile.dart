import 'package:flutter/material.dart';

import '../accessibility/motion.dart';
import '../layout/reading_layout.dart';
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
    return ListTile(
      leading: const Icon(Icons.language_outlined),
      title: Text(s.languageLabel),
      subtitle: Text(_label(s, value)),
      onTap: () async {
        final selected = await showDialog<String>(
          context: context,
          animationStyle: motionStyleOf(context),
          builder: (dialog) {
            final strings = stringsOf(dialog);
            return AlertDialog(
              scrollable: true,
              title: Text(strings.languageLabel),
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: ReadingLayout.gap,
                children: [
                  for (final locale in ['system', 'zh', 'en'])
                    ListTile(
                      title: Text(_label(strings, locale)),
                      selected: locale == value,
                      minTileHeight: 48,
                      trailing: locale == value ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.pop(dialog, locale),
                    ),
                ],
              ),
              actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(strings.cancelAction))],
            );
          },
        );
        if (context.mounted && selected != null) onChanged(selected);
      },
    );
  }
}
