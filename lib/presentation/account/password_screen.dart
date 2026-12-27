import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../layout/labeled_field.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../providers.dart';

/// 匿名恢复与当前账户使用捕获的服务器；秘密只保留在页面内存中。
class PasswordScreen extends ConsumerStatefulWidget {
  const PasswordScreen({super.key, required this.baseUrl, this.session, this.email = '', this.sendsEmail});
  final String baseUrl;
  final Session? session;
  final String email;

  /// 登录前从服务器信息得知能否发送邮件；登录后以账户状态为准。
  final bool? sendsEmail;
  @override
  ConsumerState<PasswordScreen> createState() => _PasswordScreenState();
}

enum _PasswordNotice { error, httpsRequired, accepted, resetAccepted, verified, resetDone }

class _PasswordScreenState extends ConsumerState<PasswordScreen> {
  late final TextEditingController _email = TextEditingController(text: widget.email);
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _code = TextEditingController();
  final _changeNext = TextEditingController();
  final _verifyCode = TextEditingController();

  /// 长度不够的那一栏。
  Object? _short;
  late final Session? _initialSession;
  bool _changed = false;
  PasswordStatus? _status;
  @override
  void initState() {
    super.initState();
    _initialSession = widget.session ?? ref.read(sessionProvider);
    if (widget.session case final captured?) {
      Future.microtask(() async {
        try {
          final status = await ref.read(sessionProvider.notifier).passwordStatus(captured);
          if (_valid()) setState(() => _status = status);
        } catch (_) {
          if (_valid()) setState(() => _notice = _PasswordNotice.error);
        }
      });
    }
  }

