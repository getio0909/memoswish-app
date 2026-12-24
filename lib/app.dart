/// 应用根组件。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'domain/domain.dart';
import 'presentation/account/workspace_screen.dart';
import 'presentation/appearance/appearance_background.dart';
import 'presentation/appearance/appearance_controller.dart';
import 'presentation/community/community_providers.dart';
import 'presentation/community/guest_feed.dart';
import 'presentation/connect/connect_controller.dart';
import 'presentation/connect/connect_screen.dart';
import 'presentation/diagnostics/diagnostic_controller.dart';
import 'presentation/diagnostics/diagnostic_hooks.dart';
import 'presentation/feed/feed_screen.dart';
import 'presentation/l10n/app_localizations.dart';
import 'presentation/l10n/localization.dart';
import 'presentation/layout/screen_list.dart';
import 'presentation/privacy/privacy_controller.dart';
import 'presentation/privacy/privacy_screen.dart';
import 'presentation/providers.dart';
import 'presentation/settings/server_info_provider.dart';
import 'presentation/theme.dart';

/// Memoswish 应用。
class MemoswishApp extends ConsumerStatefulWidget {
  /// 构造。
  const MemoswishApp({super.key, this.onFirstMeaningfulFrame});
  final VoidCallback? onFirstMeaningfulFrame;

  @override
  ConsumerState<MemoswishApp> createState() => _MemoswishAppState();
}

class _MemoswishAppState extends ConsumerState<MemoswishApp> with WidgetsBindingObserver {
  bool _nativeReduceMotion = false;
  final _navigator = GlobalKey<NavigatorState>();
  late final SessionResources _resources;
  late final DiagnosticHooks _diagnosticHooks;

  @override
  void initState() {
    super.initState();
    _nativeReduceMotion = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.reduceMotion;
    WidgetsBinding.instance.addObserver(this);
    _diagnosticHooks = DiagnosticHooks(
      (category, error, stack) => ref.read(diagnosticControllerProvider.notifier).capture(category, error, stack),
    )..install();
    _resources = ref.read(sessionResourcesProvider);
    _resources.register(_closeRoutes);
  }

  @override
  void didChangeAccessibilityFeatures() {
    final reduceMotion = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.reduceMotion;
    if (reduceMotion != _nativeReduceMotion) setState(() => _nativeReduceMotion = reduceMotion);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(liveServerInfoProvider);
  }

  Future<void> _closeRoutes() async {
    // 同步弹出私有路由，使调用方收到关闭结果，再安装下一会话。
    _navigator.currentState?.popUntil((route) => route.isFirst);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _diagnosticHooks.dispose();
    _resources.unregister(_closeRoutes);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(diagnosticControllerProvider);
    ref.listen(liveServerInfoProvider, (_, _) {});
    final language = ref.watch(settingsProvider.select((settings) => settings.locale));
    return MaterialApp(
      navigatorKey: _navigator,
      locale: language == 'system' ? null : resolveAppLocale(language),
      localeListResolutionCallback: resolvePlatformLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      onGenerateTitle: (context) => stringsOf(context).appName,
      debugShowCheckedModeBanner: false,
      theme: buildMemoswishTheme(brightness: Brightness.light),
      darkTheme: buildMemoswishTheme(),
      themeMode: ref.watch(appearanceProvider).mode,
      builder: (context, child) {
        final scheme = Theme.of(context).colorScheme;
        final icons = scheme.brightness == Brightness.dark ? Brightness.light : Brightness.dark;
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: _nativeReduceMotion || MediaQuery.disableAnimationsOf(context)),
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarBrightness: scheme.brightness,
              statusBarIconBrightness: icons,
              systemNavigationBarColor: scheme.surface,
              systemNavigationBarIconBrightness: icons,
            ),
            child: AppearanceBackground(child: child!),
          ),
        );
      },
      themeAnimationDuration: Duration.zero,
      home: _AppearanceGate(onFirstMeaningfulFrame: widget.onFirstMeaningfulFrame),
    );
  }
}

/// 保持原有根路由入口，在私有背景归属确定后进入学习界面。
class _AppearanceGate extends ConsumerWidget {
  const _AppearanceGate({this.onFirstMeaningfulFrame});
  final VoidCallback? onFirstMeaningfulFrame;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceInitializationProvider);
    if (appearance.hasError) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onFirstMeaningfulFrame?.call());
      final s = stringsOf(context);
      return Scaffold(
        body: ScreenList(
          children: [
            Text(s.startupUnavailable),
            TextButton(onPressed: () => ref.invalidate(appearanceInitializationProvider), child: Text(s.retryAction)),
          ],
        ),
      );
    }
    if (appearance.isLoading) {
      return const SizedBox.expand();
    }
    return RootGate(onFirstMeaningfulFrame: onFirstMeaningfulFrame);
  }
}

/// 根路由：未连接显示连接页，已连接显示信息流。
class RootGate extends ConsumerStatefulWidget {
  /// 构造。
  const RootGate({super.key, this.onFirstMeaningfulFrame});
  final VoidCallback? onFirstMeaningfulFrame;

  @override
  ConsumerState<RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<RootGate> {
  bool _choosingServer = false;
  bool _fromGuest = false;
  bool _browseExplicitly = false;
  bool _reportedFirstFrame = false;

  void _browse() {
    ref.read(pendingCommunityIntentProvider.notifier).set(null);
    ref.invalidate(connectControllerProvider);
    setState(() {
      _choosingServer = false;
      _fromGuest = false;
      _browseExplicitly = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final restoring = ref.watch(sessionRestorationProvider);
    final busy = ref.watch(sessionBusyProvider);
    if (restoring.isLoading || busy) {
      // 认证转换保留原有隔离，初次恢复期间启动画面继续由系统承载。
      return _reportedFirstFrame
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : const SizedBox.expand();
    }
    if (!_reportedFirstFrame) {
      _reportedFirstFrame = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFirstMeaningfulFrame?.call();
      });
    }
    if (session == null) {
      final publicUrl = ref.watch(publicServerUrlProvider);
      final firstRun =
          publicUrl != null &&
          ref.watch(sessionNoticeProvider) == null &&
          ref.read(sessionProvider.notifier).restorationError == null &&
          ref.read(sessionStoreProvider).lastServerUrl() == null;
      if (!_choosingServer && publicUrl != null && (_browseExplicitly || firstRun)) {
        return GuestFeed(
          onConnect: () => setState(() {
            _choosingServer = true;
            _fromGuest = true;
          }),
        );
      }
      return ConnectScreen(
        onBack: _fromGuest ? _browse : null,
        onBrowse: publicUrl != null && !_fromGuest ? _browse : null,
      );
    }
    _browseExplicitly = false;
    _choosingServer = true;
    _fromGuest = false;
    if (session.isAccountOnly) return WorkspaceScreen(key: ObjectKey(session));
    final feed = FeedScreen(key: ObjectKey(session));
    if (session.mode != ConnectionMode.demo && supportsPrivacy(session.serverInfo)) {
      return PrivacyGate(key: ObjectKey(session), child: feed);
    }
    return feed;
  }
}
