import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../connect/connect_controller.dart';
import '../feed/feed_controller.dart';
import '../l10n/app_localizations.dart';
import '../layout/confirm.dart';
import '../providers.dart';

/// 退出的说法跟着连接方式走：演示、免登录的个人服务端、需要登录的服务端。
String signOutLabel(AppLocalizations s, Session session) => session.mode == ConnectionMode.demo
    ? s.leaveDemo
    : session.serverInfo.requiresLogin
    ? s.signOut
    : s.disconnectServer;

/// 先确认，再上传还没发送的作答，最后退出并回到起始页。
Future<void> confirmSignOut(BuildContext context, WidgetRef ref, {bool changeServer = false}) async {
  final session = ref.read(sessionProvider);
  if (session == null) return;
  if (session.mode != ConnectionMode.demo) {
    final confirmed = await confirmAction(
      context,
      title: (s) => changeServer ? s.changeServerTitle : s.signOutTitle(signOutLabel(s, session)),
      message: (s) => session.serverInfo.requiresLogin ? s.signOutMessage : s.disconnectMessage,
      action: (s) => changeServer ? s.changeServerAction : signOutLabel(s, session),
      danger: false,
      actionKey: const ValueKey('sign-out-confirm'),
    );
    if (!confirmed || !context.mounted || !identical(ref.read(sessionProvider), session)) return;
  }
  final sessions = ref.read(sessionProvider.notifier);
  final uploader = ref.read(feedbackUploaderProvider);
  ref.read(feedControllerProvider.notifier).stop();
  await uploader.flush(force: true);
  if (!context.mounted || !identical(ref.read(sessionProvider), session)) return;
  ref.invalidate(connectControllerProvider);
  final navigator = Navigator.of(context);
  try {
    await sessions.logout();
  } catch (_) {}
  if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
}
