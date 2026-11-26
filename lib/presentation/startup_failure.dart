import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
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
  late Locale locale = resolveAppLocale(WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag());

  @override
  Widget build(BuildContext context) => MaterialApp(
    locale: locale,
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
              TextButton(
                onPressed: () => setState(() => locale = Locale(locale.languageCode == 'en' ? 'zh' : 'en')),
                child: Text('${s.languageLabel}: ${s.localeZh} / ${s.localeEn}'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
