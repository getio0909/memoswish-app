import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/entities/account_lifecycle.dart';
import '../../domain/entities/server.dart';
import '../../domain/entities/session.dart';
import '../../engine/auth/account_actions.dart';
import '../../engine/auth/social_login.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/confirm.dart';
import '../layout/name_avatar.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';
import 'access_screen.dart';
import 'backup_screen.dart';
import 'password_screen.dart';

/// 账户操作失败时要说明的原因。
enum _AccountFailure { explicit, unlink, owner, shared, other }

/// 账户操作独立于刷流生命周期，保持服务端的成员和租户删除语义。
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});
  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  List<LinkedIdentity>? _identities;
  _AccountFailure? _failure;

  /// 这个账号加入的工作区数量；读到之前为 null。
  int? _workspaces;

  /// 还有别人在用自己拥有的工作区，要先删除它才能删除账号。
  bool _shared = false;
  bool _busy = false;
  bool _confirming = false;
  bool _linking = false;
  late final SocialLogin _login;

  @override
  void initState() {
    super.initState();
    _login = ref.read(socialLoginProvider);
    Future.microtask(() => _perform(_load));
  }

  Future<void> _load() async {
    final session = ref.read(sessionProvider);
    final identities = session!.serverInfo.oidcProviders.isEmpty
        ? <LinkedIdentity>[]
        : await ref.read(accountRepositoryProvider).identities();
    if (!mounted || !identical(ref.read(sessionProvider), session)) return;
    setState(() => _identities = identities);
    if (!session.isOpaque) return;
    final memberships = await ref.read(sessionProvider.notifier).memberships();
    if (mounted) setState(() => _workspaces = memberships.length);
  }

  Future<void> _perform(Future<void> Function() work, {_AccountFailure failure = _AccountFailure.other}) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await work();
    } catch (error) {
      if (mounted) {
        final code = error is ApiException ? error.code : null;
        setState(
          () => _failure = switch (failure) {
            _ when code == 'use_explicit_command' => _AccountFailure.explicit,
            _AccountFailure.owner when code != 'conflict' => _AccountFailure.other,
            _AccountFailure.other when code == 'conflict' && _shared => _AccountFailure.shared,
            _ => failure,
          },
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _login.cancel();
    super.dispose();
  }

  Future<void> _link(String provider) async {
    final session = ref.read(sessionProvider)!;
    await ref.read(sessionProvider.notifier).freshAccess(session);
    if (session.isOpaque) {
      final api = ref.read(apiFactoryProvider)(session.baseUrl, accessToken: session.accessToken);
      try {
        await _login.linkSession(api, provider);
      } finally {
        api.close();
      }
      if (mounted && identical(ref.read(sessionProvider), session)) await _load();
      return;
    }
    final result = await ref
        .read(socialLoginProvider)
        .run(ref.read(apiFactoryProvider)(session.baseUrl, accessToken: session.accessToken), provider, link: true);
    if (!mounted || !identical(ref.read(sessionProvider), session)) return;
    // 关联完成响应必须仍属于发起关联的同一账户，不替换现有 App JWT。
    if (result.user.userId != session.user?.userId || result.user.tenantId != session.user?.tenantId) {
      throw StateError('Linked account mismatch');
    }
    await _load();
  }

  Future<void> _erase() async {
    final session = ref.read(sessionProvider);
    final confirmed = await confirmAction(
      context,
      title: (s) => s.closeAccountTitle,
      message: (s) => s.eraseWarning,
      action: (s) => s.closeAccount,
      actionKey: const ValueKey('erase-confirm'),
      cancelKey: const ValueKey('erase-cancel'),
    );
    if (!confirmed || !mounted || !identical(ref.read(sessionProvider), session)) return;
    final actions = ref.read(accountActionsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await _perform(() async {
      final result = await actions.erase();
      final current = ref.read(sessionProvider);
      if (current != null && !identical(current, session)) return;
      messenger.showMotionSnackBar(
        SnackBar(
          content: LocalizedText((s) {
            final notice = result.status == 202 ? s.erasePending : s.eraseDone;
            return result.localCleanupFailed ? '$notice\n${s.localCleanupFailed}' : notice;
          }),
        ),
      );
      navigator.popUntil((route) => route.isFirst);
    });
  }

  Future<void> _lifecycle(String command) async {
    final session = ref.read(sessionProvider);
    final actions = ref.read(accountActionsProvider);
    final sessions = ref.read(sessionProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    Future<AccountErasureResult> close(PersonalAccountExport preview, List<String> exclusive) async {
      try {
        return await actions.closeAccount(
          CloseAccountRequest(confirmedUserId: preview.account.userId, confirmedExclusiveWorkspaces: exclusive),
        );
      } on ApiException catch (error) {
        _shared = error.code == 'conflict' && preview.workspaces.length > exclusive.length;
        rethrow;
      }
    }

    await _perform(() async {
      PersonalAccountExport? preview;
      if (command == 'close') preview = await actions.closurePreview();
      if (!mounted || !identical(ref.read(sessionProvider), session)) return;
      final tenant = session!.user?.tenantId ?? 'local';
      final exclusive =
          preview?.workspaces
              .where((workspace) => workspace.exclusive)
              .map((workspace) => workspace.tenantId)
              .toList() ??
          <String>[];
      setState(() => _confirming = true);
      final confirmed = await confirmAction(
        context,
        title: (s) => switch (command) {
          'close' => s.closeAccountTitle,
          'delete' => s.deleteWorkspaceTitle,
          _ => s.leaveWorkspaceTitle,
        },
        message: (s) => switch (command) {
          'close' => [
            s.closeAccountWarning,
            // 和别人共用的工作区里也有自己的进度，同样要单独备份。
            if ((preview?.workspaces.length ?? 0) > 1)
              [if (exclusive.length > 1) s.closeAccountWorkspaces(exclusive.length), s.closeAccountEach].join(' '),
          ].join('\n\n'),
          'delete' => s.deleteWorkspaceWarning,
          _ => s.leaveWorkspaceWarning,
        },
        action: (s) => switch (command) {
          'close' => s.closeAccount,
          'delete' => s.deleteWorkspace,
          _ => s.leaveWorkspace,
        },
        actionKey: const ValueKey('lifecycle-confirm'),
        instead: command == 'close' && session.serverInfo.supportsStudyProgress
            ? (label: (s) => s.closeAccountBackup, open: () => unawaited(openPage(context, const BackupScreen())))
            : null,
      );
      if (mounted) setState(() => _confirming = false);
      if (!confirmed || !mounted || !identical(ref.read(sessionProvider), session)) return;
      final result = switch (command) {
        'close' => await close(preview!, exclusive),
        'delete' => await actions.deleteWorkspace(WorkspaceConfirmation(confirmedTenantId: tenant)),
        _ => await actions.leave(WorkspaceConfirmation(confirmedTenantId: tenant)),
      };
      final current = ref.read(sessionProvider);
      if (current != null && !identical(current, session)) return;
      messenger.showMotionSnackBar(
        SnackBar(
          content: LocalizedText((s) {
            final notice = result.status == 202 ? s.lifecyclePending : s.lifecycleDone;
            return result.localCleanupFailed ? '$notice\n${s.localCleanupFailed}' : notice;
          }),
        ),
      );
      navigator.popUntil((route) => route.isFirst);
      if (command == 'close' || !session.isOpaque) return;
      // 离开或删除工作区不会撤销账号的登录；这里一并退出，不给学习者留下“尚未撤销”的错误。
      try {
        await sessions.logout();
      } catch (_) {
        // 断网时由会话保留待撤销记录并说明。
      }
    }, failure: command == 'leave' ? _AccountFailure.owner : _AccountFailure.other);
  }

  Future<void> _export(Future<void> Function() save) => _perform(() async {
    await save();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showMotionSnackBar(SnackBar(content: LocalizedText((s) => s.exportSaved)), tone: MessageTone.success);
  });

  /// 离开账号页回到起始页，再执行会结束当前会话的操作。
  Future<void> _leave(Future<void> Function(SessionController sessions) action) async {
    final sessions = ref.read(sessionProvider.notifier);
    Navigator.of(context).popUntil((route) => route.isFirst);
    try {
      await action(sessions);
    } catch (_) {}
  }

  Future<void> _signOutEverywhere() async {
    final session = ref.read(sessionProvider);
    final confirmed = await confirmAction(
      context,
      title: (s) => s.logoutEverywhereTitle,
      message: (s) => s.logoutScope,
      action: (s) => s.logoutEverywhere,
      danger: false,
    );
    if (confirmed && mounted && identical(ref.read(sessionProvider), session)) {
      await _leave((sessions) => sessions.logout(everywhere: true));
    }
  }

  Widget _action(String label, VoidCallback? onPressed, {Key? key}) => OutlinedButton(
    key: key,
    style: ReadingLayout.compactButtonStyle,
    onPressed: _busy ? null : onPressed,
    child: Text(label),
  );

  /// 可以用来登录的外部账号：已连接的显示邮箱，没连接的给出“连接”。
  List<Widget> _linkedAccounts(Session session, bool supported) {
    final s = stringsOf(context);
    final identities = _identities ?? const <LinkedIdentity>[];
    final providers = session.serverInfo.oidcProviders;
    return [
      for (final identity in identities)
        SettingRow(
          key: ValueKey('identity-${identity.provider}-${identity.subject}'),
          icon: Icons.link,
          title: providers.where((p) => p.id == identity.provider).firstOrNull?.name ?? identity.provider,
          hint: identity.email ?? identity.issuer,
          action: _action(
            s.unlinkAction,
            () => _perform(() async {
              await ref.read(accountRepositoryProvider).unlink(identity.provider);
              await _load();
            }, failure: _AccountFailure.unlink),
          ),
        ),
      if (supported)
        for (final provider in providers)
          if (identities.every((identity) => identity.provider != provider.id))
            SettingRow(
              icon: Icons.add_link,
              title: provider.name,
              hint: s.notLinked,
              action: _action(s.linkAction, key: ValueKey('link-${provider.id}'), () async {
                setState(() => _linking = true);
                await _perform(() => _link(provider.id));
                if (mounted) setState(() => _linking = false);
              }),
            ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final supported = ref.watch(authBrowserProvider).supported;
    if (session == null) return const Scaffold();
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final info = session.serverInfo;
    final account = session.accountCredentials?.response.account;
    final owner = session.user?.role == 'owner';
    final multi = info.mode != DeploymentMode.singleUser;
    final linked = _linkedAccounts(session, supported);
    final signIn = [
      if (account != null && info.supportsPasswordLifecycle)
        SettingRow(
          key: const ValueKey('account-password'),
          icon: Icons.password_outlined,
          title: s.passwordTitle,
          onTap: () =>
              openPage(context, PasswordScreen(baseUrl: session.baseUrl, session: session, email: account.email)),
        ),
      if (session.isOpaque && info.supportsAccessInventory)
        SettingRow(
          key: const ValueKey('account-devices'),
          icon: Icons.devices_outlined,
          title: s.accessDevicesTitle,
          onTap: () => openPage(context, AccessScreen(session: session)),
        ),
      if (session.isOpaque)
        SettingRow(
          key: const ValueKey('logout-everywhere'),
          icon: Icons.phonelink_erase_outlined,
          title: s.logoutEverywhere,
          enabled: !_busy,
          trailing: const SizedBox.shrink(),
          onTap: _signOutEverywhere,
        ),
    ];
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.accountTitle),
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          if (session.user case final user?)
            Row(
              spacing: 12,
              children: [
                NameAvatar(name: user.displayName),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.displayName, style: ReadingLayout.sectionHeading),
                      Text(
                        account?.email ?? s.accountRole(user.role),
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          if (_busy && !_confirming)
            Row(
              spacing: 12,
              children: [
                const Expanded(child: LinearProgressIndicator()),
                // 等待浏览器登录时可以随时放弃。
                if (_linking)
                  TextButton(onPressed: () => ref.read(socialLoginProvider).cancel(), child: Text(s.cancelAction)),
              ],
            ),
          if (_failure case final failure?)
            Notice(
              message: switch (failure) {
                _AccountFailure.explicit => s.explicitCommand,
                _AccountFailure.unlink => s.unlinkError,
                _AccountFailure.owner => s.leaveOwnerError,
                _AccountFailure.shared => s.closeSharedError,
                _AccountFailure.other => s.accountError,
              },
              tone: NoticeTone.error,
              action: (_identities == null || (session.isOpaque && _workspaces == null)) && !_busy ? s.retry : null,
              onAction: () => _perform(_load),
            ),
          if (signIn.isNotEmpty) SectionCard.rows(title: s.accountSignIn, children: signIn),
          if (linked.isNotEmpty) SectionCard.rows(title: s.identitiesTitle, footnote: s.recentAuth, children: linked),
          SectionCard.rows(
            title: s.accountData,
            children: [
              SettingRow(
                key: const ValueKey('export-account'),
                icon: Icons.download_outlined,
                title: s.exportAction,
                hint: s.exportHint,
                enabled: !_busy,
                trailing: const SizedBox.shrink(),
                onTap: () => _export(() => ref.read(accountActionsProvider).export()),
              ),
              if (info.supportsLifecycle)
                SettingRow(
                  key: const ValueKey('export-workspace'),
                  icon: Icons.folder_zip_outlined,
                  title: s.workspaceExport,
                  hint: s.workspaceExportHint,
                  enabled: !_busy,
                  trailing: const SizedBox.shrink(),
                  onTap: () => _export(() => ref.read(accountActionsProvider).exportWorkspace()),
                ),
            ],
          ),
          // 只有自己的一个工作区时，切换没有去处，退出必然失败，删除后账号就不能再用；这时只提供删除账号。
          if (multi &&
              (session.isOpaque
                  ? _workspaces != null && !(_workspaces == 1 && owner && !_shared)
                  : info.supportsLifecycle))
            SectionCard.rows(
              title: s.workspaceSection,
              footnote: s.workspaceHint,
              children: [
                if (session.isOpaque)
                  SettingRow(
                    key: const ValueKey('choose-workspace'),
                    icon: Icons.workspaces_outline,
                    title: s.workspaceSwitch,
                    enabled: !_busy,
                    onTap: () => _leave((sessions) => sessions.chooseWorkspace()),
                  ),
                if (info.supportsLifecycle) ...[
                  SettingRow(
                    key: const ValueKey('leave-workspace'),
                    icon: Icons.exit_to_app,
                    title: s.leaveWorkspace,
                    enabled: !_busy,
                    danger: true,
                    onTap: () => _lifecycle('leave'),
                  ),
                  if (owner)
                    SettingRow(
                      key: const ValueKey('delete-workspace'),
                      icon: Icons.folder_delete_outlined,
                      title: s.deleteWorkspace,
                      enabled: !_busy,
                      danger: true,
                      onTap: () => _lifecycle('delete'),
                    ),
                ],
              ],
            ),
          SectionCard.rows(
            footnote: info.supportsLifecycle ? null : s.legacyLifecycle,
            children: [
              SettingRow(
                key: ValueKey(info.supportsLifecycle ? 'close-account' : 'erase-account'),
                icon: Icons.person_remove_outlined,
                title: s.closeAccount,
                enabled: !_busy,
                danger: true,
                onTap: info.supportsLifecycle ? () => _lifecycle('close') : _erase,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
