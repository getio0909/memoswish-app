import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/entities/account_lifecycle.dart';
import '../../domain/entities/server.dart';
import '../../domain/entities/session.dart';
import '../../engine/auth/social_login.dart';
import '../accessibility/motion.dart';
import '../community/community_controls_screen.dart';
import '../community/community_providers.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import '../settings/usage_screen.dart';
import 'access_screen.dart';
import 'mcp_help_screen.dart';
import 'password_screen.dart';

/// 账户操作独立于刷流生命周期，保持服务端的成员和租户删除语义。
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});
  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  List<LinkedIdentity>? _identities;
  bool? _explicitCommand;
  bool _busy = false;
  bool _confirming = false;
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
    if (mounted && identical(ref.read(sessionProvider), session)) setState(() => _identities = identities);
  }

  Future<void> _perform(Future<void> Function() work) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _explicitCommand = null;
    });
    try {
      await work();
    } catch (error) {
      if (mounted) {
        setState(() => _explicitCommand = error is ApiException && error.code == 'use_explicit_command');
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
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: motionStyleOf(context),
      builder: (context) => AlertDialog(
        scrollable: true,
        title: LocalizedText((s) => s.eraseAction),
        content: LocalizedText((s) => s.eraseWarning),
        actions: [
          TextButton(
            key: const ValueKey('erase-cancel'),
            onPressed: () => Navigator.pop(context, false),
            child: LocalizedText((s) => s.cancelAction),
          ),
          FilledButton(
            key: const ValueKey('erase-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: LocalizedText((s) => s.eraseConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !identical(ref.read(sessionProvider), session)) return;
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
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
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
      final confirmed = await showDialog<bool>(
        context: context,
        animationStyle: motionStyleOf(context),
        builder: (context) => AlertDialog(
          scrollable: true,
          title: LocalizedText(
            (s) => command == 'close'
                ? s.closeAccount
                : command == 'delete'
                ? s.deleteWorkspace
                : s.leaveWorkspace,
          ),
          content: LocalizedText(
            (s) => [
              s.lifecycleWarning,
              if (command == 'close') preview!.account.userId else tenant,
              ...exclusive,
            ].join('\n'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: LocalizedText((s) => s.cancelAction)),
            FilledButton(
              key: const ValueKey('lifecycle-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: LocalizedText(
                (s) => command == 'close'
                    ? s.closeAccount
                    : command == 'delete'
                    ? s.deleteWorkspace
                    : s.leaveWorkspace,
              ),
            ),
          ],
        ),
      );
      if (mounted) setState(() => _confirming = false);
      if (confirmed != true || !mounted || !identical(ref.read(sessionProvider), session)) return;
      final result = switch (command) {
        'close' => await actions.closeAccount(
          CloseAccountRequest(confirmedUserId: preview!.account.userId, confirmedExclusiveWorkspaces: exclusive),
        ),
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final supported = ref.watch(authBrowserProvider).supported;
    if (session == null) return const Scaffold();
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: stringsOf(context).accountTitle),
      body: ScreenList(
        padding: const EdgeInsets.all(16),
        children: [
          if (session.serverInfo.requiresLogin && session.user != null && session.mode != ConnectionMode.demo)
            OutlinedButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(motionPageRoute<void>(context, builder: (_) => McpHelpScreen(session: session))),
              child: Text(stringsOf(context).mcpHelpTitle),
            ),
          if (session.mode != ConnectionMode.demo)
            OutlinedButton(
              key: const ValueKey('plan-usage'),
              onPressed: () =>
                  Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const UsageScreen())),
              child: Text(stringsOf(context).usageTitle),
            ),
          if (ref.watch(communityAccountProvider))
            OutlinedButton(
              key: const ValueKey('community-controls'),
              onPressed: () =>
                  Navigator.of(context)
                      .push(motionPageRoute<void>(context, builder: (_) => const CommunityControlsScreen())),
              child: Text(stringsOf(context).communityHiddenBlocked),
            ),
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
          Text(stringsOf(context).identitiesTitle),
          Text(stringsOf(context).recentAuth),
          if (_busy && !_confirming) const LinearProgressIndicator(),
          if (_explicitCommand != null)
            Text(_explicitCommand! ? stringsOf(context).explicitCommand : stringsOf(context).accountError),
          if (_identities == null && !_busy)
            TextButton(onPressed: () => _perform(_load), child: Text(stringsOf(context).retry)),
          if (_identities?.isEmpty ?? false) Text(stringsOf(context).noIdentities),
          for (final identity in _identities ?? <LinkedIdentity>[])
            ListTile(
              key: ValueKey('identity-${identity.provider}-${identity.subject}'),
              title: Text(identity.provider),
              subtitle: Text(identity.email ?? identity.issuer),
              trailing: TextButton(
                onPressed: _busy
                    ? null
                    : () => _perform(() async {
                        await ref.read(accountRepositoryProvider).unlink(identity.provider);
                        await _load();
                      }),
                child: Text(stringsOf(context).unlinkAction),
              ),
            ),
          if (supported)
            for (final provider in session.serverInfo.oidcProviders)
              OutlinedButton(
                key: ValueKey('link-${provider.id}'),
                onPressed: _busy ? null : () => _perform(() => _link(provider.id)),
                child: Text(stringsOf(context).linkAction(provider.name)),
              ),
          if (_busy)
            TextButton(
              onPressed: () => ref.read(socialLoginProvider).cancel(),
              child: Text(stringsOf(context).cancelAction),
            ),
          const Divider(),
          OutlinedButton(
            key: const ValueKey('export-account'),
            onPressed: _busy
                ? null
                : () => _perform(() async {
                    await ref.read(accountActionsProvider).export();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showMotionSnackBar(
                        SnackBar(content: LocalizedText((s) => s.exportSaved)),
                        tone: MessageTone.success,
                      );
                    }
                  }),
            child: Text(stringsOf(context).exportAction),
          ),
          if (session.serverInfo.supportsLifecycle) ...[
            OutlinedButton(
              key: const ValueKey('export-workspace'),
              onPressed: _busy ? null : () => _perform(() => ref.read(accountActionsProvider).exportWorkspace()),
              child: Text(stringsOf(context).workspaceExport),
            ),
            if (session.serverInfo.mode != DeploymentMode.singleUser)
              OutlinedButton(
                key: const ValueKey('leave-workspace'),
                onPressed: _busy ? null : () => _lifecycle('leave'),
                child: Text(stringsOf(context).leaveWorkspace),
              ),
            if (session.user?.role == 'owner' && session.serverInfo.mode != DeploymentMode.singleUser)
              OutlinedButton(
                key: const ValueKey('delete-workspace'),
                onPressed: _busy ? null : () => _lifecycle('delete'),
                child: Text(stringsOf(context).deleteWorkspace),
              ),
            OutlinedButton(
              key: const ValueKey('close-account'),
              onPressed: _busy ? null : () => _lifecycle('close'),
              child: Text(stringsOf(context).closeAccount),
            ),
          ] else ...[
            Text(stringsOf(context).legacyLifecycle),
            OutlinedButton(
              key: const ValueKey('erase-account'),
              onPressed: _busy ? null : _erase,
              child: Text(stringsOf(context).eraseAction),
            ),
          ],
        ],
      ),
    );
  }
}
