/// 连接页：选择服务器，发现其登录与注册方式。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart' show OidcProviderInfo, RegistrationConsent;
import '../accessibility/motion.dart';
import '../accessibility/motion_dropdown.dart';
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
  bool _noticeAccepted = false;
  bool _termsAccepted = false;
  bool _adultDeclared = false;
  String? _adultRegion;
  late final TextEditingController _url;
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _displayName = TextEditingController();
  final TextEditingController _tenantName = TextEditingController();

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: ref.read(sessionStoreProvider).lastServerUrl());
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
    ref.listen(connectControllerProvider, (previous, next) {
      if (previous?.isRegister != next.isRegister || !identical(previous?.privacyPolicy, next.privacyPolicy)) {
        setState(() {
          _noticeAccepted = false;
          _termsAccepted = false;
          _adultDeclared = false;
          _adultRegion = null;
        });
      }
    });
    final state = ref.watch(connectControllerProvider);
    final policy = state.privacyPolicy;
    final needsConsent = state.isRegister && policy?.hosted == true;
    final eligibleRegion = policy?.allowedRegions.contains(_adultRegion) == true ? _adultRegion : null;
    final consent = needsConsent && _noticeAccepted && _termsAccepted && _adultDeclared && eligibleRegion != null
        ? RegistrationConsent(
            noticeVersion: policy!.noticeVersion,
            termsVersion: policy.termsVersion,
            adultRegion: eligibleRegion,
          )
        : null;
    final controller = ref.read(connectControllerProvider.notifier);
    final browserSupported = ref.watch(authBrowserProvider).supported;
    final publicUrl = ref.watch(publicServerUrlProvider);
    final usePublic = publicUrl != null && !_enterCustomUrl;
    final strings = stringsOf(context);
    final sessionError = ref.read(sessionProvider.notifier).restorationError;
    final error = state.error ?? sessionError;
    final errorText = switch (error) {
      null => null,
      ConnectIssue.privacyUnavailable => strings.privacyUnavailable,
      ConnectIssue.registrationPolicyChanged => strings.registrationPolicyChanged,
      ConnectIssue.socialError => stringsOf(context).socialError,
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
                  stringsOf(context).appName,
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
                const SizedBox(height: 24),
                if (usePublic && state.pendingInfo == null) ...[
                  FilledButton(
                    onPressed: state.busy ? null : controller.discoverPublicServer,
                    child: Text(state.busy ? strings.connecting : strings.usePublicServer(strings.appName)),
                  ),
                  OutlinedButton(onPressed: () => _chooseServer(custom: true), child: Text(strings.useOwnServer)),
                ] else if (state.pendingInfo == null) ...[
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
                  if (policy.hosted && !state.canRegister) ...[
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
                        : usePublic
                        ? controller.discoverPublicServer
                        : () => controller.probe(state.pendingBaseUrl ?? _url.text),
                    child: Text(stringsOf(context).privacyRefresh),
                  ),
                  if (publicUrl != null) TextButton(onPressed: _chooseServer, child: Text(strings.changeServer)),
                ],
                if (state.needsLogin && state.policyReady) ...[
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
                  if (needsConsent) ...[
                    Text(
                      '${strings.privacyPolicy}: ${policy!.noticeVersion}\n${strings.privacyTerms}: ${policy.termsVersion}',
                    ),
                    CheckboxListTile(
                      key: const ValueKey('registration-notice'),
                      title: Text(strings.privacyNoticeChoice),
                      value: _noticeAccepted,
                      onChanged: state.busy ? null : (value) => setState(() => _noticeAccepted = value == true),
                    ),
                    CheckboxListTile(
                      key: const ValueKey('registration-terms'),
                      title: Text(strings.privacyTermsChoice),
                      value: _termsAccepted,
                      onChanged: state.busy ? null : (value) => setState(() => _termsAccepted = value == true),
                    ),
                    MotionDropdown<String>(
                      key: const ValueKey('registration-region'),
                      itemHeight: null,
                      isExpanded: true,
                      value: eligibleRegion,
                      hint: Text(strings.privacyRegion),
                      items: [
                        for (final region in policy.allowedRegions)
                          DropdownMenuItem(value: region, child: Text(region)),
                      ],
                      onChanged: state.busy ? null : (value) => setState(() => _adultRegion = value),
                    ),
                    CheckboxListTile(
                      key: const ValueKey('registration-adult'),
                      title: Text(strings.privacyAdult),
                      value: _adultDeclared,
                      onChanged: state.busy ? null : (value) => setState(() => _adultDeclared = value == true),
                    ),
                    Text(strings.privacyAgeHint),
                  ],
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
                    onPressed: state.busy || (needsConsent && consent == null)
                        ? null
                        : () {
                            if (state.isRegister) {
                              controller.register(
                                email: _email.text,
                                password: _password.text,
                                displayName: _displayName.text,
                                tenantName: _tenantName.text,
                                consent: consent,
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