  bool _busy = false;
  bool _sent = false;
  _PasswordNotice? _notice;
  bool _valid() =>
      mounted &&
      (identical(ref.read(sessionProvider), _initialSession) || (_changed && ref.read(sessionProvider) == null));
  Future<void> _run(Future<_PasswordNotice> Function() action) async {
    if (_busy || !_valid()) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final result = await action();
      if (_valid()) setState(() => _notice = result);
    } catch (error) {
      if (_valid()) {
        setState(
          () => _notice = error is CredentialTransportException ? _PasswordNotice.httpsRequired : _PasswordNotice.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<_PasswordNotice> _api(Future<_PasswordNotice> Function(MemoswishApi) action) async {
    final api = ref.read(apiFactoryProvider)(widget.baseUrl);
    try {
      return await action(api);
    } finally {
      api.close();
    }
  }

  @override
  void dispose() {
    for (final c in [_email, _current, _next, _code, _changeNext, _verifyCode]) {
      c.clear();
      c.dispose();
    }
    super.dispose();
  }

  /// 新密码太短时在那一栏提示，不发送。
  void _submit(Object field, TextEditingController next, Future<_PasswordNotice> Function() action) {
    final short = next.text.length < 8;
    setState(() => _short = short ? field : null);
    if (!short) unawaited(_run(action));
  }

  Future<_PasswordNotice> _reset() async {
    final request = PasswordResetRequest(email: _email.text, token: _code.text.trim(), newPassword: _next.text);
    if (widget.session case final captured?) {
      await ref.read(sessionProvider.notifier).resetPassword(captured, request);
      _changed = true;
    } else {
      await _api((api) async {
        await api.resetPassword(request);
        return _PasswordNotice.resetDone;
      });
    }
    _code.clear();
    _next.clear();
    return _PasswordNotice.resetDone;
  }

  Future<_PasswordNotice> _change() async {
    await ref
        .read(sessionProvider.notifier)
        .changePassword(
          widget.session!,
          PasswordChangeRequest(currentPassword: _current.text, newPassword: _changeNext.text),
        );
    _changed = true;
    _current.clear();
    _changeNext.clear();
    return _PasswordNotice.resetDone;
  }

  Widget _secret(String key, TextEditingController controller, String label, {bool isNew = false}) {
    final s = stringsOf(context);
    return PasswordField(
      fieldKey: ValueKey(key),
      label: label,
      controller: controller,
      isNew: isNew,
      helper: isNew ? s.passwordRule : null,
      error: isNew && _short == key ? s.passwordTooShort : null,
    );
  }

  Widget _codeField(String key, TextEditingController controller) => LabeledField(
    label: stringsOf(context).passwordCode,
    child: TextField(key: ValueKey(key), controller: controller, autocorrect: false, enableSuggestions: false),
  );

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final signedIn = widget.session != null;
    final valid = !_changed && identical(ref.watch(sessionProvider), _initialSession);
    final idle = !_busy && valid;
    final status = _status;
    final mail = status?.mailAvailable ?? widget.sendsEmail ?? true;
    Widget section(String title, String footnote, List<Widget> children) => SectionCard(
      title: title,
      footnote: footnote,
      padding: const EdgeInsets.all(16),
      spacing: 16,
      children: children,
    );
    Widget button(String key, String label, VoidCallback action, {bool primary = false}) => primary
        ? FilledButton(key: ValueKey(key), onPressed: idle ? action : null, child: Text(label))
        : OutlinedButton(key: ValueKey(key), onPressed: idle ? action : null, child: Text(label));
    final email = LabeledField(
      label: s.passwordEmail,
      child: TextField(
        key: const ValueKey('password-email'),
        controller: _email,
        readOnly: signedIn,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        decoration: InputDecoration(hintText: s.emailExample),
      ),
    );
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: signedIn ? s.passwordTitle : s.passwordResetTitle),
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_notice case final notice?)
            Notice(
              messageKey: const ValueKey('password-notice'),
              tone: switch (notice) {
                _PasswordNotice.httpsRequired || _PasswordNotice.error => NoticeTone.error,
                _PasswordNotice.accepted || _PasswordNotice.resetAccepted => NoticeTone.info,
                _PasswordNotice.verified || _PasswordNotice.resetDone => NoticeTone.success,
              },
              message: switch (notice) {
                _PasswordNotice.httpsRequired => s.remoteHttpsRequired,
                _PasswordNotice.error => s.passwordError,
                _PasswordNotice.accepted => s.passwordAccepted,
                _PasswordNotice.resetAccepted => s.passwordResetAccepted,
                _PasswordNotice.verified => s.passwordVerified,
                _PasswordNotice.resetDone => s.passwordResetDone,
              },
            ),
          if (status != null && !status.passwordEnabled) Notice(message: s.passwordNoPassword),
          if (widget.session?.isOpaque ?? false)
            section(s.passwordChangeTitle, s.passwordChangeHint, [
              _secret('password-current', _current, s.passwordCurrent),
              _secret('password-change-new', _changeNext, s.passwordNext, isNew: true),
              button(
                'password-change',
                s.passwordChange,
                primary: true,
                () => _submit('password-change-new', _changeNext, _change),
              ),
            ]),
          if (!mail)
            Notice(message: s.passwordNoMail)
          else
            section(s.passwordForgotTitle, s.passwordForgotHint, [
              email,
              button(
                'password-reset-send',
                s.passwordRequestReset,
                () => _run(
                  () => _api((api) async {
                    await api.requestPasswordReset(PasswordEmailRequest(email: _email.text));
                    return _PasswordNotice.resetAccepted;
                  }),
                ),
              ),
              _codeField('password-code', _code),
              _secret('password-new', _next, s.passwordNext, isNew: true),
              button(
                'password-reset-confirm',
                s.passwordReset,
                primary: !signedIn,
                () => _submit('password-new', _next, _reset),
              ),
            ]),
          if (mail && status?.emailVerified == true)
            Notice(message: s.passwordVerified, tone: NoticeTone.success)
          else if (mail)
            section(s.passwordVerifyTitle, s.passwordHint, [
              // 登录后，当前密码与上面“修改密码”共用一栏。
              if (!(widget.session?.isOpaque ?? false)) _secret('password-current', _current, s.passwordCurrent),
              button(
                'password-verify-send',
                _sent ? s.passwordResend : s.passwordVerify,
                () => _run(
                  () => _api((api) async {
                    await api.requestPasswordVerification(
                      PasswordVerificationRequest(email: _email.text, password: _current.text),
                      resend: _sent,
                    );
                    _sent = true;
                    return _PasswordNotice.accepted;
                  }),
                ),
              ),
              _codeField('password-verify-code', _verifyCode),
              button(
                'password-verify-confirm',
                s.passwordConfirm,
                () => _run(
                  () => _api((api) async {
                    await api.verifyPasswordEmail(
                      PasswordChallengeRequest(email: _email.text, token: _verifyCode.text.trim()),
                    );
                    _verifyCode.clear();
                    return _PasswordNotice.verified;
                  }),
                ),
              ),
            ]),
        ],
      ),
    );
  }
}
