/// 连接页：选择服务器，发现其登录与注册方式。
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../account/password_screen.dart';
import '../brand_mark.dart';
import '../l10n/localization.dart';
import '../layout/screen_list.dart';
import '../privacy/privacy_screen.dart';
import '../providers.dart';
import 'connect_controller.dart';

/// 连接页。
class ConnectScreen extends ConsumerStatefulWidget {
  /// 构造。
  const ConnectScreen({super.key, this.onBack, this.onBrowse});
  final VoidCallback? onBrowse;
  final VoidCallback? onBack;

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  bool _enterCustomUrl = false;
  late final TextEditingController _url;
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _displayName = TextEditingController();
  final TextEditingController _tenantName = TextEditingController();

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(
      text: defaultServerUrl(
        lastUsed: ref.read(sessionStoreProvider).lastServerUrl(),
        isAndroid: defaultTargetPlatform == TargetPlatform.android,
      ),
    );
  }

  @override
  void dispose() {
    _url.dispose();
    _email.dispose();
    _password.dispose();
    _displayName.dispose();
    _tenantName.dispose();
    super.dispose();
  }

  void _chooseServer({bool custom = false}) {
    ref.read(connectControllerProvider.notifier).reset();
    _email.clear();
    _password.clear();
    _displayName.clear();
    _tenantName.clear();
    setState(() => _enterCustomUrl = custom);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(connectControllerProvider);
    final controller = ref.read(connectControllerProvider.notifier);
    final browserSupported = ref.watch(authBrowserProvider).supported;
    final publicUrl = ref.watch(publicServerUrlProvider);
    final usePublic = publicUrl != null && !_enterCustomUrl;
    final strings = stringsOf(context);
    final cloudReady = ref.watch(officialCloudUrlProvider).isNotEmpty;
    final sessionError = ref.read(sessionProvider.notifier).restorationError;
    final error = state.error ?? sessionError;
    final errorText = switch (error) {
      null => null,
      ConnectIssue.privacyUnavailable => stringsOf(context).privacyUnavailable,
      ConnectIssue.socialError => stringsOf(context).socialError,
      ConnectIssue.cloudUnavailable => stringsOf(context).cloudUnavailable,
      _ => localizedError(stringsOf(context), error),
    };

    return Scaffold(
      appBar: widget.onBack == null ? null : AppBar(leading: BackButton(onPressed: widget.onBack)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ScreenList(
              padding: const EdgeInsets.all(24),
              children: [
                const Center(child: BrandMark(size: 88)),
                const SizedBox(height: 12),
                Text(
                  stringsOf(context).applicationName(ref.watch(editionProvider)),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w900,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                Text(
                  '${stringsOf(context).brand} · ${stringsOf(context).slogan}',
                  // 标题已播报应用名，副标题仅播报标语，避免英文品牌名重复。
                  semanticsLabel: stringsOf(context).slogan,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.secondary),
                ),
                const SizedBox(height: 32),
                if (ref.watch(editionProvider).officialCloud)
                  SegmentedButton<ConnectionMode>(
                    direction: Axis.vertical,
                    segments: [
                      ButtonSegment(
                        value: ConnectionMode.selfHosted,
                        label: Text(stringsOf(context).modeSelfHosted),
                        icon: const Icon(Icons.dns),
                      ),
                      ButtonSegment(
                        value: ConnectionMode.cloud,
                        label: Text(stringsOf(context).modeCloud),
                        icon: const Icon(Icons.cloud),
                      ),
                    ],
                    selected: {state.mode},
                    onSelectionChanged: state.busy ? null : (s) => controller.setMode(s.first),
                  ),
                const SizedBox(height: 24),
                if (usePublic && state.pendingInfo == null) ...[
                  FilledButton(
                    onPressed: state.busy ? null : controller.discoverPublicServer,
                    child: Text(state.busy ? strings.connecting : strings.usePublicServer(strings.appName)),
                  ),
                  OutlinedButton(onPressed: () => _chooseServer(custom: true), child: Text(strings.useOwnServer)),
                ] else if (state.mode == ConnectionMode.selfHosted && state.pendingInfo == null) ...[
                  TextField(
                    key: const ValueKey('server-url-field'),
                    controller: _url,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: stringsOf(context).serverUrl,
                      hintText: stringsOf(context).serverUrlHint,
                    ),
                    onSubmitted: controller.probe,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const ValueKey('connect-button'),
                    onPressed: state.busy ? null : () => controller.probe(_url.text),
                    child: Text(state.busy ? stringsOf(context).connecting : stringsOf(context).connect),
                  ),
                  if (publicUrl != null) TextButton(onPressed: _chooseServer, child: Text(strings.changeServer)),
                ],
                if (state.privacyPolicy case final policy?) ...[
                  PolicyLinks(key: ValueKey('policy-${state.pendingBaseUrl}'), policy: policy),
                  if (policy.hosted) ...[
                    AgeRoutingChoice(key: ValueKey('age-${state.pendingBaseUrl}'), policy: policy),
                    Text(stringsOf(context).privacyRegistrationClosed),
                  ],
                ],
                if (state.pendingInfo?.requiresLogin == false && state.policyReady) ...[
                  FilledButton(
                    key: const ValueKey('start-learning-button'),
                    onPressed: state.busy ? null : controller.startLearning,
                    child: Text(stringsOf(context).privacyStartLearning),
                  ),
                  TextButton(
                    onPressed: state.busy ? null : _chooseServer,
                    child: Text(stringsOf(context).changeServer),
                  ),
                ],
                if (state.needsLogin && !state.policyReady) ...[
                  Text(stringsOf(context).privacyUnavailable),
                  TextButton(
                    onPressed: state.busy
                        ? null
                        : switch (state.mode) {
                            ConnectionMode.cloud => controller.discoverCloud,
                            _ when usePublic => controller.discoverPublicServer,
                            _ => () => controller.probe(state.pendingBaseUrl ?? _url.text),
                          },
                    child: Text(stringsOf(context).privacyRefresh),
                  ),
                  if (publicUrl != null) TextButton(onPressed: _chooseServer, child: Text(strings.changeServer)),
                ],
                if (state.needsLogin && state.policyReady) ...[
                  if (state.mode == ConnectionMode.cloud && !cloudReady)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        stringsOf(context).cloudUnavailable,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                  if (state.pendingInfo != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        '${stringsOf(context).loginRequired}\n${state.pendingBaseUrl}',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                  if (browserSupported)
                    for (final provider in state.pendingInfo?.oidcProviders ?? <OidcProviderInfo>[])
                      OutlinedButton(
                        key: ValueKey('provider-${provider.id}'),
                        onPressed: state.busy ? null : () => controller.loginWithProvider(provider.id),
                        child: Text(stringsOf(context).providerLogin(provider.name)),
                      ),
                  if (state.busy)
                    TextButton(
                      key: const ValueKey('cancel-social-login'),
                      onPressed: controller.cancelLogin,
                      child: Text(stringsOf(context).cancelAction),
                    ),
                  TextField(
                    key: const ValueKey('email-field'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: InputDecoration(labelText: stringsOf(context).email),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('password-field'),
                    controller: _password,
                    obscureText: true,
                    decoration: InputDecoration(labelText: stringsOf(context).password),
                  ),
                  if (state.isRegister) ...[
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('display-name-field'),
                      controller: _displayName,
                      decoration: InputDecoration(labelText: stringsOf(context).displayName),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('tenant-name-field'),
                      controller: _tenantName,
                      decoration: InputDecoration(labelText: stringsOf(context).tenantName),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const ValueKey('auth-submit-button'),
                    onPressed: state.busy || (state.mode == ConnectionMode.cloud && !cloudReady)
                        ? null
                        : () {
                            if (state.isRegister) {
                              controller.register(
                                email: _email.text,
                                password: _password.text,
                                displayName: _displayName.text,
                                tenantName: _tenantName.text,
                              );
                            } else {
                              controller.login(_email.text, _password.text);
                            }
                          },
                    child: Text(
                      state.busy
                          ? stringsOf(context).connecting
                          : (state.isRegister ? stringsOf(context).register : stringsOf(context).login),
                    ),
                  ),
                  if (state.pendingInfo?.supportsPasswordLifecycle ?? false)
                    TextButton(
                      onPressed: state.busy
                          ? null
                          : () => Navigator.of(context).push(
                              motionPageRoute<void>(
                                context,
                                builder: (_) => PasswordScreen(baseUrl: state.pendingBaseUrl!, email: _email.text),
                              ),
                            ),
                      child: Text(stringsOf(context).passwordTitle),
                    ),
                  if (state.canRegister)
                    TextButton(
                      key: const ValueKey('toggle-register-button'),
                      onPressed: state.busy ? null : controller.toggleRegister,
                      child: Text(
                        state.isRegister ? stringsOf(context).switchToLogin : stringsOf(context).switchToRegister,
                      ),
                    ),
                  if (state.pendingInfo != null)
                    TextButton(onPressed: _chooseServer, child: Text(stringsOf(context).changeServer)),
                ],
                const SizedBox(height: 16),
                if (widget.onBrowse != null)
                  TextButton(onPressed: state.busy ? null : widget.onBrowse, child: Text(strings.communityTitle)),
                TextButton(
                  key: const ValueKey('select-demo-button'),
                  onPressed: state.busy ? null : controller.selectDemo,
                  child: Text(stringsOf(context).selectDemo),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    errorText,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.primary),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
