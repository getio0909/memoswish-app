import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../providers.dart';
import 'card_report_sheet.dart';
import 'catalog_screen.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'deck_preview_screen.dart';
import 'shared_decks_screen.dart';

Future<void> communityAction(
  BuildContext context,
  WidgetRef ref,
  CommunityAction action, {
  CommunityCardTarget? reportTarget,
  String? id,
  int? version,
  CommunityPreview? preview,
  double noticeAbove = 0,
}) async {
  final session = ref.read(sessionProvider);
  if (session == null) return;
  final s = stringsOf(context);
  try {
    switch (action) {
      case CommunityAction.reportCard:
        if (reportTarget != null) await openCardReport(context, ref, reportTarget);
      case CommunityAction.agent:
        await showAgentEndpoint(context, session);
      case CommunityAction.publish:
        if ({'owner', 'admin'}.contains(session.user?.role)) {
          await openSharedDecks(context);
        } else {
          communityToast(context, s.communityUnavailable);
        }
      case CommunityAction.catalog:
        if (ref.read(communityVisibleProvider)) {
          await Navigator.of(context)
              .push(motionPageRoute<void>(context, builder: (_) => const CommunityCatalogScreen()));
        }
      case CommunityAction.detail:
        if (id != null && ref.read(communityVisibleProvider)) {
          await openCommunityDetail(context, id, preview: preview);
        }
      case CommunityAction.add || CommunityAction.save:
        if (id != null && version != null && ref.read(communityVisibleProvider)) {
          await addCommunityDeck(
            context,
            ref,
            CommunityFork(publicDeckId: id, publicVersion: version),
            noticeAbove: noticeAbove,
          );
        }
      case CommunityAction.follow || CommunityAction.unfollow:
        if (id != null && ref.read(communityVisibleProvider)) {
          await ref
              .read(communityRepositoryProvider)
              .subscribe(CommunitySubscription(publicDeckId: id, subscribed: action == CommunityAction.follow));
          if (context.mounted) {
            ref.invalidate(subscriptionsProvider);
            communityToast(context, action == CommunityAction.follow ? s.communityFollowed : s.communityUnfollowed);
          }
        }
    }
  } catch (e) {
    if (context.mounted) communityToast(context, communityError(context, e));
  }
}
