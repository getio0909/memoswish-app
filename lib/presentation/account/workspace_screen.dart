import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/confirm.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';
import 'access_screen.dart';
import 'password_screen.dart';

/// 账户根认证不创建工作区缓存，只进入服务端当前确认的成员关系；有多个时由本人选择。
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
    Future.microtask(() async {
      await _reload();
      // 只有一个工作区时没有可选的，直接进入。
      if (mounted && _error == null && _memberships?.length == 1) await _select(_memberships!.single);
    });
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

  Future<void> _select(MembershipSummary member) =>
      _perform(() => ref.read(sessionProvider.notifier).selectWorkspace(member.tenantId));

  Future<void> _reload() => _perform(() async {
    final result = await ref.read(sessionProvider.notifier).memberships();
    if (mounted) setState(() => _memberships = result);
  });

  Future<void> _closeAccount() async {
    final session = ref.read(sessionProvider);
    final confirmed = await confirmAction(
      context,
      title: (s) => s.closeAccountTitle,
      message: (s) => s.emptyAccountWarning,
      action: (s) => s.closeAccount,
      actionKey: const ValueKey('close-empty-confirm'),
    );
    if (!confirmed || !mounted || !identical(ref.read(sessionProvider), session)) return;
    final messenger = ScaffoldMessenger.of(context);
    await _perform(() async {
      final cleaned = await ref.read(sessionProvider.notifier).closeEmptyAccount();
      messenger.showMotionSnackBar(
        SnackBar(content: LocalizedText((s) => cleaned ? s.eraseDone : '${s.eraseDone}\n${s.localCleanupFailed}')),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final session = ref.watch(sessionProvider);
    final memberships = _memberships;
    final info = session?.serverInfo;
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.workspaceTitle),
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Notice(
              message: localizedError(s, _error!),
              tone: NoticeTone.error,
              action: s.retryAction,
              onAction: _busy ? null : _reload,
            ),
          // 先给出要做的事和可选工作区；账号维护放在下方，不与主要操作争夺注意力。
          if (memberships != null && memberships.isEmpty)
            Notice(message: s.noWorkspaces, action: s.retryAction, onAction: _busy ? null : _reload)
          else ...[
            Text(s.workspaceIntro, style: Theme.of(context).textTheme.bodyLarge),
            if (memberships != null)
              SectionCard.rows(
                children: [
                  for (final member in memberships)
                    SettingRow(
                      key: ValueKey('workspace-${member.tenantId}'),
                      icon: Icons.school_outlined,
                      title: member.name,
                      hint: s.accountRole(member.role),
                      enabled: !_busy,
                      onTap: () => _select(member),
                    ),
                ],
              ),
          ],
          SectionCard.rows(
            title: s.workspaceAccountSection,
            children: [
              if (session != null && session.isOpaque && info!.supportsAccessInventory)
                SettingRow(
                  icon: Icons.devices_outlined,
                  title: s.accessDevicesTitle,
                  onTap: () => openPage(context, AccessScreen(session: session)),
                ),
              if (session != null && session.isOpaque && info!.supportsPasswordLifecycle)
                SettingRow(
                  icon: Icons.password_outlined,
                  title: s.passwordTitle,
                  onTap: () => openPage(
                    context,
                    PasswordScreen(
                      baseUrl: session.baseUrl,
                      session: session,
                      email: session.accountCredentials!.response.account.email,
                    ),
                  ),
                ),
              SettingRow(
                icon: Icons.logout,
                title: s.signOut,
                enabled: !_busy,
                trailing: const SizedBox.shrink(),
                onTap: () => _perform(() => ref.read(sessionProvider.notifier).logout()),
              ),
              SettingRow(
                icon: Icons.phonelink_erase_outlined,
                title: s.logoutEverywhere,
                hint: s.logoutScope,
                enabled: !_busy,
                trailing: const SizedBox.shrink(),
                onTap: () => _perform(() => ref.read(sessionProvider.notifier).logout(everywhere: true)),
              ),
              if (memberships != null && memberships.isEmpty)
                SettingRow(
                  key: const ValueKey('close-empty-account'),
                  icon: Icons.person_remove_outlined,
                  title: s.closeAccount,
                  enabled: !_busy,
                  danger: true,
                  onTap: _closeAccount,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
