import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/json.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../account/mcp_help_screen.dart';
import '../content/content_screen.dart';
import '../l10n/localization.dart';
import '../providers.dart';
import 'community_providers.dart';
import 'fork_diff_screen.dart';
import 'overlap_dialog.dart';

final _communityLicenses = <String, ({String label, String url})>{
  CommunityLicense.ccBySa40.wire: (label: 'CC BY-SA 4.0', url: 'https://creativecommons.org/licenses/by-sa/4.0/'),
};

String communityLicenseLabel(String license) => _communityLicenses[license]?.label ?? license;

String? communityLicenseUrl(String license) => _communityLicenses[license]?.url;

String communityError(BuildContext context, Object error) =>
    error is ApiException && (error.statusCode == 404 || error.statusCode == 501)
    ? stringsOf(context).communityUnavailable
    : localizedError(stringsOf(context), error);

void communityToast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showMotionSnackBar(SnackBar(content: Text(message)));

Future<void> copyCommunityLink(BuildContext context, Uri url) async {
  await Clipboard.setData(ClipboardData(text: url.toString()));
  if (context.mounted) communityToast(context, stringsOf(context).communityLinkCopied);
}

Future<void> showAgentEndpoint(BuildContext context, Session session) async {
  await Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => McpHelpScreen(session: session)));
}

