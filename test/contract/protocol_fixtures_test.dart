// 跨语言契约测试：解析 Rust 服务端生成的 protocol/fixtures/*.json，
// 并校验 Dart 模型 toJson 与 fixture 逐字段一致（JSON 级别往返）。
//
// 任何一侧协议漂移都会让这里失败。修改协议的正确顺序：
// 在服务端仓库运行 `make contracts`，同步契约并更新 Dart 模型。

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/data/demo/demo_feed.dart';
import 'package:memoswish/domain/domain.dart';

import '../compatibility/frozen/v2_22/domain/entities/feed.dart' as frozen;
import '../support/fakes.dart';

/// fixture 文件名 → (解析, 序列化) 对。
typedef _Codec = ({Object Function(JsonMap)? parse, JsonMap Function(Object) encode, String schema});

final Map<String, Object Function(JsonMap)> _requestEncoders = {
  'login-request.json': (m) => LoginRequest(email: m.reqString('email'), password: m.reqString('password')),
  'register-request.json': (m) {
    final consent = m['consent'];
    final payload = consent == null ? null : asJsonMap(consent);
    return RegisterRequest(
      email: m.reqString('email'),
      password: m.reqString('password'),
      displayName: m.reqString('display_name'),
      tenantName: m.optString('tenant_name'),
      consent: payload == null
          ? null
          : RegistrationConsent(
              noticeVersion: payload.reqString('notice_version'),
              termsVersion: payload.reqString('terms_version'),
              adultRegion: payload.reqString('adult_region'),
            ),
    );
  },
};

