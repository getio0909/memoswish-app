import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import 'access_screen.dart';
import 'password_screen.dart';

/// 账户根认证不创建工作区缓存，必须显式选择服务端当前成员关系。
class WorkspaceScreen extends ConsumerStatefulWidget {
  const WorkspaceScreen({super.key});
  @override
  ConsumerState<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends ConsumerState<WorkspaceScreen> {
  List<MembershipSummary>? _memberships;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => _perform(() async {
        final memberships = await ref.read(sessionProvider.notifier).memberships();
        if (mounted) setState(() => _memberships = memberships);
      }),
    );
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (!mounted || _busy) return;
    final captured = ref.read(sessionProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted && identical(ref.read(sessionProvider), captured)) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: stringsOf(context).workspaceTitle),
      body: ScreenList(
        padding: const EdgeInsets.all(16),
        children: [
          if (ref.watch(sessionProvider) case final session?
              when session.isOpaque && session.serverInfo.supportsAccessInventory)
            OutlinedButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(motionPageRoute<void>(context, builder: (_) => AccessScreen(session: session))),
              child: Text(stringsOf(context).accessTitle),
            ),
          if (ref.watch(sessionProvider) case final session?
              when session.isOpaque && session.serverInfo.supportsPasswordLifecycle)
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                motionPageRoute<void>(
                  context,
                  builder: (_) => PasswordScreen(
                    baseUrl: session.baseUrl,
                    session: session,
                    email: session.accountCredentials!.response.account.email,
                  ),
                ),
              ),
              child: Text(stringsOf(context).passwordTitle),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(localizedError(stringsOf(context), _error!)),
          if (_memberships?.isEmpty ?? false) Text(stringsOf(context).noWorkspaces),
          for (final member in _memberships ?? <MembershipSummary>[])
            ListTile(
              key: ValueKey('workspace-${member.tenantId}'),
              title: Text(member.name),
              subtitle: Text(stringsOf(context).accountRole(member.role)),
              onTap: _busy
                  ? null
                  : () => _perform(() => ref.read(sessionProvider.notifier).selectWorkspace(member.tenantId)),
            ),
          TextButton(
            onPressed: _busy
                ? null
                : () => _perform(() async {
                    final result = await ref.read(sessionProvider.notifier).memberships();
                    if (mounted) setState(() => _memberships = result);
                  }),
            child: Text(stringsOf(context).retryAction),
          ),
          Text(stringsOf(context).logoutScope),
          OutlinedButton(
            onPressed: _busy ? null : () => _perform(() => ref.read(sessionProvider.notifier).logout(everywhere: true)),
            child: Text(stringsOf(context).logoutEverywhere),
          ),
          TextButton(
            onPressed: _busy ? null : () => _perform(() => ref.read(sessionProvider.notifier).logout()),
            child: Text(stringsOf(context).logout),
          ),
        ],
      ),
    );
  }
}