Future<void> addCommunityDeck(
  BuildContext context,
  WidgetRef ref,
  CommunityFork command, {
  bool acknowledgeVersion = false,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final session = container.read(sessionProvider)!;
  final sessions = container.read(sessionProvider.notifier);
  final members = (await sessions.memberships()).where((m) => {'owner', 'admin', 'editor'}.contains(m.role)).toList();
  if (!context.mounted || !identical(session, container.read(sessionProvider))) return;
  final s = stringsOf(context);
  if (members.isEmpty) {
    communityToast(context, s.communityNoWorkspace);
    return;
  }
  final target = members.length == 1
      ? members.single
      : await showDialog<MembershipSummary>(
          context: context,
          animationStyle: motionStyleOf(context),
          builder: (ctx) => SimpleDialog(
            title: Text(s.communityDestination),
            children: [
              for (final member in members)
                SimpleDialogOption(onPressed: () => Navigator.pop(ctx, member), child: Text(member.name)),
            ],
          ),
        );
  if (target == null || !context.mounted || !identical(session, container.read(sessionProvider))) return;
  final messenger = ScaffoldMessenger.of(context);
  final switchedWorkspace = target.tenantId != session.user?.tenantId;
  final navigator = Navigator.of(context, rootNavigator: true);
  if (switchedWorkspace) await sessions.selectWorkspace(target.tenantId);
  final current = container.read(sessionProvider);
  if (current == null ||
      current.baseUrl != session.baseUrl ||
      current.user?.userId != session.user?.userId ||
      current.user?.tenantId != target.tenantId ||
      current.accountCredentials?.response.sessionId != session.accountCredentials?.response.sessionId) {
    return;
  }
  try {
    final repository = container.read(communityRepositoryProvider);
    if (current.serverInfo.supportsCommunityForkPreviews) {
      final overlap = await repository.forkOverlap(command);
      if (!navigator.mounted) return;
      // 切换工作区会关闭原私有路由，提示随已校验的新工作区显示。
      final presentation = switchedWorkspace ? navigator.context : context;
      if (!presentation.mounted || !identical(current, container.read(sessionProvider))) return;
      if (overlap.decks.isNotEmpty) {
        final choice = await showCommunityOverlap(presentation, current, overlap);
        if (!presentation.mounted || !identical(current, container.read(sessionProvider))) return;
        if (choice?.deckId case final deckId?) {
          final selected = await navigator.push<String>(
            motionPageRoute<String>(presentation, builder: (_) => ContentScreen(initialDeckId: deckId)),
          );
          if (selected != null && navigator.mounted && identical(current, container.read(sessionProvider))) {
            navigator.popUntil((route) => route.isFirst);
            container.read(communityStudySelectionProvider.notifier).select(current, selected);
          }
          return;
        }
        if (choice?.join != true) return;
      }
    }
    final receipt = await repository.fork(command);
    if (!identical(current, container.read(sessionProvider))) return;
    container.read(communityCopiesProvider.notifier).remember(receipt);
    if (acknowledgeVersion) {
      unawaited(
        container
            .read(communityVersionNoticesProvider.notifier)
            .acknowledge(container.read(accountScopeProvider), receipt.publicDeckId, receipt.publicVersion),
      );
    }
    container.invalidate(subscriptionsProvider);
    container.read(communityRevisionProvider.notifier).changed();
    if (messenger.mounted) messenger.showMotionSnackBar(SnackBar(content: Text(s.communityAdded)));
  } catch (error) {
    if (messenger.mounted && identical(current, container.read(sessionProvider))) {
      messenger.showMotionSnackBar(SnackBar(content: Text(communityError(messenger.context, error))));
    }
  }
}

CommunityFork? cardCommunityOrigin(LearnCard card) {
  final raw = card.attributes['community_origin'];
  if (raw is! JsonMap) return null;
  try {
    final origin = CommunityFork.fromJson(raw);
    if (origin.publicDeckId.trim().isNotEmpty && origin.publicVersion > 0) return origin;
  } on ProtocolException {
    return null;
  }
  return null;
}

Future<void> offerCommunityVersion(
  BuildContext context,
  WidgetRef ref, {
  required CommunityFork command,
  String? updateDeckId,
  required String title,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final session = container.read(sessionProvider);
  final s = stringsOf(context);
  final commandForDiff = updateDeckId == null
      ? null
      : CommunityForkUpdate(
          deckId: updateDeckId,
          publicDeckId: command.publicDeckId,
          publicVersion: command.publicVersion,
        );
  String? previewToken;
  final bool? accepted;
  if (commandForDiff != null && session != null && session.serverInfo.supportsCommunityForkPreviews) {
    previewToken = await Navigator.of(context).push(
      motionPageRoute<String>(
        context,
        builder: (_) => CommunityForkDiffScreen(command: commandForDiff, title: title, session: session),
      ),
    );
    accepted = previewToken != null;
  } else {
    accepted = await showDialog<bool>(
      context: context,
      animationStyle: motionStyleOf(context),
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(s.catalogUpdateTo(title, command.publicVersion)),
        content: Text(updateDeckId == null ? s.catalogUpdateCopyHint : s.catalogUpdateHint),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(s.cancelAction)),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(updateDeckId == null ? s.catalogAddVersion : s.communityUpdateAction),
          ),
        ],
      ),
    );
  }
  if (accepted != true ||
      !context.mounted ||
      !identical(session, container.read(sessionProvider)) ||
      !container.read(communityVisibleProvider)) {
    return;
  }
  if (updateDeckId == null) {
    await addCommunityDeck(context, ref, command, acknowledgeVersion: true);
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  try {
    final result = await container
        .read(communityRepositoryProvider)
        .updateFork(
          CommunityForkUpdate(
            deckId: updateDeckId,
            publicDeckId: command.publicDeckId,
            publicVersion: command.publicVersion,
            previewToken: previewToken,
          ),
        );
    if (!messenger.mounted || !identical(session, container.read(sessionProvider))) return;
    container.read(communityCopiesProvider.notifier).remember(result.copy);
    container.invalidate(subscriptionsProvider);
    container.read(communityRevisionProvider.notifier).changed();
    messenger.showMotionSnackBar(
      SnackBar(content: Text(s.catalogUpdateSummary(result.updated, result.added, result.archived, result.keptLocal))),
    );
  } catch (error) {
    if (messenger.mounted && identical(session, container.read(sessionProvider))) {
      messenger.showMotionSnackBar(SnackBar(content: Text(communityError(messenger.context, error))));
    }
  }
}

/// 作者撤展前确认；只有明确确认才发送带期望版本的撤展命令。
Future<bool> confirmCommunityUnpublish(BuildContext context) async {
  final s = stringsOf(context);
  return await showDialog<bool>(
        context: context,
        animationStyle: motionStyleOf(context),
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: Text(s.communityUnpublish),
          content: Text(s.communityUnpublishConfirm),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(s.cancelAction)),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(s.communityUnpublish)),
          ],
        ),
      ) ??
      false;
}