final Map<String, _Codec> _codecs = {
  'public-deck-snapshot-recorded.json': (
    parse: PublicDeckSnapshot.fromJson,
    encode: (o) => (o as PublicDeckSnapshot).toJson(),
    schema: 'public-deck-snapshot',
  ),
  'card-recorded.json': (parse: LearnCard.fromJson, encode: (o) => (o as LearnCard).toJson(), schema: 'card'),
  'public-deck-snapshot.json': (
    parse: PublicDeckSnapshot.fromJson,
    encode: (o) => (o as PublicDeckSnapshot).toJson(),
    schema: 'public-deck-snapshot',
  ),
  'public-deck-detail.json': (
    parse: PublicDeckDetail.fromJson,
    encode: (o) => (o as PublicDeckDetail).toJson(),
    schema: 'public-deck-detail',
  ),
  'public-catalog-query.json': (
    parse: PublicCatalogQuery.fromJson,
    encode: (o) => (o as PublicCatalogQuery).toJson(),
    schema: 'public-catalog-query',
  ),
  'public-catalog-page.json': (
    parse: PublicCatalogPage.fromJson,
    encode: (o) => (o as PublicCatalogPage).toJson(),
    schema: 'public-catalog-page',
  ),
  'community-proposal-request.json': (
    parse: CommunityProposalRequest.fromJson,
    encode: (o) => (o as CommunityProposalRequest).toJson(),
    schema: 'community-proposal-request',
  ),
  'community-proposal-receipt.json': (
    parse: CommunityProposalReceipt.fromJson,
    encode: (o) => (o as CommunityProposalReceipt).toJson(),
    schema: 'community-proposal-receipt',
  ),
  'community-proposal-preview.json': (
    parse: CommunityProposalPreview.fromJson,
    encode: (o) => (o as CommunityProposalPreview).toJson(),
    schema: 'community-proposal-preview',
  ),
  'community-approval.json': (
    parse: CommunityApproval.fromJson,
    encode: (o) => (o as CommunityApproval).toJson(),
    schema: 'community-approval',
  ),
  'community-unpublish.json': (
    parse: CommunityUnpublish.fromJson,
    encode: (o) => (o as CommunityUnpublish).toJson(),
    schema: 'community-unpublish',
  ),
  'community-fork.json': (
    parse: CommunityFork.fromJson,
    encode: (o) => (o as CommunityFork).toJson(),
    schema: 'community-fork',
  ),
  'community-fork-receipt.json': (
    parse: CommunityForkReceipt.fromJson,
    encode: (o) => (o as CommunityForkReceipt).toJson(),
    schema: 'community-fork-receipt',
  ),
  'community-fork-diff-query.json': (
    parse: CommunityForkDiffQuery.fromJson,
    encode: (value) => (value as CommunityForkDiffQuery).toJson(),
    schema: 'community-fork-diff-query',
  ),
  'community-fork-diff.json': (
    parse: CommunityForkDiff.fromJson,
    encode: (value) => (value as CommunityForkDiff).toJson(),
    schema: 'community-fork-diff',
  ),
  'community-fork-overlap.json': (
    parse: CommunityForkOverlap.fromJson,
    encode: (value) => (value as CommunityForkOverlap).toJson(),
    schema: 'community-fork-overlap',
  ),
  'community-fork-update.json': (
    parse: CommunityForkUpdate.fromJson,
    encode: (o) => (o as CommunityForkUpdate).toJson(),
    schema: 'community-fork-update',
  ),
  'community-fork-update-receipt.json': (
    parse: CommunityForkUpdateReceipt.fromJson,
    encode: (o) => (o as CommunityForkUpdateReceipt).toJson(),
    schema: 'community-fork-update-receipt',
  ),
  'anonymous-community-feed-query.json': (
    parse: AnonymousCommunityFeedQuery.fromJson,
    encode: (o) => (o as AnonymousCommunityFeedQuery).toJson(),
    schema: 'anonymous-community-feed-query',
  ),
  'community-list-query.json': (
    parse: CommunityListQuery.fromJson,
    encode: (o) => (o as CommunityListQuery).toJson(),
    schema: 'community-list-query',
  ),
  'community-subscriptions-page.json': (
    parse: CommunitySubscriptionsPage.fromJson,
    encode: (o) => (o as CommunitySubscriptionsPage).toJson(),
    schema: 'community-subscriptions-page',
  ),
  'published-deck.json': (
    parse: PublishedDeck.fromJson,
    encode: (o) => (o as PublishedDeck).toJson(),
    schema: 'published-deck',
  ),
  'community-author-profile.json': (
    parse: CommunityAuthorProfile.fromJson,
    encode: (o) => (o as CommunityAuthorProfile).toJson(),
    schema: 'community-author-profile',
  ),
  'community-author-profile-update.json': (
    parse: CommunityAuthorProfileUpdate.fromJson,
    encode: (o) => (o as CommunityAuthorProfileUpdate).toJson(),
    schema: 'community-author-profile-update',
  ),
  'community-hidden-decks-page.json': (
    parse: CommunityHiddenDecksPage.fromJson,
    encode: (o) => (o as CommunityHiddenDecksPage).toJson(),
    schema: 'community-hidden-decks-page',
  ),
  'community-blocked-authors-page.json': (
    parse: CommunityBlockedAuthorsPage.fromJson,
    encode: (o) => (o as CommunityBlockedAuthorsPage).toJson(),
    schema: 'community-blocked-authors-page',
  ),
  'community-subscription.json': (
    parse: CommunitySubscription.fromJson,
    encode: (o) => (o as CommunitySubscription).toJson(),
    schema: 'community-subscription',
  ),
  'community-report.json': (
    parse: CommunityReport.fromJson,
    encode: (o) => (o as CommunityReport).toJson(),
    schema: 'community-report',
  ),
  'community-card-report.json': (
    parse: CommunityReport.fromJson,
    encode: (o) => (o as CommunityReport).toJson(),
    schema: 'community-card-report',
  ),
  'community-card-reports-page.json': (
    parse: CommunityCardReportsPage.fromJson,
    encode: (o) => (o as CommunityCardReportsPage).toJson(),
    schema: 'community-card-reports-page',
  ),
  'community-hide.json': (
    parse: CommunityHide.fromJson,
    encode: (o) => (o as CommunityHide).toJson(),
    schema: 'community-hide',
  ),
  'community-block.json': (
    parse: CommunityBlock.fromJson,
    encode: (o) => (o as CommunityBlock).toJson(),
    schema: 'community-block',
  ),
  'account-feed-preferences.json': (
    parse: AccountFeedPreferences.fromJson,
    encode: (o) => (o as AccountFeedPreferences).toJson(),
    schema: 'account-feed-preferences',
  ),
  'account-feed-preference-update.json': (
    parse: AccountFeedPreferenceUpdate.fromJson,
    encode: (o) => (o as AccountFeedPreferenceUpdate).toJson(),
    schema: 'account-feed-preference-update',
  ),
  'mixed-feed-page.json': (
    parse: MixedFeedPage.fromJson,
    encode: (o) => (o as MixedFeedPage).toJson(),
    schema: 'mixed-feed-page',
  ),
  'anonymous-community-feed.json': (
    parse: AnonymousCommunityFeed.fromJson,
    encode: (o) => (o as AnonymousCommunityFeed).toJson(),
    schema: 'anonymous-community-feed',
  ),
  'feed-query-community.json': (
    parse: FeedQuery.fromJson,
    encode: (o) => (o as FeedQuery).toJson(),
    schema: 'feed-query',
  ),
  'speech-diagnostic.json': (
    parse: SpeechDiagnostic.fromJson,
    encode: (o) => (o as SpeechDiagnostic).toJson(),
    schema: 'speech-diagnostic',
  ),
  'bgm-clip.json': (parse: BgmClip.fromJson, encode: (o) => (o as BgmClip).toJson(), schema: 'bgm-clip'),
  'card-media.json': (parse: LearnCard.fromJson, encode: (o) => (o as LearnCard).toJson(), schema: 'card'),
  'learner-preferences.json': (
    parse: LearnerPreferences.fromJson,
    encode: (o) => (o as LearnerPreferences).toJson(),
    schema: 'learner-preferences',
  ),
  'retention-command.json': (
    parse: RetentionCommand.fromJson,
    encode: (o) => (o as RetentionCommand).toJson(),
    schema: 'retention-command',
  ),
  'retention-command-absent.json': (
    parse: RetentionCommand.fromJson,
    encode: (o) => (o as RetentionCommand).toJson(),
    schema: 'retention-command',
  ),
  'retention-command-reset.json': (
    parse: RetentionCommand.fromJson,
    encode: (o) => (o as RetentionCommand).toJson(),
    schema: 'retention-command',
  ),
  'card-control-command.json': (
    parse: CardControlCommand.fromJson,
    encode: (o) => (o as CardControlCommand).toJson(),
    schema: 'card-control-command',
  ),
  'learner-card-control.json': (
    parse: LearnerCardControl.fromJson,
    encode: (o) => (o as LearnerCardControl).toJson(),
    schema: 'learner-card-control',
  ),
  'hidden-cards-page.json': (
    parse: HiddenCardsPage.fromJson,
    encode: (o) => (o as HiddenCardsPage).toJson(),
    schema: 'hidden-cards-page',
  ),
  'card-progress.json': (
    parse: CardProgress.fromJson,
    encode: (o) => (o as CardProgress).toJson(),
    schema: 'card-progress',
  ),
  'deck-progress.json': (
    parse: DeckProgress.fromJson,
    encode: (o) => (o as DeckProgress).toJson(),
    schema: 'deck-progress',
  ),
  'deck-progress-receipt.json': (
    parse: DeckProgressReceipt.fromJson,
    encode: (o) => (o as DeckProgressReceipt).toJson(),
    schema: 'deck-progress-receipt',
  ),
  'study-list.json': (parse: StudyList.fromJson, encode: (o) => (o as StudyList).toJson(), schema: 'study-list'),
  'study-deck-command.json': (
    parse: StudyDeckCommand.fromJson,
    encode: (o) => (o as StudyDeckCommand).toJson(),
    schema: 'study-deck-command',
  ),
  'study-deck-control.json': (
    parse: StudyDeckControl.fromJson,
    encode: (o) => (o as StudyDeckControl).toJson(),
    schema: 'study-deck-control',
  ),
  'password-verification-request.json': (
    parse: PasswordVerificationRequest.fromJson,
    encode: (o) => (o as PasswordVerificationRequest).toJson(),
    schema: 'password-verification-request',
  ),
  'password-email-request.json': (
    parse: PasswordEmailRequest.fromJson,
    encode: (o) => (o as PasswordEmailRequest).toJson(),
    schema: 'password-email-request',
  ),
  'password-challenge-request.json': (
    parse: PasswordChallengeRequest.fromJson,
    encode: (o) => (o as PasswordChallengeRequest).toJson(),
    schema: 'password-challenge-request',
  ),
  'password-reset-request.json': (
    parse: PasswordResetRequest.fromJson,
    encode: (o) => (o as PasswordResetRequest).toJson(),
    schema: 'password-reset-request',
  ),
  'password-change-request.json': (
    parse: PasswordChangeRequest.fromJson,
    encode: (o) => (o as PasswordChangeRequest).toJson(),
    schema: 'password-change-request',
  ),
  'password-request-accepted.json': (
    parse: PasswordRequestAccepted.fromJson,
    encode: (o) => (o as PasswordRequestAccepted).toJson(),
    schema: 'password-request-accepted',
  ),
  'access-summary.json': (
    parse: AccessSummary.fromJson,
    encode: (o) => (o as AccessSummary).toJson(),
    schema: 'access-summary',
  ),
  'access-page.json': (parse: AccessPage.fromJson, encode: (o) => (o as AccessPage).toJson(), schema: 'access-page'),
  'password-status.json': (
    parse: PasswordStatus.fromJson,
    encode: (o) => (o as PasswordStatus).toJson(),
    schema: 'password-status',
  ),
  'diagnostic-report.json': (
    parse: DiagnosticReport.fromJson,
    encode: (o) => (o as DiagnosticReport).toJson(),
    schema: 'diagnostic-report',
  ),
  'diagnostic-receipt.json': (
    parse: DiagnosticReceipt.fromJson,
    encode: (o) => (o as DiagnosticReceipt).toJson(),
    schema: 'diagnostic-receipt',
  ),
  'content-apkg-import.json': (
    parse: ContentApkgImport.fromJson,
    encode: (o) => (o as ContentApkgImport).toJson(),
    schema: 'content-apkg-import',
  ),
  'deck-cards-add.json': (
    parse: DeckCardsAdd.fromJson,
    encode: (o) => (o as DeckCardsAdd).toJson(),
    schema: 'deck-cards-add',
  ),
  'deck-cards-added.json': (
    parse: DeckCardsAdded.fromJson,
    encode: (o) => (o as DeckCardsAdded).toJson(),
    schema: 'deck-cards-added',
  ),
  'content-import.json': (
    parse: ContentImport.fromJson,
    encode: (o) => (o as ContentImport).toJson(),
    schema: 'content-import',
  ),
  'content-provenance.json': (
    parse: ContentProvenance.fromJson,
    encode: (o) => (o as ContentProvenance).toJson(),
    schema: 'content-provenance',
  ),
  'content-metadata.json': (
    parse: ContentMetadata.fromJson,
    encode: (o) => (o as ContentMetadata).toJson(),
    schema: 'content-metadata',
  ),
  'card-save.json': (parse: CardSave.fromJson, encode: (o) => (o as CardSave).toJson(), schema: 'card-save'),
  'publication-command.json': (
    parse: PublicationCommand.fromJson,
    encode: (o) => (o as PublicationCommand).toJson(),
    schema: 'publication-command',
  ),
  'deck-edit.json': (parse: DeckEdit.fromJson, encode: (o) => (o as DeckEdit).toJson(), schema: 'deck-edit'),
  'report-create.json': (
    parse: ReportCreate.fromJson,
    encode: (o) => (o as ReportCreate).toJson(),
    schema: 'report-create',
  ),
  'content-report.json': (
    parse: ContentReport.fromJson,
    encode: (o) => (o as ContentReport).toJson(),
    schema: 'content-report',
  ),
  'card-revision.json': (
    parse: CardRevision.fromJson,
    encode: (o) => (o as CardRevision).toJson(),
    schema: 'card-revision',
  ),
  'starter-deck.json': (
    parse: StarterDeck.fromJson,
    encode: (o) => (o as StarterDeck).toJson(),
    schema: 'starter-deck',
  ),
  'starter-install.json': (
    parse: StarterInstall.fromJson,
    encode: (o) => (o as StarterInstall).toJson(),
    schema: 'starter-install',
  ),

  'favorite-command.json': (
    parse: FavoriteCommand.fromJson,
    encode: (o) => (o as FavoriteCommand).toJson(),
    schema: 'favorite-command',
  ),
  'favorite-state.json': (
    parse: FavoriteState.fromJson,
    encode: (o) => (o as FavoriteState).toJson(),
    schema: 'favorite-state',
  ),
  'library-query.json': (
    parse: LibraryQuery.fromJson,
    encode: (o) => (o as LibraryQuery).toJson(),
    schema: 'library-query',
  ),
  'library-entry.json': (
    parse: LibraryEntry.fromJson,
    encode: (o) => (o as LibraryEntry).toJson(),
    schema: 'library-entry',
  ),
  'library-page.json': (
    parse: LibraryPage.fromJson,
    encode: (o) => (o as LibraryPage).toJson(),
    schema: 'library-page',
  ),
  'review-history-entry.json': (
    parse: ReviewHistoryEntry.fromJson,
    encode: (o) => (o as ReviewHistoryEntry).toJson(),
    schema: 'review-history-entry',
  ),
  'review-history-page.json': (
    parse: ReviewHistoryPage.fromJson,
    encode: (o) => (o as ReviewHistoryPage).toJson(),
    schema: 'review-history-page',
  ),
  'feedback-receipt.json': (
    parse: FeedbackReceipt.fromJson,
    encode: (o) => (o as FeedbackReceipt).toJson(),
    schema: 'feedback-receipt',
  ),
  'privacy-policy.json': (
    parse: PrivacyPolicy.fromJson,
    encode: (o) => (o as PrivacyPolicy).toJson(),
    schema: 'privacy-policy',
  ),
  'privacy-record.json': (
    parse: PrivacyRecord.fromJson,
    encode: (o) => (o as PrivacyRecord).toJson(),
    schema: 'privacy-record',
  ),
  'privacy-state.json': (
    parse: PrivacyState.fromJson,
    encode: (o) => (o as PrivacyState).toJson(),
    schema: 'privacy-state',
  ),
  'privacy-update.json': (
    parse: PrivacyUpdate.fromJson,
    encode: (o) => (o as PrivacyUpdate).toJson(),
    schema: 'privacy-update',
  ),
  'login-request.json': (parse: null, encode: (o) => (o as LoginRequest).toJson(), schema: 'login-request'),
  'register-request.json': (parse: null, encode: (o) => (o as RegisterRequest).toJson(), schema: 'register-request'),
  'explain-reconcile-request.json': (
    parse: ExplainReconcileRequest.fromJson,
    encode: (o) => (o as ExplainReconcileRequest).toJson(),
    schema: 'explain-reconcile-request',
  ),
  'explain-accounting.json': (
    parse: ExplainAccounting.fromJson,
    encode: (o) => (o as ExplainAccounting).toJson(),
    schema: 'explain-accounting',
  ),
  'explain-operation.json': (
    parse: ExplainOperation.fromJson,
    encode: (o) => (o as ExplainOperation).toJson(),
    schema: 'explain-operation',
  ),
  'explain-request.json': (
    parse: ExplainRequest.fromJson,
    encode: (o) => (o as ExplainRequest).toJson(),
    schema: 'explain-request',
  ),
  'tts-submission.json': (
    parse: TtsSubmission.fromJson,
    encode: (o) => (o as TtsSubmission).toJson(),
    schema: 'tts-submission',
  ),
  'tts-submission-item.json': (
    parse: TtsSubmissionItem.fromJson,
    encode: (o) => (o as TtsSubmissionItem).toJson(),
    schema: 'tts-submission-item',
  ),
  'tts-attachment-receipt.json': (
    parse: TtsAttachmentReceipt.fromJson,
    encode: (o) => (o as TtsAttachmentReceipt).toJson(),
    schema: 'tts-attachment-receipt',
  ),
  'membership-summary.json': (
    parse: MembershipSummary.fromJson,
    encode: (o) => (o as MembershipSummary).toJson(),
    schema: 'membership-summary',
  ),
  'workspace-export.json': (
    parse: WorkspaceExport.fromJson,
    encode: (o) => (o as WorkspaceExport).toJson(),
    schema: 'workspace-export',
  ),
  'export-asset.json': (
    parse: ExportAsset.fromJson,
    encode: (o) => (o as ExportAsset).toJson(),
    schema: 'export-asset',
  ),
  'personal-account-export.json': (
    parse: PersonalAccountExport.fromJson,
    encode: (o) => (o as PersonalAccountExport).toJson(),
    schema: 'personal-account-export',
  ),
  'personal-workspace-export.json': (
    parse: PersonalWorkspaceExport.fromJson,
    encode: (o) => (o as PersonalWorkspaceExport).toJson(),
    schema: 'personal-workspace-export',
  ),
  'transfer-ownership-request.json': (
    parse: TransferOwnershipRequest.fromJson,
    encode: (o) => (o as TransferOwnershipRequest).toJson(),
    schema: 'transfer-ownership-request',
  ),
  'close-account-request.json': (
    parse: CloseAccountRequest.fromJson,
    encode: (o) => (o as CloseAccountRequest).toJson(),
    schema: 'close-account-request',
  ),
  'workspace-confirmation.json': (
    parse: WorkspaceConfirmation.fromJson,
    encode: (o) => (o as WorkspaceConfirmation).toJson(),
    schema: 'workspace-confirmation',
  ),
  'session-response.json': (
    parse: SessionResponse.fromJson,
    encode: (o) => (o as SessionResponse).toJson(),
    schema: 'session-response',
  ),
  'session-refresh-request.json': (
    parse: SessionRefreshRequest.fromJson,
    encode: (o) => (o as SessionRefreshRequest).toJson(),
    schema: 'session-refresh-request',
  ),
  'session-info.json': (
    parse: SessionInfo.fromJson,
    encode: (o) => (o as SessionInfo).toJson(),
    schema: 'session-info',
  ),
  'feed-query.json': (parse: FeedQuery.fromJson, encode: (o) => (o as FeedQuery).toJson(), schema: 'feed-query'),
  'feed-query-legacy.json': (parse: FeedQuery.fromJson, encode: (o) => (o as FeedQuery).toJson(), schema: 'feed-query'),
  'account-profile.json': (
    parse: AccountProfile.fromJson,
    encode: (o) => (o as AccountProfile).toJson(),
    schema: 'account-profile',
  ),
  'account-session-response.json': (
    parse: AccountSessionResponse.fromJson,
    encode: (o) => (o as AccountSessionResponse).toJson(),
    schema: 'account-session-response',
  ),
  'workspace-session-request.json': (
    parse: WorkspaceSessionRequest.fromJson,
    encode: (o) => (o as WorkspaceSessionRequest).toJson(),
    schema: 'workspace-session-request',
  ),
  'account-export.json': (
    parse: AccountExport.fromJson,
    encode: (o) => (o as AccountExport).toJson(),
    schema: 'account-export',
  ),
  'card-draft.json': (parse: CardDraft.fromJson, encode: (o) => (o as CardDraft).toJson(), schema: 'card-draft'),
  'revision-precondition.json': (
    parse: RevisionPrecondition.fromJson,
    encode: (o) => (o as RevisionPrecondition).toJson(),
    schema: 'revision-precondition',
  ),
  'linked-identity.json': (
    parse: LinkedIdentity.fromJson,
    encode: (o) => (o as LinkedIdentity).toJson(),
    schema: 'linked-identity',
  ),
  'server-info-oidc.json': (
    parse: ServerInfo.fromJson,
    encode: (o) => (o as ServerInfo).toJson(),
    schema: 'server-info',
  ),
  'oidc-start-request.json': (
    parse: OidcStartRequest.fromJson,
    encode: (o) => (o as OidcStartRequest).toJson(),
    schema: 'oidc-start-request',
  ),
  'oidc-start-response.json': (
    parse: OidcStartResponse.fromJson,
    encode: (o) => (o as OidcStartResponse).toJson(),
    schema: 'oidc-start-response',
  ),
  'oidc-complete-request.json': (
    parse: OidcCompleteRequest.fromJson,
    encode: (o) => (o as OidcCompleteRequest).toJson(),
    schema: 'oidc-complete-request',
  ),
  'oidc-exchange-request.json': (
    parse: OidcExchangeRequest.fromJson,
    encode: (o) => (o as OidcExchangeRequest).toJson(),
    schema: 'oidc-exchange-request',
  ),

  'api-error.json': (parse: ApiError.fromJson, encode: (o) => (o as ApiError).toJson(), schema: 'api-error'),
  'auth-response.json': (
    parse: AuthResponse.fromJson,
    encode: (o) => (o as AuthResponse).toJson(),
    schema: 'auth-response',
  ),
  'bgm-track.json': (parse: BgmTrack.fromJson, encode: (o) => (o as BgmTrack).toJson(), schema: 'bgm-track'),
  'card.json': (parse: LearnCard.fromJson, encode: (o) => (o as LearnCard).toJson(), schema: 'card'),
  'card-explanation.json': (
    parse: CardExplanation.fromJson,
    encode: (o) => (o as CardExplanation).toJson(),
    schema: 'card-explanation',
  ),
  'card-rich.json': (parse: LearnCard.fromJson, encode: (o) => (o as LearnCard).toJson(), schema: 'card'),
  'deck.json': (parse: Deck.fromJson, encode: (o) => (o as Deck).toJson(), schema: 'deck'),
  'deck-import-request.json': (
    parse: DeckImportRequest.fromJson,
    encode: (o) => (o as DeckImportRequest).toJson(),
    schema: 'deck-import-request',
  ),
  'apkg-import-request.json': (
    parse: ApkgImportRequest.fromJson,
    encode: (o) => (o as ApkgImportRequest).toJson(),
    schema: 'apkg-import-request',
  ),
  'portable-deck-pack.json': (
    parse: PortableDeckPack.fromJson,
    encode: (o) => (o as PortableDeckPack).toJson(),
    schema: 'portable-deck-pack',
  ),
  'portable-media.json': (
    parse: PortableMedia.fromJson,
    encode: (o) => (o as PortableMedia).toJson(),
    schema: 'portable-media',
  ),
  'portable-import-request.json': (
    parse: PortableImportRequest.fromJson,
    encode: (o) => (o as PortableImportRequest).toJson(),
    schema: 'portable-import-request',
  ),
  'deck-pack-community.json': (parse: DeckPack.fromJson, encode: (o) => (o as DeckPack).toJson(), schema: 'deck-pack'),
  'deck-pack.json': (parse: DeckPack.fromJson, encode: (o) => (o as DeckPack).toJson(), schema: 'deck-pack'),
  'feedback-ack.json': (
    parse: FeedbackAck.fromJson,
    encode: (o) => (o as FeedbackAck).toJson(),
    schema: 'feedback-ack',
  ),
  'feedback-batch.json': (
    parse: FeedbackBatch.fromJson,
    encode: (o) => (o as FeedbackBatch).toJson(),
    schema: 'feedback-batch',
  ),
  'feed-page.json': (parse: FeedPage.fromJson, encode: (o) => (o as FeedPage).toJson(), schema: 'feed-page'),
  'learning-stats.json': (
    parse: LearningStats.fromJson,
    encode: (o) => (o as LearningStats).toJson(),
    schema: 'learning-stats',
  ),
  'learning-activity.json': (
    parse: LearningActivity.fromJson,
    encode: (o) => (o as LearningActivity).toJson(),
    schema: 'learning-activity',
  ),
  'learning-activity-query.json': (
    parse: LearningActivityQuery.fromJson,
    encode: (o) => (o as LearningActivityQuery).toJson(),
    schema: 'learning-activity-query',
  ),
  'prefetch-manifest.json': (
    parse: PrefetchManifest.fromJson,
    encode: (o) => (o as PrefetchManifest).toJson(),
    schema: 'prefetch-manifest',
  ),
  'server-info.json': (parse: ServerInfo.fromJson, encode: (o) => (o as ServerInfo).toJson(), schema: 'server-info'),
};

