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

  Future<void> _reload() => _perform(() async {
    final result = await ref.read(sessionProvider.notifier).memberships();
    if (mounted) setState(() => _memberships = result);
  });

  @override
  Widget build(BuildContext context) {
    final strings = stringsOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final session = ref.watch(sessionProvider);
    final secondary = theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: strings.workspaceTitle),
      body: ScreenList(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          // 先给出要做的事和可选工作区；账户维护与注销放在下方，不与主要操作争夺注意力。
          Text(strings.workspaceIntro, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
          if (_busy) ...[const LinearProgressIndicator(), const SizedBox(height: 12)],
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: colors.errorContainer, borderRadius: BorderRadius.circular(12)),
              child: Text(localizedError(strings, _error!), style: TextStyle(color: colors.onErrorContainer)),
            ),
            const SizedBox(height: 8),
            // 仅在失败后提供重试，避免常驻的“重试”让新用户以为出错。
            OutlinedButton(onPressed: _busy ? null : _reload, child: Text(strings.retryAction)),
            const SizedBox(height: 12),
          ],
          if (_memberships?.isEmpty ?? false) ...[
            Text(strings.noWorkspaces),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _busy ? null : _reload, child: Text(strings.retryAction)),
          ],
          for (final member in _memberships ?? <MembershipSummary>[])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card.outlined(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: ValueKey('workspace-${member.tenantId}'),
                  leading: const Icon(Icons.school_outlined),
                  title: Text(member.name, style: theme.textTheme.titleMedium),
                  subtitle: Text(strings.accountRole(member.role)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy
                      ? null
                      : () => _perform(() => ref.read(sessionProvider.notifier).selectWorkspace(member.tenantId)),
                ),
              ),
            ),
          const SizedBox(height: 32),
          Text(strings.workspaceAccountSection, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          if (session case final session? when session.isOpaque && session.serverInfo.supportsAccessInventory)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(strings.accessTitle),
              onTap: () =>
                  Navigator.of(context)
                      .push(motionPageRoute<void>(context, builder: (_) => AccessScreen(session: session))),
            ),
          if (session case final session? when session.isOpaque && session.serverInfo.supportsPasswordLifecycle)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.password_outlined),
              title: Text(strings.passwordTitle),
              onTap: () => Navigator.of(context).push(
                motionPageRoute<void>(
                  context,
                  builder: (_) => PasswordScreen(
                    baseUrl: session.baseUrl,
                    session: session,
                    email: session.accountCredentials!.response.account.email,
                  ),
                ),
              ),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout),
            title: Text(strings.logout),
            enabled: !_busy,
            onTap: () => _perform(() => ref.read(sessionProvider.notifier).logout()),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.devices_other_outlined),
            title: Text(strings.logoutEverywhere),
            subtitle: Text(strings.logoutScope, style: secondary),
            enabled: !_busy,
            onTap: () => _perform(() => ref.read(sessionProvider.notifier).logout(everywhere: true)),
          ),
        ],
      ),
    );
  }
}
