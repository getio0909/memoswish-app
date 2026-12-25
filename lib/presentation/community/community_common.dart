import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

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

/// 交给系统分享；没有系统分享的平台改为复制链接。
final communityLinkSharerProvider = Provider<Future<void> Function(BuildContext, String title, Uri link)>(
  (ref) => (context, title, link) async {
    if (Platform.isLinux) return copyCommunityLink(context, link);
    await SharePlus.instance.share(
      ShareParams(text: '$title\n$link', subject: title, sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1)),
    );
  },
);

Future<void> showAgentEndpoint(BuildContext context, Session session) async {
  await Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => McpHelpScreen(session: session)));
}

/// 加入或更新只影响这一个卡组：只重新确认它的状态，不动目录的其余部分。
void _copySaved(ProviderContainer container, CommunityForkReceipt receipt) {
  container.read(communityCopiesProvider.notifier).remember(receipt);
  for (final deckId in [null, receipt.deckId]) {
    container.invalidate(currentCommunityForkProvider((publicDeckId: receipt.publicDeckId, deckId: deckId)));
  }
}

/// 一次加入多个卡组时，关注状态和学习内容只在最后刷新一次。
void _copiesChanged(ProviderContainer container) {
  container.invalidate(subscriptionsProvider);
  container.read(communityCopyRevisionProvider.notifier).changed();
}

/// 一次最多加入的卡组数；逐个调用现有接口，不会触发服务端限流。
const communityBatchLimit = 20;

typedef _AddTarget = ({Session session, bool switched});

/// 选择加入到哪个工作区并在需要时切换；取消或会话变化时返回 null。
Future<_AddTarget?> _chooseAddTarget(BuildContext context, ProviderContainer container) async {
  final session = container.read(sessionProvider)!;
  final sessions = container.read(sessionProvider.notifier);
  final members = (await sessions.memberships()).where((m) => {'owner', 'admin', 'editor'}.contains(m.role)).toList();
  if (!context.mounted || !identical(session, container.read(sessionProvider))) return null;
  final s = stringsOf(context);
  if (members.isEmpty) {
    communityToast(context, s.communityNoWorkspace);
    return null;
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
  if (target == null || !context.mounted || !identical(session, container.read(sessionProvider))) return null;
  final switched = target.tenantId != session.user?.tenantId;
  if (switched) await sessions.selectWorkspace(target.tenantId);
  final current = container.read(sessionProvider);
  if (current == null ||
      current.baseUrl != session.baseUrl ||
      current.user?.userId != session.user?.userId ||
      current.user?.tenantId != target.tenantId ||
      current.accountCredentials?.response.sessionId != session.accountCredentials?.response.sessionId) {
    return null;
  }
  return (session: current, switched: switched);
}

/// 依次加入多个卡组，返回没有加入的卡组和原因；取消选择工作区时返回 null。
///
/// 与已有卡组重复的不自动加入，留给学习者单独决定。连接中断或服务端繁忙时停止，
/// 其余的不再逐个等待超时。重复提交同一版本由服务端返回原有副本，可以安全重试。
Future<Map<String, String>?> addCommunityDecks(
  BuildContext context,
  WidgetRef ref,
  List<CommunityFork> commands, {
  required ValueChanged<String> onAdded,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final s = stringsOf(context);
  final target = await _chooseAddTarget(context, container);
  if (target == null) return null;
  final current = target.session;
  final repository = container.read(communityRepositoryProvider);
  final problems = <String, String>{};
  var added = false;
  Object? stopped;
  for (final command in commands) {
    final id = command.publicDeckId;
    if (stopped != null) {
      problems[id] = localizedError(s, stopped);
      continue;
    }
    try {
      if (current.serverInfo.supportsCommunityForkPreviews &&
          (await repository.forkOverlap(command)).decks.isNotEmpty) {
        problems[id] = s.catalogBatchOverlap;
        continue;
      }
      if (!identical(current, container.read(sessionProvider))) return null;
      final receipt = await repository.fork(command);
      if (!identical(current, container.read(sessionProvider))) return null;
      added = true;
      _copySaved(container, receipt);
      onAdded(id);
    } catch (error) {
      if (!identical(current, container.read(sessionProvider))) return null;
      problems[id] = localizedError(s, error);
      final status = error is ApiException ? error.statusCode : null;
      if (status == null || status == 401 || status == 429 || status >= 500) stopped = error;
    }
  }
  if (added) _copiesChanged(container);
  return problems;
}

final _addedNotice = Expando<bool>();

Future<void> addCommunityDeck(
  BuildContext context,
  WidgetRef ref,
  CommunityFork command, {
  bool acknowledgeVersion = false,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final s = stringsOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final target = await _chooseAddTarget(context, container);
  if (target == null) return;
  final current = target.session;
  try {
    final repository = container.read(communityRepositoryProvider);
    if (current.serverInfo.supportsCommunityForkPreviews) {
      final overlap = await repository.forkOverlap(command);
      if (!navigator.mounted) return;
      // 切换工作区会关闭原私有路由，提示随已校验的新工作区显示。
      if (!target.switched && !context.mounted) return;
      final presentation = target.switched ? navigator.context : context;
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
    _copySaved(container, receipt);
    _copiesChanged(container);
    if (acknowledgeVersion) {
      unawaited(
        container
            .read(communityVersionNoticesProvider.notifier)
            .acknowledge(container.read(accountScopeProvider), receipt.publicDeckId, receipt.publicVersion),
      );
    }
    // 连续加入时只显示一条，不让相同的提示排队；每个按钮已各自显示结果。
    if (messenger.mounted && _addedNotice[messenger] == null) {
      _addedNotice[messenger] = true;
      unawaited(
        messenger
            .showMotionSnackBar(SnackBar(content: Text(s.communityAdded)), tone: MessageTone.success)
            .closed
            .whenComplete(() => _addedNotice[messenger] = null),
      );
    }
  } catch (error) {
    if (messenger.mounted && identical(current, container.read(sessionProvider))) {
      messenger.showMotionSnackBar(
        SnackBar(content: Text(communityError(messenger.context, error))),
        tone: MessageTone.error,
      );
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
    _copySaved(container, result.copy);
    _copiesChanged(container);
    messenger.showMotionSnackBar(
      SnackBar(content: Text(s.catalogUpdateSummary(result.updated, result.added, result.archived, result.keptLocal))),
      tone: MessageTone.success,
    );
  } catch (error) {
    if (messenger.mounted && identical(session, container.read(sessionProvider))) {
      messenger.showMotionSnackBar(
        SnackBar(content: Text(communityError(messenger.context, error))),
        tone: MessageTone.error,
      );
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