Object? _normalize(JsonMap m) => jsonDecode(jsonEncode(m));

void main() {
  test('retention command preserves absent, null and numeric value', () {
    for (final input in <JsonMap>[
      {'expected_revision': 3},
      {'expected_revision': 3, 'desired_retention': null},
      {'expected_revision': 3, 'desired_retention': 0.85},
      {'expected_revision': 3, 'new_cards_per_day': null},
      {'expected_revision': 3, 'new_cards_per_day': 20, 'utc_offset_minutes': -300},
    ]) {
      expect(RetentionCommand.fromJson(input).toJson(), input);
    }
  });

  test('library and history controls preserve absent and present identity', () {
    for (final present in [false, true]) {
      final library = loadFixture('library-entry.json');
      final history = loadFixture('review-history-entry.json');
      if (present) {
        library['control'] = loadFixture('learner-card-control.json');
        history['control'] = loadFixture('learner-card-control.json');
      }
      expect(LibraryEntry.fromJson(library).toJson(), library);
      expect(ReviewHistoryEntry.fromJson(history).toJson(), history);
    }
  });

  test('lifecycle extensions preserve missing null and explicit defaults', () {
    final deck = loadFixture('deck.json')..remove('revision');
    for (final value in [null, 0, 1, 7]) {
      final input = {...deck, 'revision': value};
      final decoded = Deck.fromJson(input);
      expect(decoded.revision, value);
      expect(_normalize(decoded.toJson()), value == null ? deck : input);
    }
    expect(Deck.fromJson(deck).revision, isNull);
    expect(_normalize(Deck.fromJson(deck).toJson()), deck);
    final server = loadFixture('server-info.json')..remove('content_lifecycle');
    for (final value in [null, false, true]) {
      final input = {...server, 'content_lifecycle': value};
      final decoded = ServerInfo.fromJson(input);
      expect(decoded.contentLifecycle, value);
      expect(_normalize(decoded.toJson()), value == null ? server : input);
    }
    expect(ServerInfo.fromJson(server).contentLifecycle, isNull);
    expect(_normalize(ServerInfo.fromJson(server).toJson()), server);
  });

  test('card reporting metadata keeps legacy cards unchanged and requires an explicit capability', () {
    final page = loadFixture('mixed-feed-page.json');
    final item = asJsonMap((page['items'] as List).first);
    final legacy = {...item}..remove('community_report_target');
    final target = FeedItem.fromJson(item).communityReportTarget!;
    expect(target.cardId, 'card-1');
    expect(frozen.FeedItem.fromJson(item).toJson(), frozen.FeedItem.fromJson(legacy).toJson());

    final card = {
      ...asJsonMap(legacy['card']),
      'attributes': {'community_report_target': target.toJson()},
    };
    final spoofed = FeedItem.fromJson({...legacy, 'card': card});
    expect(spoofed.communityReportTarget, isNull);
    expect(spoofed.card.attributes['community_report_target'], target.toJson());

    final old = loadFixture('server-info.json')
      ..['protocol_version'] = '2.27.0'
      ..remove('community_card_reports');
    expect(ServerInfo.fromJson(old).communityCardReports, isNull);
    expect(ServerInfo.fromJson(old).toJson(), old);
    expect(ServerInfo.fromJson(loadFixture('server-info.json')).communityCardReports, isFalse);
    expect(ServerInfo.fromJson(loadFixture('server-info-oidc.json')).communityCardReports, isTrue);
    expect(ServerInfo.fromJson(loadFixture('server-info-oidc.json')).features, contains('server-pronunciation-v1'));
    expect(
      ServerInfo.fromJson(loadFixture('server-info-oidc.json')).features,
      contains('server-pronunciation-config-v1:${'a' * 64}'),
    );
    expect(ServerInfo.fromJson(old).features, isNot(contains('server-pronunciation-v1')));
  });

  test('every frozen 2.13 fixture retains its canonical JSON through current codecs', () {
    final frozen = Directory('compatibility/history/2.13.0/protocol/fixtures');
    final files = frozen.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();
    expect(files, isNotEmpty);
    for (final f in files) {
      final name = f.uri.pathSegments.last;
      final codec = _codecs[name]!;
      final raw = asJsonMap(jsonDecode(f.readAsStringSync()));
      final model = codec.parse?.call(raw) ?? _requestEncoders[name]!(raw);
      expect(_normalize(codec.encode(model)), raw, reason: name);
    }
  });

  test('P3.2 optional receipts preserve frozen 2.14 ACK identity', () {
    final raw = asJsonMap(
      jsonDecode(File('compatibility/history/2.14.0/protocol/fixtures/feedback-ack.json').readAsStringSync()),
    );
    expect(FeedbackAck.fromJson(raw).toJson(), raw);
    expect(FeedbackAck.fromJson(raw).receipts, isNull);
  });
  test('TTS receipt unknown enums and optional facts remain compatible', () {
    final receipt = TtsAttachmentReceipt.fromJson({
      'item_id': 'i',
      'card_id': 'c',
      'expected_revision': 1,
      'disposition': 'future',
      'future': true,
    });
    expect(receipt.disposition, TtsDisposition.unknown);
    expect(receipt.toJson().containsKey('resulting_revision'), isFalse);
    expect(receipt.toJson().containsKey('asset_id'), isFalse);
    expect(receipt.toJson().containsKey('error_code'), isFalse);
    final submission = TtsSubmission.fromJson(loadFixture('tts-submission.json'));
    final failed = submission.items[1].receipt!;
    expect(failed.disposition, TtsDisposition.failed);
    expect(failed.errorCode, TtsReceiptErrorCode.storageQuotaExceeded);
    final future = TtsAttachmentReceipt.fromJson({...failed.toJson(), 'error_code': 'future'});
    expect(future.errorCode, TtsReceiptErrorCode.unknown);
    final pending = TtsSubmissionItem.fromJson({
      'item_id': 'i',
      'card_id': 'c',
      'expected_revision': 1,
      'future': true,
    });
    expect(pending.receipt, isNull);
    expect(pending.toJson().containsKey('receipt'), isFalse);
    expect(() => TtsSubmission.fromJson({'request_id': 'r', 'complete': false}), throwsA(isA<ProtocolException>()));
  });
  final dir = Directory(fixturesDir);

  test('fixtures directory exists', () {
    expect(dir.existsSync(), isTrue, reason: 'expected protocol fixtures at ${dir.absolute.path}');
  });

  final files = dir.existsSync()
      ? (dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];

  test('every fixture has a Dart codec (add one when the server adds a fixture)', () {
    expect(files, isNotEmpty);
    expect(
      _codecs.keys.toSet(),
      equals(files.map((f) => f.uri.pathSegments.last).toSet()),
      reason: 'stale codec or missing fixture',
    );
    expect(
      _requestEncoders.keys.toSet(),
      equals(_codecs.entries.where((e) => e.value.parse == null).map((e) => e.key).toSet()),
    );
    for (final f in files) {
      final name = f.uri.pathSegments.last;
      expect(_codecs.containsKey(name), isTrue, reason: 'no Dart codec registered for fixture $name');
    }
  });

  group('fixture parse + JSON round-trip', () {
    for (final f in files) {
      final name = f.uri.pathSegments.last;
      final codec = _codecs[name];
      if (codec == null) {
        continue;
      }
      test(name, () {
        final raw = asJsonMap(jsonDecode(f.readAsStringSync()));
        final model = codec.parse?.call(raw) ?? _requestEncoders[name]!(raw);
        final encoded = _normalize(codec.encode(model));
        // toJson 必须与服务端输出逐字段一致（含省略 null / 空数组的规则）
        expect(encoded, equals(raw));
        // 再解析一遍仍然相同
        if (codec.parse != null) {
          final again = _normalize(codec.encode(codec.parse!(asJsonMap(encoded))));
          expect(again, equals(raw));
        }
      });
    }
  });

  group('community projection boundaries', () {
    test('access to community previews requires an explicit capability and permits account opt-out', () {
      final defaults = AccountFeedPreferences.fromJson({});
      expect(defaults.onlyOwnKnowledge, isFalse);
      expect(FeedQuery.fromJson({}).includeCommunity, isNull);
      expect(FeedQuery.fromJson({'include_community': false}).includeCommunity, isFalse);
      expect(() => AccountFeedPreferenceUpdate.fromJson({}), throwsA(isA<ProtocolException>()));
      final page = MixedFeedPage.fromJson(loadFixture('mixed-feed-page.json'));
      expect(page.items.first, isA<MixedLearningItem>());
      expect(page.items.last, isA<MixedCommunityPreview>());
      expect(() => FeedPage.fromJson(loadFixture('mixed-feed-page.json')), throwsA(isA<ProtocolException>()));
      expect(() => MixedFeedPage.fromJson(loadFixture('feed-page.json')), throwsA(isA<ProtocolException>()));
    });

    test('community response codecs accept additive fields', () {
      for (final name in [
        'public-deck-snapshot.json',
        'public-deck-detail.json',
        'public-catalog-page.json',
        'community-proposal-receipt.json',
        'community-proposal-preview.json',
        'community-fork-receipt.json',
        'account-feed-preferences.json',
        'mixed-feed-page.json',
        'anonymous-community-feed.json',
        'community-author-profile.json',
        'published-deck.json',
        'community-subscriptions-page.json',
        'community-hidden-decks-page.json',
        'community-blocked-authors-page.json',
      ]) {
        final raw = loadFixture(name);
        final codec = _codecs[name]!;
        expect(_normalize(codec.encode(codec.parse!({...raw, 'future_field': true}))), raw, reason: name);
      }
    });

    test('legacy catalog and proposal payloads omit search fields', () {
      final query = loadFixture('public-catalog-query.json')..remove('q');
      expect(PublicCatalogQuery.fromJson(query).toJson(), query);

      final page = loadFixture('public-catalog-page.json');
      asJsonMap((page['items'] as List).first).remove('search_match');
      final decoded = PublicCatalogPage.fromJson(page);
      expect(decoded.items.single.searchMatch, isNull);
      expect(decoded.toJson(), page);

      final proposal = loadFixture('community-proposal-request.json');
      final card = asJsonMap((proposal['cards'] as List).first)..remove('public_tags');
      expect(CommunityProposalRequest.fromJson(proposal).toJson(), proposal);
      card['public_tags'] = ['cmd:find'];
      expect(CommunityProposalRequest.fromJson(proposal).toJson(), proposal);
      expect(() => CommunitySourceCard.fromJson({...card, 'public_tags': null}), throwsA(isA<ProtocolException>()));
    });

    test('2.23 ignores additive response fields and an unknown preset', () {
      final future = loadFixture('community-proposal-preview.json');
      future['extra'] = true;
      asJsonMap(future['target'])['extra'] = true;
      final snapshot = asJsonMap(future['snapshot']);
      snapshot['bgm_preset_id'] = 'bgm_future';
      snapshot['tenant_id'] = 'private';
      final decoded = CommunityProposalPreview.fromJson(future);
      expect(decoded.snapshot.bgmPresetId, isNull);
      final expected = loadFixture('community-proposal-preview.json');
      asJsonMap(expected['snapshot']).remove('bgm_preset_id');
      expect(decoded.toJson(), expected);
      final block = PublicBlock.fromJson({
        'type': 'text',
        'text': 'x',
        'attributes': {'private': true},
      });
      expect(block.toJson(), {'type': 'text', 'text': 'x'});
      final request = loadFixture('community-proposal-request.json');
      expect(
        () => CommunityProposalRequest.fromJson({...request, 'bgm_preset_id': 'bgm_future'}),
        throwsA(isA<ProtocolException>()),
      );
    });

    test('account lists provide identifiers for undo and profiles support first use', () {
      final hidden = CommunityHiddenDecksPage.fromJson(loadFixture('community-hidden-decks-page.json'));
      final blocked = CommunityBlockedAuthorsPage.fromJson(loadFixture('community-blocked-authors-page.json'));
      expect(CommunityHide(publicDeckId: hidden.publicDeckIds.single, hidden: false).toJson(), {
        ...loadFixture('community-hide.json'),
        'hidden': false,
      });
      expect(CommunityBlock(publicAuthorId: blocked.publicAuthorIds.single, blocked: false).toJson(), {
        ...loadFixture('community-block.json'),
        'blocked': false,
      });
      expect(CommunityAuthorProfile.fromJson({'future': true}).author, isNull);
      expect(
        () => CommunityAuthorProfileUpdate.fromJson({'pseudonym': 'name', 'user_id': 'other'}),
        throwsA(isA<ProtocolException>()),
      );
      final page = CommunitySubscriptionsPage.fromJson(loadFixture('community-subscriptions-page.json'));
      expect(page.items.single.hasNewVersion, isTrue);
    });

    test('only public blocks and null preview receipts are accepted', () {
      for (final block in [
        {'type': 'link', 'url': 'private'},
        {'type': 'image', 'asset': {}},
        {
          'type': 'list',
          'items': ['text'],
          'ordered': null,
        },
        {'type': 'math', 'latex': 'x', 'display': null},
        {
          'type': 'table',
          'rows': [
            [4],
          ],
        },
      ]) {
        expect(() => PublicBlock.fromJson(block), throwsA(isA<ProtocolException>()));
      }
      final raw = AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.single.toJson();
      expect(() => CommunityPreview.fromJson({...raw, 'delivery_id': 'private'}), throwsA(isA<ProtocolException>()));
      expect(() => CommunityPreview.fromJson(Map.of(raw)..remove('delivery_id')), throwsA(isA<ProtocolException>()));
      expect(CommunityPreview.fromJson({...raw, 'card_id': 'private'}).toJson(), raw);
      final approval = loadFixture('community-approval.json');
      expect(() => CommunityApproval.fromJson({...approval, 'snapshot': {}}), throwsA(isA<ProtocolException>()));
      expect(() => CommunityApproval.fromJson({...approval, 'license': 'CC0'}), throwsA(isA<ProtocolException>()));
      expect(
        () => CommunityApproval.fromJson({...approval, 'snapshot_digest': 'bad'}),
        throwsA(isA<ProtocolException>()),
      );
      expect(PublicationTarget.fromJson({'action': 'publish'}).toJson(), {'action': 'publish'});
    });
  });

  group('schema top-level keys', () {
    for (final f in files) {
      final name = f.uri.pathSegments.last;
      final codec = _codecs[name];
      if (codec == null) {
        continue;
      }
      test('$name matches ${codec.schema}.schema.json', () {
        final schemaFile = File('protocol/schemas/${codec.schema}.schema.json');
        expect(schemaFile.existsSync(), isTrue, reason: 'missing schema ${schemaFile.path}');
        final schema = asJsonMap(jsonDecode(schemaFile.readAsStringSync()));
        final props = asJsonMap(schema['properties']).keys.toSet();
        final required = (schema['required'] as List? ?? const []).cast<String>().toSet();
        final encoded = asJsonMap(
          _normalize(
            codec.encode((codec.parse?.call(loadFixture(name)) ?? _requestEncoders[name]!(loadFixture(name)))),
          ),
        );
        expect(
          encoded.keys.toSet().containsAll(required),
          isTrue,
          reason: 'Dart toJson is missing required keys ${required.difference(encoded.keys.toSet())}',
        );
        expect(
          props.containsAll(encoded.keys),
          isTrue,
          reason: 'Dart toJson emits keys unknown to schema: ${encoded.keys.toSet().difference(props)}',
        );
      });
    }
  });

  test('delivery fields preserve legacy defaults and unknown modes', () {
    final wire = loadFixture('feed-page.json');
    final future = FeedPage.fromJson({...wire, 'mode': 'future-mode', 'future': true});
    expect(future.toJson()['mode'], 'future-mode');
    final legacy = Map<String, dynamic>.from(wire)
      ..remove('mode')
      ..remove('policy_version');
    final page = FeedPage.fromJson(legacy);
    expect(page.mode, isNull);
    expect(page.policyVersion, isNull);
    final feedback = Map<String, dynamic>.from((loadFixture('feedback-batch.json')['events'] as List).first as Map);
    expect(ImplicitFeedback.fromJson(feedback).deliveryId, isNull);
    feedback['delivery_id'] = future.items.first.deliveryId;
    expect(ImplicitFeedback.fromJson(feedback).toJson()['delivery_id'], future.items.first.deliveryId);
  });

  group('semantic checks on fixtures', () {
    test('card.json carries karaoke timestamps, blocks and default ducking', () {
      final card = LearnCard.fromJson(loadFixture('card.json'));
      expect(card.template, 'term');
      expect(card.attributes, isEmpty);
      expect(card.front.subtitle, '/ˌserənˈdɪpəti/');
      expect(card.front.primaryText, 'Finding something good without looking for it.');
      expect(card.back.primaryText, 'It was pure serendipity that we met.');
      expect(card.tts, isNotNull);
      final words = card.tts!.words;
      expect(words, isNotEmpty);
      for (var i = 1; i < words.length; i++) {
        expect(words[i].startMs, greaterThanOrEqualTo(words[i - 1].endMs));
      }
      expect(words.last.endMs, lessThanOrEqualTo(card.tts!.durationMs));
      expect(card.ducking.attackMs, lessThanOrEqualTo(150));
      expect(card.ducking.duckRatio, inInclusiveRange(0.2, 0.3));
      expect(card.bgm!.policy, BgmPolicy.continue_);
      expect(card.cacheKey, '${card.id}@${card.revision}');
      expect(card.assets.map((a) => a.sha256).toSet().length, card.assets.length);
    });

    test('card-rich.json exercises all ContentBlock variants and attributes', () {
      final card = LearnCard.fromJson(loadFixture('card-rich.json'));
      expect(card.template, 'formula');
      expect(card.attributes['field'], 'physics');
      expect(card.attributes['year'], 1905);
      expect(card.tts, isNull);
      expect(card.bgm, isNull);
      expect(card.front.blocks.single, isA<MathBlock>());
      expect((card.front.blocks.single as MathBlock).latex, 'E = mc^2');
      expect(card.back.blocks.map((b) => b.type), ['text', 'list', 'table', 'code', 'image', 'quote', 'link']);
      expect(card.back.firstCodeBlock!.highlightLines, [2]);
      expect(card.assets, hasLength(1));
      expect(card.assets.single.mime, 'image/png');
    });

    test('feed-page.json slots and prefetch manifest are consistent', () {
      final page = FeedPage.fromJson(loadFixture('feed-page.json'));
      expect(page.items.map((i) => i.slot), orderedEquals([0, 1]));
      expect(page.items[0].reason, FeedReason.new_);
      expect(page.items[1].reason, FeedReason.due);
      expect(page.items[1].retrievability, isNotNull);
      expect(page.prefetch.windowBefore, 3);
      expect(page.prefetch.windowAfter, 5);
      final priorities = page.prefetch.entries.map((e) => e.priority).toList();
      expect(priorities, orderedEquals([...priorities]..sort()));
    });

    test('feedback-batch.json events parse with directions', () {
      final batch = FeedbackBatch.fromJson(loadFixture('feedback-batch.json'));
      expect(batch.events, hasLength(2));
      expect(batch.events.first.swipeDirection, SwipeDirection.next);
      expect(batch.events.first.loopCount, 2);
      expect(batch.events.map((event) => event.recallFailed), [false, true]);
      expect(batch.events.first.shownAt, DateTime.utc(2026, 9, 21, 16, 13, 30));
    });

    test('OIDC capabilities default absent lists and preserve configured providers', () {
      final legacy = loadFixture('server-info.json')..remove('oidc_providers');
      legacy.remove('opaque_sessions');
      expect(ServerInfo.fromJson(legacy).opaqueSessions, isFalse);
      expect(
        ServerInfo.fromJson({...legacy, 'opaque_sessions': true, 'future_field': 'ignored'}).opaqueSessions,
        isTrue,
      );
      expect(ServerInfo.fromJson(legacy).oidcProviders, isEmpty);
      final info = ServerInfo.fromJson(loadFixture('server-info-oidc.json'));
      expect(info.mode, DeploymentMode.multiTenant);
      expect(info.oidcProviders.map((p) => p.id), ['google', 'apple']);
      expect(info.oidcProviders.every((p) => p.native), isTrue);
      final native = OidcStartResponse.fromJson({'attempt_id': 'attempt', 'expires_in': 300, 'nonce': 'nonce'});
      expect(native.launchUrl, isNull);
      expect(native.toJson(), {'attempt_id': 'attempt', 'expires_in': 300, 'nonce': 'nonce'});
    });

    test('server-info.json is protocol 2.44.0 single-user', () {
      final info = ServerInfo.fromJson(loadFixture('server-info.json'));
      expect(info.protocolVersion, '2.44.0');
      expect(info.supportsDeckLists, isTrue);
      expect(
        ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': '2.43.0'}).supportsDeckLists,
        isFalse,
      );
      expect(info.supportsReviewPortions, isTrue);
      expect(
        ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': '2.42.0'}).supportsReviewPortions,
        isFalse,
      );
      expect(info.sendsPasswordEmail, isFalse);
      expect(info.supportsStudyInsights, isTrue);
      expect(info.supportsStudyList, isTrue);
      expect(info.protocolMajor, 2);
      expect(info.mode, DeploymentMode.singleUser);
      expect(info.requiresLogin, isFalse);
    });

    test('learning-stats.json, card-explanation.json and deck-pack.json parse semantic fields', () {
      final stats = LearningStats.fromJson(loadFixture('learning-stats.json'));
      expect(stats.totalCards, 18);
      expect(stats.seenCards, 12);
      expect(stats.dueCards, 3);
      expect(stats.starredCards, 4);
      expect(stats.averageRetrievability, closeTo(0.88, 1e-5));
      expect(stats.totalExposures, 42);

      final explanation = CardExplanation.fromJson(loadFixture('card-explanation.json'));
      expect(explanation.cardId, '0192f3a0-0000-7000-8000-000000000001');
      expect(explanation.provider, 'builtin-heuristic');
      expect(explanation.keyPoints, hasLength(2));
      expect(explanation.followUpQuestions, hasLength(2));

      const reqEmpty = ExplainRequest();
      expect(reqEmpty.toJson(), isEmpty);
      final reqFull = ExplainRequest.fromJson(const {'question': 'how?', 'locale': 'zh-CN'});
      expect(reqFull.toJson(), {'question': 'how?', 'locale': 'zh-CN'});

      final pack = DeckPack.fromJson(loadFixture('deck-pack.json'));
      expect(pack.version, '1.0');
      expect(pack.deck.title, 'English Vocabulary Starter');
      expect(pack.cards, hasLength(1));
      expect(pack.cards.single.front.title, 'serendipity');
    });

    test('explanation receipts preserve nested accounting with present and absent usage', () {
      for (final usage in [
        <String, dynamic>{},
        {'input_tokens': 1000, 'output_tokens': 25},
      ]) {
        final accounting = <String, dynamic>{
          'requests': 1,
          'attempts': 1,
          'period': '2026-11',
          'currency': 'USD',
          'held_microcurrency': 130,
          'committed_microcurrency': 2,
          ...usage,
        };
        final operation = <String, dynamic>{
          'request_id': 'accounting-round-trip',
          'disposition': 'unresolved',
          'accounting': accounting,
        };
        expect(ExplainOperation.fromJson(operation).toJson(), equals(operation));
        final explanation = loadFixture('card-explanation.json')..['operation'] = operation;
        final encoded = CardExplanation.fromJson(explanation).toJson();
        expect(encoded, equals(explanation));
        expect(CardExplanation.fromJson(encoded).operation!.accounting!.heldMicrocurrency, 130);
      }
      final legacy = <String, dynamic>{'request_id': 'legacy', 'disposition': 'local'};
      expect(ExplainOperation.fromJson(legacy).toJson(), equals(legacy));
    });

    test('demo feed page round-trips through JSON cleanly', () {
      final demo = buildDemoFeedPage();
      final encoded = _normalize(demo.toJson());
      final parsed = FeedPage.fromJson(asJsonMap(encoded));
      expect(_normalize(parsed.toJson()), equals(encoded));
      expect(parsed.items, hasLength(4));
    });
  });

  group('forward compatibility', () {
    test('optional content revisions preserve legacy payloads and edit snapshots', () {
      final draftJson = loadFixture('card-draft.json')..remove('expected_revision');
      final draft = CardDraft.fromJson(draftJson);
      expect(draft.expectedRevision, isNull);
      expect(draft.toJson(), isNot(contains('expected_revision')));
      final card = LearnCard.fromJson(loadFixture('card.json'));
      expect(CardDraft.fromCard(card).toJson()['expected_revision'], card.revision);
      final precondition = RevisionPrecondition.fromJson({});
      expect(precondition.expectedRevision, isNull);
      expect(precondition.toJson(), isEmpty);
      final trackJson = loadFixture('bgm-track.json')..remove('revision');
      expect(BgmTrack.fromJson(trackJson).revision, 1);
      final legacyCard = loadFixture('card.json');
      ((legacyCard['bgm'] as Map<String, dynamic>)['track'] as Map<String, dynamic>).remove('revision');
      expect(LearnCard.fromJson(legacyCard).bgm!.track.revision, 1);
    });

    test('unknown fields, templates and block types are tolerated', () {
      final raw = loadFixture('card.json')
        ..['future_field'] = {'x': 1}
        ..['template'] = 'hologram';
      final frontBlocks = (raw['front'] as Map<String, dynamic>)['blocks'] as List<dynamic>;
      frontBlocks.add({'type': '3d_model', 'mesh_url': '/assets/cube.glb'});
      final card = LearnCard.fromJson(raw);
      expect(card.template, 'hologram');
      expect(card.front.blocks.last, isA<UnknownContentBlock>());
      expect(card.front.blocks.last.toJson()['mesh_url'], '/assets/cube.glb');
    });

    test('missing optional fields fall back to protocol defaults', () {
      final raw = loadFixture('card-rich.json')
        ..remove('ducking')
        ..remove('visual')
        ..remove('tags')
        ..remove('template')
        ..remove('attributes');
      final card = LearnCard.fromJson(raw);
      expect(card.template, defaultCardTemplate);
      expect(card.attributes, isEmpty);
      expect(card.ducking.attackMs, 150);
      expect(card.ducking.duckRatio, closeTo(0.25, 1e-9));
      expect(card.visual.accent, '#FE2C55');
      expect(card.tags, isEmpty);
    });

    test('RFC 3339 formatting matches chrono output', () {
      expect(formatRfc3339(DateTime.utc(2026, 9, 21, 13, 33, 20)), '2026-09-21T13:33:20Z');
      expect(formatRfc3339(DateTime.utc(2026, 9, 21, 13, 33, 20, 120)), '2026-09-21T13:33:20.120Z');
      expect(formatRfc3339(DateTime.utc(2026, 9, 21, 13, 33, 20, 0, 5)), '2026-09-21T13:33:20.000005Z');
      expect(parseRfc3339('2026-09-21T15:33:20+02:00'), DateTime.utc(2026, 9, 21, 13, 33, 20));
    });
  });
}
