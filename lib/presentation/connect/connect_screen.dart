/// 连接页：选择服务器，发现其登录与注册方式。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart' show OidcProviderInfo, RegistrationConsent;
import '../accessibility/motion.dart';
import '../accessibility/motion_dropdown.dart';
import '../account/password_screen.dart';
import '../brand_mark.dart';
import '../community/community_providers.dart';
import '../l10n/localization.dart';
import '../layout/labeled_field.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/setting_row.dart';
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

/// 表单统一的左右边距与纵向节奏，所有控件与输入框边缘对齐。
const double _formInset = 20;
const double _fieldGap = 16;
const double _sectionGap = 24;

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  bool _enterCustomUrl = false;
  bool _policyAccepted = false;
  bool _adultDeclared = false;

  /// 首次提交后才显示字段错误，避免用户刚开始输入就看到红字。
  bool _attempted = false;

  /// 本页已把凭据提交给服务端；只有这时 401/409/400 才是本次登录或注册的结果。
  bool _submitted = false;

  /// 密码登录或注册正在进行；只有它成功后才让系统提示保存凭据。
  bool _autofillPending = false;
  String? _adultRegion;
  late final TextEditingController _url;
  bool _badUrl = false;
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _displayName = TextEditingController();

  @override
  void initState() {
    super.initState();
    final last = ref.read(sessionStoreProvider).lastServerUrl();
    _url = TextEditingController(text: last);
    // 登录失效时直接回到原来服务器的登录表单，不必再确认地址。
    if (last != null && last.isNotEmpty && ref.read(connectControllerProvider).error is ReauthenticationException) {
      // 原来用的是自己的服务器时，重试和更换也都围绕它，不转到公共服务器。
      _enterCustomUrl = last != ref.read(publicServerUrlProvider);
      Future.microtask(() {
        if (mounted) unawaited(ref.read(connectControllerProvider.notifier).signInAgain(last));
      });
    }
  }

  /// 明显不是地址的内容不发请求，直接在框下说明。
  void _probe() {
    final text = _url.text.trim();
    setState(() => _badUrl = text.isEmpty || text.contains(RegExp(r'\s')));
    if (!_badUrl) ref.read(connectControllerProvider.notifier).probe(text);
  }

  @override
  void dispose() {
    _url.dispose();
    _email.dispose();
    _password.dispose();
    _displayName.dispose();
    super.dispose();
  }

  void _chooseServer({bool custom = false}) {
    ref.read(connectControllerProvider.notifier).reset();
    _email.clear();
    _password.clear();
    _displayName.clear();
    setState(() => _enterCustomUrl = custom);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectControllerProvider, (previous, next) {
      // 请求结束（失败或取消）后不再保存凭据；成功时会话在 busy 结束前已建立并完成保存。
      if (previous?.busy == true && !next.busy) _autofillPending = false;
      if (previous?.isRegister != next.isRegister ||
          previous?.pendingBaseUrl != next.pendingBaseUrl ||
          !identical(previous?.privacyPolicy, next.privacyPolicy)) {
        setState(() {
          _attempted = false;
          _submitted = false;
          _autofillPending = false;
          _policyAccepted = false;
          _adultDeclared = false;
          _adultRegion = null;
        });
      }
    });
    // 登录或注册成功后再让系统提示保存密码，失败的输入不会被保存。
    ref.listen(sessionProvider, (previous, next) {
      if (previous == null && next != null && _autofillPending) {
        _autofillPending = false;
        TextInput.finishAutofillContext();
      }
    });
    final state = ref.watch(connectControllerProvider);
    final policy = state.privacyPolicy;
    final needsConsent = state.isRegister && policy?.hosted == true;
    // 只开放一个地区时，声明里直接写明该地区，不再要求选择。
    final onlyRegion = needsConsent && policy!.allowedRegions.length == 1 ? policy.allowedRegions.single : null;
    final eligibleRegion = onlyRegion ?? (policy?.allowedRegions.contains(_adultRegion) == true ? _adultRegion : null);
    final consent = needsConsent && _policyAccepted && _adultDeclared && eligibleRegion != null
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sessionError = ref.read(sessionProvider.notifier).restorationError;
    final error = state.error ?? sessionError;
    final errorText = switch (error) {
      null => null,
      // 服务端对认证错误只返回固定公共消息，按当前表单解释给用户；恢复会话产生的错误保持原意。
      ApiException(statusCode: 401) when _submitted && identical(error, state.error) && !state.isRegister =>
        strings.loginWrongCredentials,
      ApiException(statusCode: 409, code: 'conflict')
          when _submitted && identical(error, state.error) && state.isRegister =>
        strings.registerEmailTaken,
      ApiException(statusCode: 400) when _submitted && identical(error, state.error) && state.isRegister =>
        strings.registerCheckFields,
      ApiException(statusCode: 403) when _submitted && identical(error, state.error) && state.isRegister =>
        strings.registerClosed,
      // 认证接口隐藏服务端原文；限流和暂不可用按状态码说明，避免误报为配额或笼统的服务器错误。
      ApiException(statusCode: 429) when _submitted && identical(error, state.error) => strings.authTooManyAttempts,
      ApiException(statusCode: >= 500) when _submitted && identical(error, state.error) =>
        strings.authServiceUnavailable,
      ConnectIssue.privacyUnavailable => strings.privacyUnavailable,
      ConnectIssue.registrationPolicyChanged => strings.registrationPolicyChanged,
      ConnectIssue.socialError => strings.socialError,
      _ => localizedError(strings, error),
    };
    final showForm = state.needsLogin && state.policyReady;
    // 登录失效或退出未经服务器确认，都不是填错了什么，用普通提示说明。
    final signedOut = error is ReauthenticationException || error is SessionRevocationException;
    // 输入地址时，连不上的原因写在地址框下面；登录失效等说明仍单独成段。
    final typingServer = state.pendingInfo == null && !usePublic;
    final serverError = _badUrl
        ? strings.serverUrlInvalid
        : typingServer && !state.busy && state.error != null && !signedOut
        ? errorText
        : null;
    // 与服务端规则一致：邮箱含 @，注册密码至少 8 个字符、显示名称非空。
    final emailError = _attempted && !RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(_email.text.trim())
        ? strings.emailInvalid
        : null;
    final passwordError = !_attempted
        ? null
        : state.isRegister
        ? (_password.text.characters.length < 8 ? strings.passwordTooShort : null)
        : (_password.text.isEmpty ? strings.passwordRequired : null);
    final nameError = _attempted && state.isRegister && _displayName.text.trim().isEmpty
        ? strings.displayNameRequired
        : null;
    // 首屏只做选择，品牌区可以更醒目；进入表单后收紧，让输入框出现在首屏。
    final chooser = state.pendingInfo == null;
    final secondaryText = theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);

    Widget errorBanner(String text) => Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('connect-error'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: signedOut ? colors.surfaceContainerHighest : colors.errorContainer,
          borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
        ),
        child: Text(text, style: TextStyle(color: signedOut ? colors.onSurface : colors.onErrorContainer)),
      ),
    );

    // 文本链接去掉按钮内边距，使文字与输入框左缘对齐，同时保留 48dp 触达高度。
    const inlineLink = ButtonStyle(
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
      minimumSize: WidgetStatePropertyAll(Size(48, 48)),
      alignment: Alignment.centerLeft,
    );

    final serverLabel = state.pendingBaseUrl == null
        ? null
        : (usePublic && state.pendingBaseUrl == publicUrl)
        ? strings.publicServer(strings.appName)
        : _displayHost(state.pendingBaseUrl!);

    return Scaffold(
      backgroundColor: Paper.desk(context),
      appBar: widget.onBack == null ? null : AppBar(leading: BackButton(onPressed: widget.onBack)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ScreenList(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                PaperCard(
                  under: 2,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Header(compact: !chooser),
                        const HeadLine(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(_formInset, 20, _formInset, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (usePublic && chooser) ...[
                                FilledButton(
                                  onPressed: state.busy ? null : controller.discoverPublicServer,
                                  child: Text(
                                    state.busy ? strings.connecting : strings.usePublicServer(strings.appName),
                                  ),
                                ),
                                const SizedBox(height: _fieldGap),
                                OutlinedButton(
                                  onPressed: () => _chooseServer(custom: true),
                                  child: Text(strings.useOwnServer),
                                ),
                              ] else if (chooser) ...[
                                LabeledField(
                                  label: strings.serverUrl,
                                  helper: strings.serverUrlHelp,
                                  error: serverError,
                                  child: TextField(
                                    key: const ValueKey('server-url-field'),
                                    controller: _url,
                                    keyboardType: TextInputType.url,
                                    autocorrect: false,
                                    decoration: InputDecoration(hintText: strings.serverUrlHint),
                                    textInputAction: TextInputAction.go,
                                    onChanged: (_) {
                                      if (_badUrl) setState(() => _badUrl = false);
                                    },
                                    onSubmitted: (_) => _probe(),
                                  ),
                                ),
                                const SizedBox(height: _fieldGap),
                                FilledButton(
                                  key: const ValueKey('connect-button'),
                                  onPressed: state.busy ? null : _probe,
                                  child: Text(state.busy ? strings.connecting : strings.connect),
                                ),
                                if (publicUrl != null)
                                  TextButton(onPressed: _chooseServer, child: Text(strings.changeServer)),
                              ],
                              // 从社区操作跳转过来时，说明为什么需要账户以及完成后会发生什么。
                              // 只有在原服务器上登录后，社区操作才会继续执行。
                              if (ref.watch(pendingCommunityIntentProvider) case final intent?
                                  when !chooser && state.pendingBaseUrl == intent.server) ...[
                                Text(
                                  switch (intent.action) {
                                    CommunityAction.add || CommunityAction.save => strings.connectIntentAdd,
                                    CommunityAction.follow => strings.connectIntentFollow,
                                    CommunityAction.publish => strings.connectIntentPublish,
                                    _ => strings.connectIntentGeneric,
                                  },
                                  key: const ValueKey('connect-intent'),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium,
                                ),
                                const SizedBox(height: _fieldGap),
                              ],
                              if (serverLabel != null)
                                _ServerRow(
                                  label: serverLabel,
                                  tooltip: state.pendingBaseUrl!,
                                  changeLabel: strings.changeServer,
                                  onChange: state.busy ? null : _chooseServer,
                                ),
                              if (!showForm && state.privacyPolicy != null)
                                PolicyLinks(
                                  key: ValueKey('policy-${state.pendingBaseUrl}'),
                                  policy: state.privacyPolicy!,
                                  style: inlineLink,
                                ),
                              // 托管实例关闭注册时，无论是否显示登录表单都说明原因，并保留年龄与地区路由选择。
                              if (state.privacyPolicy case final closed? when closed.hosted && !state.canRegister) ...[
                                const SizedBox(height: _fieldGap),
                                AgeRoutingChoice(key: ValueKey('age-${state.pendingBaseUrl}'), policy: closed),
                                Text(strings.privacyRegistrationClosed),
                              ],
                              if (state.pendingInfo?.requiresLogin == false && state.policyReady) ...[
                                const SizedBox(height: _fieldGap),
                                FilledButton(
                                  key: const ValueKey('start-learning-button'),
                                  onPressed: state.busy ? null : controller.startLearning,
                                  child: Text(strings.privacyStartLearning),
                                ),
                              ],
                              if (state.needsLogin && !state.policyReady) ...[
                                const SizedBox(height: _fieldGap),
                                Text(strings.privacyUnavailable),
                                TextButton(
                                  onPressed: state.busy
                                      ? null
                                      : usePublic
                                      ? controller.discoverPublicServer
                                      : () => controller.probe(state.pendingBaseUrl ?? _url.text),
                                  child: Text(strings.privacyRefresh),
                                ),
                              ],
                              if (showForm) ...[
                                const SizedBox(height: _fieldGap),
                                // 先说明为什么要重新登录，再给表单。
                                if (errorText != null && signedOut) ...[
                                  errorBanner(errorText),
                                  const SizedBox(height: _fieldGap),
                                ],
                                if (browserSupported)
                                  for (final provider in state.pendingInfo?.oidcProviders ?? <OidcProviderInfo>[]) ...[
                                    OutlinedButton(
                                      key: ValueKey('provider-${provider.id}'),
                                      onPressed: state.busy ? null : () => controller.loginWithProvider(provider.id),
                                      child: Text(strings.providerLogin(provider.name)),
                                    ),
                                    const SizedBox(height: _fieldGap),
                                  ],
                                if (state.busy)
                                  TextButton(
                                    key: const ValueKey('cancel-social-login'),
                                    onPressed: controller.cancelLogin,
                                    child: Text(strings.cancelAction),
                                  ),
                                // 邮箱与密码同组，密码管理器才能配对；离开页面时不提交，成功登录后再提示保存。
                                AutofillGroup(
                                  onDisposeAction: AutofillContextAction.cancel,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      LabeledField(
                                        label: strings.email,
                                        error: emailError,
                                        child: TextField(
                                          key: const ValueKey('email-field'),
                                          controller: _email,
                                          keyboardType: TextInputType.emailAddress,
                                          textInputAction: TextInputAction.next,
                                          autocorrect: false,
                                          autofillHints: const [AutofillHints.email],
                                          onChanged: (_) {
                                            if (_attempted) setState(() {});
                                          },
                                          decoration: InputDecoration(hintText: strings.emailExample),
                                        ),
                                      ),
                                      const SizedBox(height: _fieldGap),
                                      PasswordField(
                                        fieldKey: const ValueKey('password-field'),
                                        label: strings.password,
                                        controller: _password,
                                        isNew: state.isRegister,
                                        textInputAction: state.isRegister ? TextInputAction.next : TextInputAction.done,
                                        helper: state.isRegister ? strings.passwordRule : null,
                                        error: passwordError,
                                        onChanged: (_) {
                                          if (_attempted) setState(() {});
                                        },
                                      ),
                                      if (state.isRegister) ...[
                                        const SizedBox(height: _fieldGap),
                                        LabeledField(
                                          label: strings.displayName,
                                          error: nameError,
                                          child: TextField(
                                            key: const ValueKey('display-name-field'),
                                            controller: _displayName,
                                            textInputAction: TextInputAction.done,
                                            autofillHints: const [AutofillHints.name],
                                            onChanged: (_) {
                                              if (_attempted) setState(() {});
                                            },
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (needsConsent) ...[
                                  const SizedBox(height: _sectionGap),
                                  Text(strings.registrationConsentTitle, style: theme.textTheme.titleMedium),
                                  PolicyLinks(
                                    key: ValueKey('policy-${state.pendingBaseUrl}'),
                                    policy: policy!,
                                    style: inlineLink,
                                  ),
                                  Text(
                                    strings.policyVersions(policy.noticeVersion, policy.termsVersion),
                                    style: secondaryText,
                                  ),
                                  const SizedBox(height: 4),
                                  _consentCheck(
                                    key: const ValueKey('registration-policy'),
                                    label: strings.registrationPolicyChoice,
                                    value: _policyAccepted,
                                    onChanged: state.busy ? null : (value) => setState(() => _policyAccepted = value),
                                  ),
                                  _consentCheck(
                                    key: const ValueKey('registration-adult'),
                                    label: onlyRegion == null
                                        ? strings.privacyAdult
                                        : strings.registrationAdultIn(onlyRegion),
                                    value: _adultDeclared,
                                    onChanged: state.busy ? null : (value) => setState(() => _adultDeclared = value),
                                  ),
                                  if (onlyRegion == null) ...[
                                    const SizedBox(height: _fieldGap),
                                    LabeledField(
                                      label: strings.regionLabel,
                                      child: InputDecorator(
                                        decoration: const InputDecoration(
                                          contentPadding: EdgeInsets.fromLTRB(12, 4, 4, 4),
                                        ),
                                        isEmpty: false,
                                        child: DropdownButtonHideUnderline(
                                          child: MotionDropdown<String>(
                                            key: const ValueKey('registration-region'),
                                            itemHeight: null,
                                            isExpanded: true,
                                            value: eligibleRegion,
                                            hint: Text(
                                              strings.privacyRegion,
                                              style: theme.textTheme.bodyLarge?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                            items: [
                                              for (final region in policy.allowedRegions)
                                                DropdownMenuItem(
                                                  value: region,
                                                  // 与输入框文字同字号，下拉默认的标题字号在表单里显得过大。
                                                  child: Text(region, style: theme.textTheme.bodyLarge),
                                                ),
                                            ],
                                            onChanged: state.busy
                                                ? null
                                                : (value) => setState(() => _adultRegion = value),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Text(strings.registrationAgeHint, style: secondaryText),
                                ],
                                const SizedBox(height: _sectionGap),
                                if (errorText != null && !signedOut) ...[
                                  errorBanner(errorText),
                                  const SizedBox(height: _fieldGap),
                                ],
                                FilledButton(
                                  key: const ValueKey('auth-submit-button'),
                                  onPressed: state.busy || (needsConsent && consent == null)
                                      ? null
                                      : () {
                                          // 先在本机检查字段，避免把明显错误交给服务端换回笼统的失败消息。
                                          final email = _email.text.trim();
                                          final valid =
                                              RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(email) &&
                                              (state.isRegister
                                                  ? _password.text.characters.length >= 8 &&
                                                        _displayName.text.trim().isNotEmpty
                                                  : _password.text.isNotEmpty);
                                          if (!valid) {
                                            setState(() => _attempted = true);
                                            return;
                                          }
                                          _submitted = true;
                                          _autofillPending = true;
                                          if (state.isRegister) {
                                            controller.register(
                                              email: email,
                                              password: _password.text,
                                              displayName: _displayName.text,
                                              consent: consent,
                                            );
                                          } else {
                                            controller.login(email, _password.text);
                                          }
                                        },
                                  child: Text(
                                    state.busy
                                        ? strings.connecting
                                        : (state.isRegister ? strings.register : strings.login),
                                  ),
                                ),
                                if (needsConsent && consent == null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    onlyRegion == null
                                        ? strings.registrationConsentPending
                                        : strings.registrationConsentPendingShort,
                                    key: const ValueKey('registration-pending-hint'),
                                    textAlign: TextAlign.center,
                                    style: secondaryText,
                                  ),
                                ],
                                if (!state.isRegister && (state.pendingInfo?.supportsPasswordLifecycle ?? false))
                                  TextButton(
                                    key: const ValueKey('forgot-password-button'),
                                    onPressed: state.busy
                                        ? null
                                        : () => Navigator.of(context).push(
                                            motionPageRoute<void>(
                                              context,
                                              builder: (_) => PasswordScreen(
                                                baseUrl: state.pendingBaseUrl!,
                                                email: _email.text,
                                                sendsEmail: state.pendingInfo!.sendsPasswordEmail,
                                              ),
                                            ),
                                          ),
                                    child: Text(strings.forgotPassword),
                                  ),
                                if (state.canRegister) ...[
                                  const SizedBox(height: _fieldGap),
                                  // 登录模式下“注册”是新用户的主要去向，使用描边按钮使其在首屏可见；注册模式下仅需文字链接返回。
                                  if (state.isRegister)
                                    TextButton(
                                      key: const ValueKey('toggle-register-button'),
                                      onPressed: state.busy ? null : controller.toggleRegister,
                                      child: Text(strings.switchToLogin),
                                    )
                                  else
                                    OutlinedButton(
                                      key: const ValueKey('toggle-register-button'),
                                      onPressed: state.busy ? null : controller.toggleRegister,
                                      child: Text(strings.switchToRegister),
                                    ),
                                ],
                                if (!needsConsent && state.privacyPolicy != null) ...[
                                  const SizedBox(height: _fieldGap),
                                  PolicyLinks(
                                    key: ValueKey('policy-${state.pendingBaseUrl}'),
                                    policy: state.privacyPolicy!,
                                    style: inlineLink,
                                    alignment: WrapAlignment.center,
                                  ),
                                ],
                              ],
                              if (!showForm && errorText != null && serverError == null) ...[
                                const SizedBox(height: _fieldGap),
                                errorBanner(errorText),
                              ],
                              const SizedBox(height: _sectionGap),
                              if (widget.onBrowse != null)
                                TextButton(
                                  onPressed: state.busy ? null : widget.onBrowse,
                                  child: Text(strings.communityTitle),
                                ),
                              TextButton(
                                key: const ValueKey('select-demo-button'),
                                onPressed: state.busy ? null : controller.selectDemo,
                                child: Text(strings.selectDemo),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 只显示主机与子路径，完整地址留给长按提示。
String _displayHost(String baseUrl) {
  final uri = Uri.tryParse(baseUrl);
  if (uri == null || uri.host.isEmpty) return baseUrl;
  final path = uri.path == '/' ? '' : uri.path;
  return '${uri.host}${uri.hasPort ? ':${uri.port}' : ''}$path';
}

/// 品牌区：首屏醒目，表单页收紧。
class _Header extends StatelessWidget {
  const _Header({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final strings = stringsOf(context);
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, compact ? 14 : 28, 20, compact ? 12 : 20),
      child: Row(
        spacing: 14,
        children: [
          BrandMark(size: compact ? 48 : 72),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 名称不折成两截：大字号放不下时整体缩小。
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    strings.appName,
                    style: written(compact ? 28 : 38, height: 1.15, color: colors.onSurface),
                  ),
                ),
                Text(strings.slogan, style: TextStyle(fontSize: 15, color: colors.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 当前服务器：名称在左，“更换”在右，与输入框同宽。
class _ServerRow extends StatelessWidget {
  const _ServerRow({required this.label, required this.tooltip, required this.changeLabel, required this.onChange});
  final String label;
  final String tooltip;
  final String changeLabel;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    return RowLine(
      key: const ValueKey('connect-server-row'),
      // 字号放大后一行放不下时，“更换”移到下一行，地址保持完整。
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Tooltip(
            message: tooltip,
            child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          TextButton(
            style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.zero)),
            onPressed: onChange,
            child: Text(changeLabel),
          ),
        ],
      ),
    );
  }
}

/// 复选项：勾选框贴齐左缘，文字可多行，整行可点。
Widget _consentCheck({
  required Key key,
  required String label,
  required bool value,
  required ValueChanged<bool>? onChanged,
}) => CheckboxListTile(
  key: key,
  value: value,
  onChanged: onChanged == null ? null : (v) => onChanged(v == true),
  title: Text(label),
  controlAffinity: ListTileControlAffinity.leading,
  contentPadding: EdgeInsets.zero,
  visualDensity: VisualDensity.compact,
  horizontalTitleGap: 8,
);
