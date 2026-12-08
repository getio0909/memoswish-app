import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'l10n/interface_language_tile.dart';
import 'l10n/localization.dart';
import 'layout/screen_list.dart';
import 'theme.dart';

/// 启动失败也可切换语言；发行核验之前不读取偏好或凭据。
class StartupFailureApp extends StatefulWidget {
  const StartupFailureApp({super.key, required this.onRetry});
  final VoidCallback onRetry;

  @override
  State<StartupFailureApp> createState() => _StartupFailureAppState();
}

class _StartupFailureAppState extends State<StartupFailureApp> {
  String _language = 'system';

  @override
  Widget build(BuildContext context) => MaterialApp(
    locale: _language == 'system' ? null : resolveAppLocale(_language),
    localeListResolutionCallback: resolvePlatformLocale,
    theme: buildMemoswishTheme(brightness: Brightness.light),
    darkTheme: buildMemoswishTheme(),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Builder(
      builder: (context) {
        final s = stringsOf(context);
        return Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          body: ScreenList(
            children: [
              Text(s.startupUnavailable),
              TextButton(onPressed: widget.onRetry, child: Text(s.retryAction)),
              InterfaceLanguageTile(value: _language, onChanged: (locale) => setState(() => _language = locale)),
            ],
          ),
        );
      },
    ),
  );
}
