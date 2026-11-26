import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';

/// 匿名恢复与当前账户使用捕获的服务器；秘密只保留在页面内存中。
class PasswordScreen extends ConsumerStatefulWidget {
  const PasswordScreen({super.key, required this.baseUrl, this.session, this.email = ''});
  final String baseUrl;
  final Session? session;
  final String email;
  @override
  ConsumerState<PasswordScreen> createState() => _PasswordScreenState();
}

enum _PasswordNotice { error, httpsRequired, accepted, verified, resetDone }

class _PasswordScreenState extends ConsumerState<PasswordScreen> {
  late final TextEditingController _email = TextEditingController(text: widget.email);
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _code = TextEditingController();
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
    for (final c in [_email, _current, _next, _code]) {
      c.clear();
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final valid = !_changed && identical(ref.watch(sessionProvider), _initialSession);
    Widget button(String key, String label, Future<_PasswordNotice> Function() action) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: OutlinedButton(
        key: ValueKey(key),
        onPressed: _busy || !valid ? null : () => _run(action),
        child: Text(label),
      ),
    );
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.passwordTitle),
      body: ScreenList(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.passwordHint),
          if (_status case final status?)
            Text(
              !status.passwordEnabled
                  ? s.passwordNoPassword
                  : !status.mailAvailable
                  ? s.passwordNoMail
                  : status.emailVerified
                  ? s.passwordVerified
                  : s.passwordUnverified,
            ),
          if (_busy) const LinearProgressIndicator(),
          if (_notice != null)
            Semantics(
              liveRegion: true,
              child: Text(switch (_notice!) {
                _PasswordNotice.httpsRequired => s.remoteHttpsRequired,
                _PasswordNotice.error => s.passwordError,
                _PasswordNotice.accepted => s.passwordAccepted,
                _PasswordNotice.verified => s.passwordVerified,
                _PasswordNotice.resetDone => s.passwordResetDone,
              }, key: const ValueKey('password-notice')),
            ),
          TextField(
            key: const ValueKey('password-email'),
            controller: _email,
            readOnly: widget.session != null,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(labelText: s.passwordEmail),
          ),
          TextField(
            key: const ValueKey('password-current'),
            controller: _current,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(labelText: s.passwordCurrent),
          ),
          button(
            'password-verify-send',
            _sent ? s.passwordResend : s.passwordVerify,
            () => _api((api) async {
              await api.requestPasswordVerification(
                PasswordVerificationRequest(email: _email.text, password: _current.text),
                resend: _sent,
              );
              _sent = true;
              return _PasswordNotice.accepted;
            }),
          ),
          TextField(
            key: const ValueKey('password-code'),
            controller: _code,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: s.passwordCode),
          ),
          button(
            'password-verify-confirm',
            s.passwordConfirm,
            () => _api((api) async {
              await api.verifyPasswordEmail(PasswordChallengeRequest(email: _email.text, token: _code.text.trim()));
              _code.clear();
              return _PasswordNotice.verified;
            }),
          ),
          button(
            'password-reset-send',
            s.passwordRequestReset,
            () => _api((api) async {
              await api.requestPasswordReset(PasswordEmailRequest(email: _email.text));
              return _PasswordNotice.accepted;
            }),
          ),
          TextField(
            key: const ValueKey('password-new'),
            controller: _next,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(labelText: s.passwordNext),
          ),
          button('password-reset-confirm', s.passwordReset, () async {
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
          }),
          if (widget.session?.isOpaque ?? false)
            button('password-change', s.passwordChange, () async {
              await ref
                  .read(sessionProvider.notifier)
                  .changePassword(
                    widget.session!,
                    PasswordChangeRequest(currentPassword: _current.text, newPassword: _next.text),
                  );
              _changed = true;
              _current.clear();
              _next.clear();
              return _PasswordNotice.resetDone;
            }),
        ],
      ),
    );
  }
}
