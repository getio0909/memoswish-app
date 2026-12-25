// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get startupSavedCard => 'Saved card';

  @override
  String get startupPolicyUnavailable => 'Couldn’t check the current policy';

  @override
  String get privacyTitle => 'Privacy and data use';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get privacyTerms => 'Terms of service';

  @override
  String get privacyStartLearning => 'Start learning';

  @override
  String get privacyUnavailable =>
      'Cannot load the current policy. Connect and retry. No privacy choices have been submitted.';

  @override
  String get privacyLinkFailed => 'Cannot open the policy link. Check the operator address or browser and retry.';

  @override
  String get privacyUnsupported => 'This server has no privacy settings. Contact the operator for its policy.';

  @override
  String get privacyNoticeChoice => 'I have read the current privacy notice';

  @override
  String get privacyTermsChoice => 'I accept the current terms of service';

  @override
  String get privacyAge => 'Age and region';

  @override
  String get privacyRegion => 'Choose your region';

  @override
  String get privacyOtherRegion => 'Other or unknown region';

  @override
  String get privacyAdult => 'I declare that I meet the age of majority in my region';

  @override
  String get privacyUnderage => 'I am underage';

  @override
  String get privacyUnknownAge => 'Age unknown or withheld';

  @override
  String get privacyAgeHint =>
      'Age is self-declared for routing only. Unknown age, underage users and unsupported regions cannot enter hosted learning or external transfers.';

  @override
  String get privacyAgeSave => 'Save age and region';

  @override
  String get privacyRouteBlocked =>
      'These choices cannot enter hosted learning. You can use the offline demo or sign in to manage privacy, export or delete data.';

  @override
  String get registrationPolicyChanged =>
      'The policy was updated. Review and confirm the current versions to register.';

  @override
  String get privacyRegistrationClosed => 'This server isn’t open for sign-up yet. Contact the operator.';

  @override
  String get privacyTransfer =>
      'External AI may receive card content, questions and language. External speech may receive text to read. Review recipients, regions and retention in the operator policy, then choose each purpose separately. Purpose consent applies to your current workspace. Notice, terms and age records belong to your account.';

  @override
  String get privacyWithdrawal =>
      'Turn off a switch to withdraw consent. Once confirmed, the server blocks new admissions. Admitted transfers may already have started and cannot be recalled. Invalid results are withheld. Billing and cleanup evidence may remain. Historical content and backups follow the operator retention and restoration policy.';

  @override
  String get privacySaveFailed =>
      'Cannot confirm privacy state or save results. Reload the server state before choosing. Conflicts and offline state never count as consent.';

  @override
  String get privacyOldPurpose => 'Consent for an older policy. Withdraw and choose again under the current policy.';

  @override
  String get privacyRefresh => 'Reload policy and state';

  @override
  String get privacyRights => 'Manage account, export or delete data';

  @override
  String get privacyDisconnect => 'Disconnect';

  @override
  String get privacyHeuristic =>
      'These key points come from built-in rules. A teacher hasn’t reviewed them, and they may contain mistakes.';

  @override
  String get privacyHeuristicExternalFallback =>
      'If the server tried to use an external AI service first, it may have already sent data to that service.';

  @override
  String get startupUnavailable => 'Startup failed. Check the app installation and secure storage, then retry.';

  @override
  String get oldestHistory => 'Start of retained history';

  @override
  String get resumeAudio => 'Resume audio';

  @override
  String get audioInterrupted => 'Audio paused. Select Resume audio to continue.';

  @override
  String get appName => 'Memoswish';

  @override
  String get brand => 'Memoswish';

  @override
  String get slogan => 'Learn as you scroll';

  @override
  String get serverUrl => 'Server URL';

  @override
  String get serverUrlHint => 'learn.example.com (HTTPS) or 127.0.0.1:8787 (HTTP)';

  @override
  String get connect => 'Connect';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get login => 'Sign in';

  @override
  String get register => 'Register';

  @override
  String get switchToRegister => 'Create an account';

  @override
  String get switchToLogin => 'Already registered? Sign in';

  @override
  String get displayName => 'Your name';

  @override
  String get connecting => 'Connecting…';

  @override
  String get changeServer => 'Change server';

  @override
  String get loading => 'Preparing your cards…';

  @override
  String get retry => 'Retry';

  @override
  String get flip => 'Flip';

  @override
  String get favorite => 'Favorite';

  @override
  String get mute => 'Mute';

  @override
  String get replay => 'Replay';

  @override
  String get settings => 'Settings';

  @override
  String get surprise => 'Surprise';

  @override
  String get due => 'Review';

  @override
  String get reinforce => 'Reinforce';

  @override
  String get newCard => 'New';

  @override
  String get buffering => 'Loading speech…';

  @override
  String get allDecks => 'All decks';

  @override
  String get selectDeck => 'Choose a deck';

  @override
  String get surpriseBanner => 'Surprise review';

  @override
  String get offlineModeBadge => 'Offline';

  @override
  String get demoModeBadge => 'Demo mode';

  @override
  String get selectDemo => 'Preview the app offline';

  @override
  String get snapshotSaveFailed => 'Online content loaded. Could not save the offline snapshot.';

  @override
  String get emptyDecks => 'No decks';

  @override
  String get pendingFavorites => 'Favorites awaiting sync';

  @override
  String get statsLoadFailed => 'Cannot load learning statistics';

  @override
  String get starredLoadFailed => 'Couldn’t load favorites';

  @override
  String get learningStatsTitle => 'Study statistics and favorites';

  @override
  String get statsTotalCards => 'Total cards';

  @override
  String get statsSeenCards => 'Studied';

  @override
  String get statsDueCards => 'Due';

  @override
  String get statsStarredCards => 'Favorites';

  @override
  String get statsRetrievability => 'Average recall';

  @override
  String get statsExposures => 'Times shown';

  @override
  String get starredLibraryTitle => 'Favorites';

  @override
  String get emptyStarredCards => 'Double-tap a card to add it to favorites';

  @override
  String get deepExplainTitle => 'AI explanation';

  @override
  String get explainSummary => 'In a nutshell';

  @override
  String get explainKeyPoints => 'Point by point';

  @override
  String get explainAnalogy => 'Memory analogy';

  @override
  String get explainFollowUps => 'Ask a follow-up';

  @override
  String get explainQuestionHint => 'Ask a question about examples or common mistakes';

  @override
  String get explainAsk => 'Ask';

  @override
  String get explainLoading => 'Generating explanation…';

  @override
  String get debugHud => 'Live debug HUD';

  @override
  String get server => 'Server';

  @override
  String get deploymentMode => 'Server type';

  @override
  String get singleUser => 'Personal (no sign-in)';

  @override
  String get multiTenant => 'Multiple users';

  @override
  String get account => 'Account';

  @override
  String get muteAll => 'Mute audio (BGM and speech)';

  @override
  String get bgmVolume => 'Background music volume';

  @override
  String get logout => 'Disconnect / Sign out';

  @override
  String get pendingFeedback => 'Pending learning events';

  @override
  String get prefetchHitRate => 'Prefetch hit rate';

  @override
  String get languageLabel => 'Language';

  @override
  String get localeZh => '中文';

  @override
  String get refreshToken => 'Renew sign-in';

  @override
  String get tokenRefreshed => 'Sign-in renewed';

  @override
  String get quotaExceededNotice => 'Plan quota reached. Check usage or upgrade.';

  @override
  String get lifecycleDone => 'Done';

  @override
  String get lifecyclePending => 'Done. The server is still cleaning up files';

  @override
  String get leaveWorkspace => 'Leave workspace';

  @override
  String get deleteWorkspace => 'Delete workspace';

  @override
  String get closeAccount => 'Close account';

  @override
  String get workspaceExport => 'Export workspace materials';

  @override
  String get lifecycleWarning =>
      'Leaving removes your workspace learning data and preserves shared materials. Deleting a workspace removes shared materials for every member. Closing an account removes personal data across this server and deletes the confirmed exclusive workspaces listed below. Local cleanup covers data with verified ownership.';

  @override
  String get explicitCommand =>
      'This account has multiple workspaces. Choose Leave workspace, Delete workspace or Close account explicitly.';

  @override
  String get legacyLifecycle =>
      'This server uses legacy account deletion rules. Upgrade for separate workspace and account actions.';

  @override
  String get secureUnavailable =>
      'Secure storage is unavailable. Unlock your device and retry. Saved credentials will not fall back to plaintext storage.';

  @override
  String get retryAction => 'Retry';

  @override
  String get localCleanupFailed => 'Some local copies could not be removed. Clear app data in system settings.';

  @override
  String providerLogin(String name) {
    return 'Continue with $name';
  }

  @override
  String get cancelAction => 'Cancel';

  @override
  String get socialError => 'Login cancelled or validation failed. Please start again.';

  @override
  String get accountTitle => 'Manage account';

  @override
  String get identitiesTitle => 'Linked identities';

  @override
  String get noIdentities => 'No linked identities';

  @override
  String linkAction(String name) {
    return 'Link $name';
  }

  @override
  String get unlinkAction => 'Unlink';

  @override
  String get recentAuth =>
      'Linking and unlinking require interactive login within five minutes. If refused, sign out and sign in again; refreshing the token does not renew this permission.';

  @override
  String get exportAction => 'Save and share complete account export';

  @override
  String get eraseAction => 'Permanently erase account';

  @override
  String get eraseWarning =>
      'This cannot be undone. Owners erase the entire workspace and all members; other members erase their own account and learning data. Credentials are revoked and asset cleanup may continue in the background. Local caches will also be cleared.';

  @override
  String get eraseConfirm => 'Confirm permanent erasure';

  @override
  String get erasePending => 'Account revoked. External cleanup continues in the background.';

  @override
  String get eraseDone => 'Account erased';

  @override
  String get accountError =>
      'Operation failed. Retry, or sign in again if linking/unlinking was refused. The last login method cannot be removed.';

  @override
  String get exportSaved => 'Complete export saved in app documents. Use system sharing to save a copy.';

  @override
  String get workspaceTitle => 'Choose a workspace';

  @override
  String get noWorkspaces => 'This account has no workspaces. Refresh the list or sign in with another account.';

  @override
  String get logoutEverywhere => 'Sign out all App sessions on this server';

  @override
  String get logoutScope =>
      'Covers this account’s App sessions on this server. API tokens and MCP grants remain active.';

  @override
  String get readFullContent => 'Read full content';

  @override
  String get frontFace => 'Front';

  @override
  String get backFace => 'Back';

  @override
  String get previousCard => 'Previous card';

  @override
  String get nextCard => 'Next card';

  @override
  String get hideCard => 'Hide card';

  @override
  String get unfavorite => 'Remove favorite';

  @override
  String get unmute => 'Unmute';

  @override
  String get contentLinkFailed => 'Cannot open the link. Check the HTTPS address or browser and retry.';

  @override
  String inlineImage(String alt) {
    return 'Inline image unavailable. $alt';
  }

  @override
  String get mathFallback => 'Formula unavailable. Showing source.';

  @override
  String get plainSource => 'Plain source';

  @override
  String get renderFallback => 'This content is too long to format, so it’s shown as plain text';

  @override
  String privacyPurpose(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'external_ai': 'External AI parsing (optional)',
      'external_tts': 'External speech synthesis (optional)',
      'diagnostics': 'Diagnostics (optional)',
      'research': 'Research (optional)',
      'other': 'Unknown purpose (withdrawal only)',
    });
    return '$_temp0';
  }

  @override
  String cachedAt(DateTime acquiredAt) {
    final intl.DateFormat acquiredAtDateFormat = intl.DateFormat.yMd(localeName);
    final String acquiredAtString = acquiredAtDateFormat.format(acquiredAt);

    return 'Cached on $acquiredAtString';
  }

  @override
  String retainedCards(int count) {
    final intl.NumberFormat countNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString retained cards',
      one: 'One retained card',
      zero: 'No retained cards',
    );
    return '$_temp0';
  }

  @override
  String hitRate(double rate) {
    final intl.NumberFormat rateNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String rateString = rateNumberFormat.format(rate);

    return '$rateString';
  }

  @override
  String get networkError => 'Cannot connect. Check the server address and network.';

  @override
  String get genericError => 'Something went wrong. Please retry.';

  @override
  String get protocolError => 'Invalid server response.';

  @override
  String serverError(String message) {
    return 'Server error. $message';
  }

  @override
  String get sessionExpired => 'Session expired. Please sign in again.';

  @override
  String get incompatibleServer => 'Incompatible server protocol. Please upgrade.';

  @override
  String get legacyServer => 'This server needs an upgrade to support App sessions.';

  @override
  String get reauthentication => 'Please sign in again. Verified offline data is preserved.';

  @override
  String get revocationUnconfirmed => 'Signed out locally. Server revocation is unconfirmed. Reconnect and retry.';

  @override
  String get localeEn => 'English';

  @override
  String get passwordTitle => 'Password and email verification';

  @override
  String get passwordEmail => 'Sign-in email';

  @override
  String get passwordCurrent => 'Current password';

  @override
  String get passwordNext => 'New password (at least 8 characters)';

  @override
  String get passwordCode => 'One-time code from email';

  @override
  String get passwordVerify => 'Send verification email';

  @override
  String get passwordResend => 'Resend verification email';

  @override
  String get passwordConfirm => 'Verify email';

  @override
  String get passwordRequestReset => 'Send password reset email';

  @override
  String get passwordReset => 'Reset password';

  @override
  String get passwordChange => 'Change password and revoke all access';

  @override
  String get passwordAccepted =>
      'If eligible, an email will be sent to the sign-in address. Codes expire in 30 minutes; resending replaces the old code. Retry if no email arrives.';

  @override
  String get passwordVerified => 'Email verified and available for password recovery.';

  @override
  String get passwordResetDone => 'Password reset. Previous App, API and OAuth access is revoked. Return to sign in.';

  @override
  String get passwordError =>
      'Could not complete the operation. Check the password or code and its expiry. If a password change lost its connection, sign in with the new password; do not replay automatically.';

  @override
  String get passwordNoPassword => 'This account has no enabled local password.';

  @override
  String get passwordNoMail =>
      'Email recovery is not enabled on this deployment. You can change the existing password; contact the local operator for recovery.';

  @override
  String get passwordUnverified => 'The sign-in email is unverified and cannot recover the account.';

  @override
  String get passwordHint =>
      'Legacy email addresses are unverified. Prove the current password and enter the emailed code first. Changing or resetting a password revokes all App, API and OAuth access and requires sign-in again.';

  @override
  String get diagnosticTitle => 'Send error diagnostics (optional)';

  @override
  String get diagnosticDescription =>
      'Off by default and linked to your account in this workspace. Sends only build version, platform, error category and module categories, without exception text, learning content or raw stack traces. Reports expire after 7 days. See the server policy for cleanup, backups and recipients.';

  @override
  String get diagnosticUnavailable =>
      'Diagnostics are not authorized. First complete this server’s current notice, terms, and adult region eligibility records.';

  @override
  String get diagnosticFailed => 'Diagnostic authorization could not be verified. Collection is off.';

  @override
  String get diagnosticPolicy => 'Diagnostic purpose version';

  @override
  String get diagnosticNotice => 'View the server privacy policy and recipients';

  @override
  String get diagnosticWithdraw => 'Withdraw previous diagnostic consent';

  @override
  String get diagnosticRetry => 'Retry verification or withdrawal';

  @override
  String get contentTitle => 'My content';

  @override
  String get contentUnavailable =>
      'You need a newer server to create and edit cards. Demo content can’t be saved to a workspace.';

  @override
  String get contentCreate => 'Create deck';

  @override
  String get contentStarter => 'Choose a starter deck';

  @override
  String get contentImport => 'Import a deck';

  @override
  String get contentAgent => 'Create with an AI agent';

  @override
  String get contentAddCard => 'Add card';

  @override
  String get contentDeckTitle => 'Deck name';

  @override
  String get contentDescription => 'Description';

  @override
  String get contentLanguage => 'Language';

  @override
  String get contentCreateAction => 'Create';

  @override
  String get contentRetry => 'Retry';

  @override
  String get contentMore => 'Load more';

  @override
  String get contentCheckCurrentDeck => 'Compare with the server’s version';

  @override
  String get contentEditDeck => 'Edit deck details';

  @override
  String get contentEmpty => 'No cards to study yet. Choose a starter deck, import one, or create your first card.';

  @override
  String get contentPrivate =>
      'Only this workspace can see this content. Cards appear in your study feed once you add them to study.';

  @override
  String get contentStudy => 'Start studying';

  @override
  String get contentInstall => 'Add and study';

  @override
  String get contentImportHint =>
      'CSV or text from a spreadsheet, an Anki .apkg file, or a .json deck file. Up to 4 MiB for lists, 10 MiB for .apkg and 12 MiB for .json. Trying again won’t import cards twice.';

  @override
  String get contentImportDraft => 'Import as drafts';

  @override
  String get contentImportPublish => 'Import and add to study';

  @override
  String get contentImportedCardsError => 'Deck imported. Could not load cards.';

  @override
  String contentAgentHint(String brand) {
    return 'Follow these steps in an AI agent that’s already connected to $brand over MCP. This screen doesn’t connect an agent, and the steps contain no passwords or keys.';
  }

  @override
  String get contentFront => 'Front';

  @override
  String get contentFrontBody => 'More on the front (optional)';

  @override
  String get contentBack => 'Back';

  @override
  String get contentBackBody => 'More on the back (optional)';

  @override
  String get contentDraft => 'Draft';

  @override
  String get contentPublished => 'In study';

  @override
  String get contentUnknown => 'Unknown origin';

  @override
  String get contentSaveDraft => 'Save draft';

  @override
  String get contentSavePublish => 'Save and add to study';

  @override
  String get contentWithdraw => 'Remove from study';

  @override
  String get contentSaved => 'Saved';

  @override
  String get contentConflict =>
      'This was changed somewhere else, and your input is still here. Compare the server’s version, then reload it or apply your changes to it.';

  @override
  String get contentReload => 'Load the server’s version';

  @override
  String get contentReapply => 'Apply my changes to this version';

  @override
  String get contentRich =>
      'This card contains rich content. Only titles can be edited here; original blocks are preserved.';

  @override
  String get contentOrigin => 'Source and credit';

  @override
  String get contentClaims =>
      'Sources, rights and references are what the author entered and haven’t been verified. AI-generated content doesn’t come with a license.';

  @override
  String get contentProvenance => 'Source links (HTTPS, one per line, up to 8)';

  @override
  String get contentAttribution => 'Attribution';

  @override
  String get contentRights => 'Rights statement';

  @override
  String get contentReport => 'Report a content issue';

  @override
  String get contentReportText => 'Issue description (up to 2048 UTF-8 bytes)';

  @override
  String get contentReportSent => 'Report saved for the version you were viewing.';

  @override
  String get contentReports => 'View reports';

  @override
  String get contentHistory => 'View change history';

  @override
  String get contentEvidenceMissing => 'No source details were kept for this earlier version';

  @override
  String get contentCorrected => 'Fixed in version';

  @override
  String get contentCorrect => 'Edit to correct this report';

  @override
  String get contentCorrecting => 'Saving will also resolve report';

  @override
  String get contentError =>
      'That didn’t work. Check your connection, permissions or input and try again. Nothing on the server is overwritten automatically.';

  @override
  String get contentAgentRecipe =>
      '1. deck_create {\"title\":\"My topic\",\"language\":\"zh-CN\"}\n2. card_upsert {\"content_lifecycle\":true,\"auto_tts\":false,\"cards\":[{\"deck_id\":\"<deck_id>\",\"front\":{\"title\":\"Question\"},\"back\":{\"title\":\"Answer\"}}]}\n3. card_get {\"card_id\":\"<card_id>\"}\n4. card_publish {\"card_id\":\"<card_id>\",\"expected_revision\":1,\"publish\":true}';

  @override
  String contentServerGeneration(String value) {
    return 'Server generation record: $value';
  }

  @override
  String contentImportedGeneration(String value) {
    return 'Imported generation claim: $value';
  }

  @override
  String get accessTitle => 'Manage access';

  @override
  String get accessHint =>
      'Review this account’s sessions, API tokens and Agent grants. Revoke only the selected access.';

  @override
  String get accessSessions => 'Sessions';

  @override
  String get accessTokens => 'API tokens';

  @override
  String get accessGrants => 'Agent grants';

  @override
  String get accessActive => 'Active';

  @override
  String get accessRevoked => 'Revoked';

  @override
  String get accessExpired => 'Expired';

  @override
  String get accessInactive => 'Inactive';

  @override
  String get accessUnknown => 'Unknown status';

  @override
  String get accessCurrent => 'Current session';

  @override
  String get accessEmpty => 'No access records in this category';

  @override
  String get accessRevoke => 'Revoke access';

  @override
  String get accessConfirm => 'Revoke selected access?';

  @override
  String get accessConfirmHint =>
      'This access will no longer work or refresh. Revoking the current session signs you out.';

  @override
  String get accessError => 'Could not load or revoke access. Refresh to check its current status.';

  @override
  String get accessChanged => 'Your session changed. Reopen this page from your account.';

  @override
  String get accessNext => 'Next page';

  @override
  String get accessRefresh => 'Refresh list';

  @override
  String accessExpiry(String date) {
    return 'Expires: $date';
  }

  @override
  String accessAuthTime(String date) {
    return 'Signed in: $date';
  }

  @override
  String accessTenant(String tenant) {
    return 'Workspace: $tenant';
  }

  @override
  String get accessScopesLimited => 'Some requested permissions are no longer granted by your current role.';

  @override
  String accessScopes(String scopes) {
    return 'Scopes: $scopes';
  }

  @override
  String get libraryTitle => 'Library';

  @override
  String get reviewHistory => 'Review history';

  @override
  String get deliveryHistory => 'Sync log';

  @override
  String get librarySearch => 'Search titles, tags and text';

  @override
  String get libraryUnsupported => 'This server does not support the library. Learning feedback can still sync.';

  @override
  String get librarySyncError =>
      'Sync could not finish. Saved work is retained; favorite conflicts need reconciliation.';

  @override
  String get libraryEmpty => 'No records';

  @override
  String get libraryNext => 'Load more';

  @override
  String get archivedCard => 'Archived card';

  @override
  String reviewDisposition(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'scheduled': 'Counted as a review',
      'late_not_scheduled': 'Arrived too late, not counted',
      'future_not_scheduled': 'Device clock was ahead, not counted',
      'not_rated': 'Viewed only, not counted',
      'legacy_unknown': 'Older record',
      'other': 'Result unknown',
    });
    return '$_temp0';
  }

  @override
  String deliveryState(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'pending': 'Waiting to sync',
      'delivered': 'Synced',
      'rejected': 'Not accepted by the server',
      'failed': 'Sync failed',
      'conflict': 'Favorite changed elsewhere',
      'other': 'Status unknown',
    });
    return '$_temp0';
  }

  @override
  String get learningControls => 'Study schedule';

  @override
  String get retentionLabel => 'Target recall';

  @override
  String get retentionHelp =>
      'The share of cards you want to still remember when they come up for review. Higher means more frequent reviews. Changes apply from now on and don’t alter your history.';

  @override
  String get controlsUnavailable => 'Study schedule is unavailable, and changes aren’t saved. Reconnect and try again.';

  @override
  String get controlsUnsaved => 'We couldn’t confirm that your change was saved. Reload to see the current settings.';

  @override
  String get controlsSaved => 'Saved. This applies to the cards that come next';

  @override
  String get controlsSaving => 'Saving, please wait';

  @override
  String get controlsReload => 'Reload';

  @override
  String get controlsSave => 'Save target recall';

  @override
  String get controlsDefault => 'Use the server default';

  @override
  String get hiddenCards => 'Hidden cards';

  @override
  String get hiddenEmpty => 'No hidden cards';

  @override
  String get suspendCard => 'Hide until I bring it back';

  @override
  String get buryCard => 'Hide for 24 hours';

  @override
  String get resumeCard => 'Resume learning';

  @override
  String get hiddenSuspended => 'Hidden until you bring it back';

  @override
  String get hiddenBuried => 'Hidden for 24 hours';

  @override
  String get hiddenMore => 'Load more hidden cards';

  @override
  String get hideChoice => 'Hide this card';

  @override
  String get controlsCancel => 'Cancel';

  @override
  String hudAudio(String lifecycle, double duck, double bgm) {
    final intl.NumberFormat duckNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String duckString = duckNumberFormat.format(duck);
    final intl.NumberFormat bgmNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String bgmString = bgmNumberFormat.format(bgm);

    return 'State $lifecycle · Duck $duckString · BGM $bgmString';
  }

  @override
  String hudPrefetch(int before, int after, int resident, double rate) {
    final intl.NumberFormat beforeNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String beforeString = beforeNumberFormat.format(before);
    final intl.NumberFormat afterNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String afterString = afterNumberFormat.format(after);
    final intl.NumberFormat residentNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String residentString = residentNumberFormat.format(resident);
    final intl.NumberFormat rateNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String rateString = rateNumberFormat.format(rate);

    return 'Prefetch window −$beforeString/+$afterString · Resident $residentString · Hit $rateString';
  }

  @override
  String hudFeedback(int pending, int emitted) {
    final intl.NumberFormat pendingNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String pendingString = pendingNumberFormat.format(pending);
    final intl.NumberFormat emittedNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String emittedString = emittedNumberFormat.format(emitted);

    return 'Queued $pendingString · Emitted $emittedString';
  }

  @override
  String serverProtocol(String version) {
    return 'Protocol $version';
  }

  @override
  String accountRole(String role) {
    String _temp0 = intl.Intl.selectLogic(role, {
      'owner': 'Owner',
      'member': 'Member',
      'learner': 'Learner',
      'other': '$role',
    });
    return '$_temp0';
  }

  @override
  String get localLearningEmpty => 'No cards are saved for offline reading.';

  @override
  String get themeMode => 'Theme';

  @override
  String get themeSystem => 'Follow system';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get customBackground => 'Background';

  @override
  String get backgroundDefault => 'Theme default';

  @override
  String get backgroundRose => 'Rose gradient';

  @override
  String get backgroundOcean => 'Ocean gradient';

  @override
  String get backgroundForest => 'Forest green';

  @override
  String get backgroundImage => 'Device image';

  @override
  String get backgroundPick => 'Choose an image';

  @override
  String get backgroundLocalOnly =>
      'Saved only on this device. Removed when you reset the background, sign out or switch profiles.';

  @override
  String get backgroundDim => 'Extra dimming';

  @override
  String get backgroundBlur => 'Blur';

  @override
  String backgroundBlurValue(int value) {
    return '$value blur units';
  }

  @override
  String get backgroundReset => 'Reset background';

  @override
  String get appearanceError => 'Could not update appearance. Try again.';

  @override
  String get remoteHttpsRequired => 'Use HTTPS to send credentials to a remote server.';

  @override
  String usePublicServer(String name) {
    return 'Use the $name public server';
  }

  @override
  String get useOwnServer => 'Use my own server';

  @override
  String publicServer(String name) {
    return '$name public server';
  }

  @override
  String get disconnectToSwitch => 'Sign out and change server';

  @override
  String get mcpHelpTitle => 'AI agents (MCP)';

  @override
  String get mcpEndpoint => 'MCP server URL';

  @override
  String get mcpClientHelp =>
      'For a server reachable from the Claude cloud, add this URL as a custom connector in Claude Desktop or use the Claude Code command below. In other clients, select Streamable HTTP and OAuth. If prompted for a client ID, use the one registered by your server operator.';

  @override
  String get mcpWorkspaceId => 'Current workspace ID';

  @override
  String get mcpConsentHint =>
      'Sign in with your account password in the browser. Paste this workspace ID into the login form. Check the workspace and permissions before approving. The agent stays in that workspace if you switch workspaces in the app.';

  @override
  String get mcpUnconfirmed =>
      'This server has not advertised workspace selection for MCP. Ask the operator whether MCP OAuth is enabled. On older servers, check the default workspace shown before approving.';

  @override
  String get mcpClaude => 'Claude Code (Claude account connector)';

  @override
  String get mcpCli => 'Codex CLI (shell)';

  @override
  String get communitySavePseudonym => 'Save public pseudonym';

  @override
  String get mcpCommunityPublishHelp =>
      'To propose a community deck, the assistant needs explicit community:publish consent. Save your public pseudonym in the publishing screen. Review each proposal in the app or at its browser confirmation link before publishing.';

  @override
  String get mcpGrantHelp => 'Open Agent grants to review connected clients and revoke their access.';

  @override
  String get mcpNoInventory =>
      'This session cannot manage agent grants in the app. Use client-side OAuth revocation if available, or ask your server operator for help.';

  @override
  String mcpCopy(String label) {
    return 'Copy $label';
  }

  @override
  String get mcpCopied => 'Copied';

  @override
  String get communityTitle => 'Community';

  @override
  String get communitySignIn => 'Sign in or register';

  @override
  String get communityOwn => 'Hide the community';

  @override
  String get communityAdded => 'Added to your learning';

  @override
  String get communityFollow => 'Follow deck';

  @override
  String get communityUnfollow => 'Unfollow deck';

  @override
  String get communityFollowing => 'Following';

  @override
  String get communityNew => 'New version';

  @override
  String get communityHide => 'Hide deck';

  @override
  String get communityBlock => 'Block author';

  @override
  String get cardReportAction => 'Report a problem with this card';

  @override
  String get cardReportIncorrect => 'Incorrect content';

  @override
  String get cardReportUnclear => 'Unclear';

  @override
  String get cardReportLicence => 'Licence or attribution problem';

  @override
  String get cardReportCopyright => 'Copyright';

  @override
  String get cardReportPrivacy => 'Privacy';

  @override
  String get cardReportAbuse => 'Abuse';

  @override
  String get cardReportSpam => 'Spam';

  @override
  String get cardReportUnsafe => 'Unsafe content';

  @override
  String get cardReportOther => 'Other';

  @override
  String get cardReportNote => 'Note (optional)';

  @override
  String get cardReportNotePrivacy => 'Only community moderators can read your note.';

  @override
  String get cardReportInvalidNote => 'Use up to 500 characters in a single line.';

  @override
  String get cardReportSend => 'Send report';

  @override
  String get cardReportSent => 'Report sent.';

  @override
  String get cardReportUnavailable => 'This server does not support card reports.';

  @override
  String get cardReportSignIn => 'Sign in to send a report about this card.';

  @override
  String get communityReport => 'Report this version';

  @override
  String get communityReason => 'Reason for reporting';

  @override
  String get communityDone => 'Saved';

  @override
  String get communityUnavailable => 'This feature is unavailable on this server.';

  @override
  String get communityEmpty => 'No public cards here yet.';

  @override
  String get communityAgent => 'Connect an MCP agent';

  @override
  String get communityCopy => 'Copy link';

  @override
  String get communityLinkCopied => 'Link copied';

  @override
  String get communityPublish => 'Publish a deck';

  @override
  String get communityName => 'Public pseudonym';

  @override
  String get communityRights =>
      'I have the rights to share this version under CC BY-SA 4.0 and allow the instance to store, display and distribute it.';

  @override
  String get communityCredits => 'Contributors and credits';

  @override
  String get communitySources => 'Sources (one per line)';

  @override
  String get communityChanges => 'Modifications';

  @override
  String get communityStage => 'Review what will be public';

  @override
  String get communityApprove => 'Agree and publish this version';

  @override
  String get communityPending => 'Awaiting your approval';

  @override
  String get communityOmitted => 'Omitted from publication';

  @override
  String get communityLanguage => 'Language';

  @override
  String get communityMore => 'Load more';

  @override
  String get communityPreview => 'Preview deck';

  @override
  String get communityAudience => 'Public on this instance';

  @override
  String get communityDestination => 'Choose a writable workspace. Its members can see the copy.';

  @override
  String get communityNoWorkspace => 'No writable workspace is available.';

  @override
  String communityAddedCount(int count) {
    return 'Added by $count learners';
  }

  @override
  String communityVersion(int version) {
    return 'Version $version';
  }

  @override
  String get communityOwnHint => 'Stop showing community decks and cards. Decks you added stay in your study list.';

  @override
  String get communityAttribution => 'Community attribution';

  @override
  String get communityCreditButton => 'Credits';

  @override
  String get communitySourceList => 'Sources';

  @override
  String get communityRightsStatement => 'Rights statement';

  @override
  String get communityOpenShare => 'Open share page';

  @override
  String get communityShareOpenFailed => 'Could not open the share page.';

  @override
  String get communityAttributionUnavailable => 'The full attribution is currently unavailable.';

  @override
  String get communityFollowingEmpty => 'You haven’t followed any community decks yet.';

  @override
  String get communityDeckUnavailable => 'This deck is no longer available in the community.';

  @override
  String get communityNoSource => 'This deck has no cards in study, so there’s nothing to publish yet.';

  @override
  String get cardMoreActions => 'More actions';

  @override
  String get showStudyTopBar => 'Show top bar';

  @override
  String get hideStudyTopBar => 'Hide top bar';

  @override
  String get cardCopied => 'Copied';

  @override
  String get cardExamples => 'Usage examples';

  @override
  String get cardBackExamples => 'Back · Usage examples';

  @override
  String get cardTags => 'Tags';

  @override
  String get cardUserAttributes => 'Card attributes';

  @override
  String get cardCreditSection => 'Attribution';

  @override
  String get cardFormula => 'Formula';

  @override
  String get cardCloze => 'Cloze';

  @override
  String cardMoreTags(int count) {
    return '+$count';
  }

  @override
  String get searchDecks => 'Search decks';

  @override
  String get navigationMenu => 'Navigation menu';

  @override
  String get navStudy => 'Study';

  @override
  String get navProfile => 'My space';

  @override
  String get navUnavailable => 'Community is unavailable for this connection.';

  @override
  String get settingsAccount => 'Account';

  @override
  String get cardTextSize => 'Card text size';

  @override
  String get cardTextSmaller => 'Smaller';

  @override
  String get cardTextStandard => 'Standard';

  @override
  String get cardTextLarger => 'Larger';

  @override
  String get settingsLearning => 'Learning preferences';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsAbout => 'About';

  @override
  String get closeDeckPicker => 'Close deck picker';

  @override
  String get catalogAllLanguages => 'All languages';

  @override
  String get catalogOtherLanguage => 'Other language';

  @override
  String catalogCommandEvidence(String name) {
    return 'command $name';
  }

  @override
  String catalogMatchingCards(int count, String query) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards practise $query',
      one: '1 card practises $query',
    );
    return '$_temp0';
  }

  @override
  String catalogMetadataMatch(String query) {
    return 'Deck details match $query';
  }

  @override
  String get catalogSearchHint => 'Search for a concept or command.';

  @override
  String get catalogSearchInvalid => 'Enter up to 120 characters without control characters.';

  @override
  String get catalogSearchRateLimited => 'Too many searches. Wait a moment and try again.';

  @override
  String get catalogSearchUnavailable => 'Concept search is unavailable on this server.';

  @override
  String get catalogClearSearch => 'Clear search';

  @override
  String get catalogDifficulty => 'Difficulty';

  @override
  String get catalogAllDifficulties => 'Any difficulty';

  @override
  String get catalogIntroductory => 'Introductory';

  @override
  String get catalogIntermediate => 'Intermediate';

  @override
  String get catalogAdvanced => 'Advanced';

  @override
  String get catalogGuestPreviewSignIn => 'Sign in to try cards from this deck.';

  @override
  String get catalogSearch => 'Search decks';

  @override
  String get catalogNoSearchResults => 'No matching decks.';

  @override
  String get catalogJoin => 'Add to study';

  @override
  String deckCardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count cards', one: '$count card');
    return '$_temp0';
  }

  @override
  String catalogLearners(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count learners', one: '$count learner');
    return '$_temp0';
  }

  @override
  String get cardBackContext => 'Card back';

  @override
  String cardBackContextProgress(int current, int total) {
    return 'Examples · $current of $total';
  }

  @override
  String get cardBackEnd => 'End';

  @override
  String get cardBackEndNext => 'End · swipe up for next';

  @override
  String cardCopyExact(String command) {
    return 'Copy: $command';
  }

  @override
  String get profileLibraryHint => 'Review history and favorites';

  @override
  String get profileContentHint => 'Create and edit decks';

  @override
  String profileMetric(String metric, int count) {
    return '$metric $count';
  }

  @override
  String get studyPreviewJoinShort => 'Join';

  @override
  String get studyPreviewContinue => 'Resume';

  @override
  String get catalogContinue => 'Joined · Keep studying';

  @override
  String get catalogUpdate => 'New version · Update';

  @override
  String catalogUpdateTo(String title, int version) {
    return '$title has a new version · Update to v$version';
  }

  @override
  String get catalogAddVersion => 'Add new version';

  @override
  String get catalogUpdateCopyHint =>
      'The new version is added as a separate deck. Your earlier deck and its review history stay available.';

  @override
  String get catalogUpdateHint =>
      'Updates this deck and keeps its review history. Cards you edited stay as they are. Cards removed by the author leave your study feed.';

  @override
  String catalogUpdateSummary(int updated, int added, int archived, int keptLocal) {
    return 'Updated $updated, added $added, archived $archived, kept $keptLocal local.';
  }

  @override
  String get studyDockSave => 'Save';

  @override
  String get studyDockSaved => 'Saved';

  @override
  String get cardMore => 'More';

  @override
  String get communityUpdateAction => 'Update';

  @override
  String get communityDismissUpdate => 'Dismiss version notice';

  @override
  String catalogDeckAction(String action, String deck) {
    return '$action: $deck';
  }

  @override
  String get feedEnd => 'You’re all caught up for now.';

  @override
  String get offlineEnd =>
      'You’ve finished the cards saved on this phone. Your answers are kept and will upload when you’re back online.';

  @override
  String get communityJoin => 'Join to learn';

  @override
  String get catalogDiscover => 'Discover';

  @override
  String previewTryCards(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'Try $count cards', one: 'Try 1 card');
    return '$_temp0';
  }

  @override
  String previewSamplePosition(int number, int count) {
    return 'Card $number of $count';
  }

  @override
  String get previewPracticeOnly => 'Practice here doesn’t count toward your progress.';

  @override
  String get previewPrompt => 'Prompt';

  @override
  String get previewAnswer => 'Answer';

  @override
  String get previewExplanation => 'Explanation';

  @override
  String get previewRevealAnswer => 'Reveal answer';

  @override
  String get previewShowPrompt => 'Show prompt';

  @override
  String get previewStartLearning => 'Start learning';

  @override
  String previewViewAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'View all $count cards',
      one: 'View 1 card',
    );
    return '$_temp0';
  }

  @override
  String get previewSourceLicence => 'Source & licence';

  @override
  String get previewDeckDescription => 'Deck description';

  @override
  String get previewOutcomeFallback => 'Try a card to see what you’ll learn.';

  @override
  String get previewMore => 'More';

  @override
  String get previewRetryFollowing => 'Retry loading follows';

  @override
  String get communityDiffTitle => 'Card changes';

  @override
  String communityDiffVersions(int from, int to) {
    return 'Version $from → $to';
  }

  @override
  String communityDiffAddedCount(int count) {
    return 'Added: $count';
  }

  @override
  String communityDiffEditedCount(int count) {
    return 'Edited: $count';
  }

  @override
  String communityDiffArchivedCount(int count) {
    return 'Archived: $count';
  }

  @override
  String communityDiffKeptCount(int count) {
    return 'Kept as is: $count';
  }

  @override
  String communityDiffUnchangedCount(int count) {
    return 'Unchanged: $count';
  }

  @override
  String get communityDiffAdded => 'Added';

  @override
  String get communityDiffEdited => 'Edited · Review history is kept';

  @override
  String get communityDiffArchived => 'Archived · Leaves Study, review history is kept';

  @override
  String get communityDiffKept => 'Kept as is · Your changes and review history are preserved';

  @override
  String get communityDiffLegacy =>
      'Cards from the original copy stay as they are. This version adds its cards to the deck.';

  @override
  String get communityDiffFront => 'Front';

  @override
  String get communityDiffBack => 'Back';

  @override
  String get communityDiffLanguage => 'Language';

  @override
  String get communityDiffTags => 'Tags';

  @override
  String get communityDiffBefore => 'Before';

  @override
  String get communityDiffAfter => 'After';

  @override
  String get communityDiffEmptyField => 'Empty';

  @override
  String get communityDiffLoading => 'Loading card changes…';

  @override
  String get communityDiffMore => 'Load more changes';

  @override
  String get communityDiffRefresh => 'Reload changes';

  @override
  String get communityDiffStale => 'The deck changed. Reload the preview to see the current changes.';

  @override
  String get communityOverlapTitle => 'You may already have these cards';

  @override
  String communityOverlapCount(int count, int total) {
    return '$count of $total cards overlap';
  }

  @override
  String communityOverlapPartial(int count, int total) {
    return 'At least $count of $total cards overlap';
  }

  @override
  String get communityOverlapLineage => 'From the same Community deck';

  @override
  String communityOverlapOpen(String title) {
    return 'Open $title';
  }

  @override
  String get communityOverlapMore => 'Other decks also overlap.';

  @override
  String get communityOverlapJoin => 'Join anyway';

  @override
  String get settingsAdvanced => 'Advanced';

  @override
  String get keyPointsTitle => 'Key points';

  @override
  String serverInfoLastRefreshed(String date) {
    return 'Saved server info · Last refreshed $date';
  }

  @override
  String get serverInfoRefreshUnknown => 'Saved server info · Refresh time unavailable';

  @override
  String get listenMode => 'Listen mode';

  @override
  String get listenModeDescription =>
      'Hear the front title when a card settles and the first example when you flip it.';

  @override
  String get pronunciationRate => 'Pronunciation speed';

  @override
  String pronunciationSpeak(String text) {
    return 'Speak: $text';
  }

  @override
  String pronunciationMissingVoice(String language) {
    return 'Install an offline voice for $language in Android text-to-speech settings.';
  }

  @override
  String get pronunciationNoService => 'This phone has no text-to-speech service installed.';

  @override
  String get pronunciationEnableServer => 'Enable server speech';

  @override
  String get pronunciationRecipient => 'Server speech sends the selected card text and language to ElevenLabs.';

  @override
  String get pronunciationSettings => 'Text-to-speech settings';

  @override
  String get pronunciationUnavailable => 'Pronunciation is unavailable right now.';

  @override
  String get byoAiTitle => 'AI assistant';

  @override
  String get byoAiEnable => 'Use my own AI provider';

  @override
  String get byoAiSettingsHint =>
      'Your phone connects directly to the OpenAI-compatible provider you configure. Save to apply changes.';

  @override
  String get byoAiBase => 'API base URL';

  @override
  String get byoAiKey => 'API key';

  @override
  String get byoAiKeySaved => 'Saved. Leave blank to keep it';

  @override
  String get byoAiModel => 'Model ID';

  @override
  String get byoAiDailyCap => 'Daily request limit';

  @override
  String get byoAiCapHint => '1–200 requests per UTC day, including model fetches and connection tests.';

  @override
  String get byoAiFetchModels => 'Fetch models';

  @override
  String get byoAiTest => 'Test connection';

  @override
  String get byoAiSave => 'Save settings';

  @override
  String get byoAiWithdraw => 'Withdraw consent';

  @override
  String get byoAiDelete => 'Delete key and settings';

  @override
  String get byoAiConsentTitle => 'Allow this AI provider?';

  @override
  String get byoAiConsentText =>
      'Your phone sends the card text and any question you enter directly to this provider for explanations and examples. Sentence checks also send the sentence you wrote. The provider may store this text and charge for requests. You can withdraw permission here.';

  @override
  String get byoAiCleartextWarning =>
      'This address uses unencrypted HTTP. Others on the local network may be able to read your API key and text. Continue only on a network you trust.';

  @override
  String get byoAiAgree => 'Agree and continue';

  @override
  String get byoAiInvalid =>
      'Check the URL, API key, model ID, and daily limit. Use HTTPS. HTTP is available for localhost and supported local IP addresses.';

  @override
  String get byoAiLimitReached => 'The daily AI request limit has been reached.';

  @override
  String get byoAiUnavailable => 'Your AI provider couldn’t return a result.';

  @override
  String get byoAiModelsUnavailable => 'Couldn’t fetch models. Enter a model ID manually and test the connection.';

  @override
  String get byoAiConnected => 'Connection test passed.';

  @override
  String get byoAiSaved => 'AI settings saved.';

  @override
  String get byoAiWithdrawn => 'Consent withdrawn. Your AI provider is turned off.';

  @override
  String get byoAiDeleted => 'Key, settings, and consent deleted.';

  @override
  String get byoAiExplain => 'Explain this card';

  @override
  String get byoAiExamples => 'More examples';

  @override
  String get byoAiCheck => 'Check my sentence';

  @override
  String get byoAiSentence => 'Write a sentence using the word or pattern';

  @override
  String get byoAiDisclosure => 'AI-generated and may contain errors';

  @override
  String get byoAiPrivateCopy => 'Save a copy to a private deck';

  @override
  String get byoAiSaveNotice =>
      'Choose a deck to send these examples to your current study server and save them there as a draft card.';

  @override
  String get byoAiCopySaved => 'Examples saved as a draft card.';

  @override
  String get byoAiNoDeck => 'Create a private deck in My space first.';

  @override
  String get byoAiPhoneSource => 'Direct to your provider · AI-generated and may contain errors';

  @override
  String get byoAiServerSource => 'Study server · AI-generated and may contain errors';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get registrationConsentTitle => 'Before you sign up';

  @override
  String get registrationConsentPending => 'Tick both boxes and choose your region to continue.';

  @override
  String get registrationPolicyChoice => 'I have read the privacy notice and accept the terms of service';

  @override
  String registrationAdultIn(String region) {
    return 'I declare that I live in this region and have reached the age of majority there: $region';
  }

  @override
  String get registrationConsentPendingShort => 'Tick both boxes to continue.';

  @override
  String get registrationAgeHint =>
      'We use these answers only to check that you can use this server. People under the age of majority and people in unsupported regions can’t sign up here.';

  @override
  String policyVersions(String notice, String terms) {
    return 'Versions: $notice · $terms';
  }

  @override
  String get regionLabel => 'Region';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get workspaceIntro => 'Pick the workspace you want to study in.';

  @override
  String get workspaceAccountSection => 'Account';

  @override
  String get appVersionTitle => 'App version';

  @override
  String get guestStudyTitle => 'Your own study feed';

  @override
  String get guestStudyBody =>
      'Sign in to save your progress. Decks you add from Community show up here, and cards come back when it’s time to review.';

  @override
  String get guestBrowseCommunity => 'Browse Community decks';

  @override
  String get guestProfileTitle => 'You’re not signed in';

  @override
  String get guestProfileBody =>
      'Browsing Community is free. Sign in to study, save progress and publish your own decks.';

  @override
  String get connectIntentAdd =>
      'Sign in or create a free account to add this deck to your study feed. You’ll come back to it right after.';

  @override
  String get connectIntentFollow => 'Sign in or create a free account to follow this deck and get its updates.';

  @override
  String get connectIntentPublish => 'Sign in or create a free account to publish your own decks.';

  @override
  String get connectIntentGeneric => 'Sign in or create a free account to continue.';

  @override
  String get emailInvalid => 'Enter a valid email address.';

  @override
  String get passwordRequired => 'Enter your password.';

  @override
  String get passwordTooShort => 'Use at least 8 characters.';

  @override
  String get passwordRule => 'At least 8 characters';

  @override
  String get displayNameRequired => 'Enter the name other learners will see.';

  @override
  String get loginWrongCredentials =>
      'The email or password is incorrect. Check them and try again, or create an account.';

  @override
  String get registerEmailTaken => 'An account with this email already exists. Sign in instead.';

  @override
  String get registerCheckFields =>
      'The server didn’t accept these details. Check your email, password and display name, then try again.';

  @override
  String get authTooManyAttempts => 'Too many attempts. Wait a moment and try again.';

  @override
  String get registerClosed => 'This server isn’t accepting new accounts right now. Existing users can still sign in.';

  @override
  String get authServiceUnavailable => 'The server is busy or temporarily unavailable. Try again in a moment.';

  @override
  String get communityHiddenBlocked => 'Hidden decks and blocked authors';

  @override
  String get communityHiddenDecks => 'Hidden decks';

  @override
  String get communityHiddenDecksEmpty => 'You haven’t hidden any community decks.';

  @override
  String get communityUnhide => 'Show again';

  @override
  String get communityBlockedAuthors => 'Blocked authors';

  @override
  String get communityBlockedAuthorsEmpty => 'You haven’t blocked any authors.';

  @override
  String get communityUnblock => 'Unblock';

  @override
  String get communityLoadMore => 'Load more';

  @override
  String get communityDiscardProposal => 'Discard';

  @override
  String get communityProposalDiscarded => 'Proposal discarded.';

  @override
  String get communityUnpublish => 'Unpublish';

  @override
  String get communityUnpublishConfirm =>
      'Remove this deck from the community catalog? New learners won’t be able to find or add it.';

  @override
  String get communityUnpublished => 'Deck unpublished.';

  @override
  String get communityOwnerReports => 'Reports on my published cards';

  @override
  String get communityOwnerReportsEmpty => 'No open reports on your published cards.';

  @override
  String communityReportedCard(int position, int version) {
    return 'Card $position · version $version';
  }

  @override
  String get contentDeleteCard => 'Delete card';

  @override
  String get contentDeleteCardConfirm => 'Delete this card permanently? This can’t be undone.';

  @override
  String get contentCardDeleted => 'Card deleted.';

  @override
  String get usageTitle => 'Usage this month';

  @override
  String usagePeriod(String period) {
    return 'Period: $period';
  }

  @override
  String get usageTtsChars => 'Speech characters';

  @override
  String get usageMcpCalls => 'Agent (MCP) calls';

  @override
  String get usageCardWrites => 'Card writes';

  @override
  String usageOf(String used, String limit) {
    return '$used of $limit used';
  }

  @override
  String usageNoLimit(String used) {
    return '$used used · no limit';
  }

  @override
  String usageHeld(String held) {
    return '$held reserved for work in progress';
  }

  @override
  String get usageUnavailable => 'Usage isn’t available right now.';

  @override
  String get contentChooseFile => 'Choose file';

  @override
  String get contentFileChosen => 'Ready to import. Import as drafts or add to study below.';

  @override
  String get contentClearFile => 'Remove file and paste instead';

  @override
  String contentFileTooLarge(int megabytes) {
    return 'This file is larger than $megabytes MiB, so it can’t be imported.';
  }

  @override
  String get contentFileUnsupported => 'Choose a .csv, .tsv, .txt, .apkg or .json file.';

  @override
  String get contentFileUnreadable => 'The file couldn’t be read. Try choosing it again.';

  @override
  String get contentExportFile => 'Export as file';

  @override
  String get contentExported => 'Deck file ready to share';

  @override
  String get explainStillPreparing => 'The full explanation is still being prepared. This is a quick summary for now.';

  @override
  String get explainCheckAgain => 'Check again';

  @override
  String get recallFailedShort => 'Forgot';

  @override
  String get recallFailedAction => 'I didn’t remember this. Review it soon';

  @override
  String get recallFailedUndo => 'Undo “Forgot”';

  @override
  String get activityTitle => 'Study activity';

  @override
  String activityStreak(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days-day streak',
      one: '$days-day streak',
      zero: 'Review a card to start a streak',
    );
    return '$_temp0';
  }

  @override
  String get activityReviews => 'Reviews in the last 14 days';

  @override
  String get activityUpcoming => 'Cards due in the next 7 days';

  @override
  String activityDay(String day, int count) {
    return '$day: $count';
  }

  @override
  String get activityUnavailable => 'Couldn’t load study activity';

  @override
  String get dailyNewTitle => 'New cards per day';

  @override
  String get dailyNewHelp =>
      'Only limits cards you haven’t seen before. Reviews are never held back, and the count restarts at midnight on this device.';

  @override
  String get dailyNewNoLimit => 'No limit';

  @override
  String dailyNewToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new cards today',
      one: '$count new card today',
    );
    return '$_temp0';
  }

  @override
  String get feedEmptyDailyLimit => 'You’ve finished today’s new cards, and nothing is due yet.';

  @override
  String get feedEmptyAdjustLimit => 'Change the daily limit';

  @override
  String get contentSaveDeck => 'Save';

  @override
  String get contentDeleteDeck => 'Delete deck';

  @override
  String contentDeleteDeckConfirm(String title) {
    return 'Permanently delete “$title” and all its cards? Review progress for these cards is deleted too. This can’t be undone.';
  }

  @override
  String get contentDeckDeleted => 'Deck deleted.';

  @override
  String get contentPaste => 'Paste a word list';

  @override
  String get contentPasteHint =>
      'One card per line. Put a tab, “ :: ”, “ — ” or “ - ” between the front and the back, or use “Q:” and “A:” on separate lines.';

  @override
  String get contentPasteField => 'Word list';

  @override
  String contentPasteFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards found',
      one: '$count card found',
      zero: 'No cards found yet',
    );
    return '$_temp0';
  }

  @override
  String contentPasteSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines have no back and will be skipped.',
      one: '$count line has no back and will be skipped.',
    );
    return '$_temp0';
  }

  @override
  String contentPasteTooMany(int count) {
    return 'You can import up to $count cards at a time.';
  }

  @override
  String get explainCard => 'Explain this card';

  @override
  String get aiTaskUnavailable =>
      'This server’s AI can’t do that right now. Try again later, or set up your own provider in Settings › AI assistant.';

  @override
  String get communityBrowse => 'Browse community cards';

  @override
  String get communityBrowseEmpty => 'You’ve seen every community card for now.';

  @override
  String get communityBrowseBack => 'Back to my cards';

  @override
  String get studyListEmpty =>
      'No cards to study yet. Add a deck you like from the community, or create your own cards.';

  @override
  String studyListCounts(int due, int fresh) {
    return '$due due · $fresh new';
  }

  @override
  String get studyListLeaveOut => 'Leave out of All decks';

  @override
  String get studyListInclude => 'Include in All decks';

  @override
  String get studyListExcluded => 'Not in All decks';

  @override
  String get studyDone => 'All done for now';

  @override
  String studyNextDue(String when) {
    return 'Next review: $when';
  }

  @override
  String get studyNextDueTomorrow => 'Next review: tomorrow';

  @override
  String get studyPractice => 'Keep practising';

  @override
  String get studyPracticeHint => 'Practice covers cards that aren’t due yet, and your answers still count.';

  @override
  String get practiceDone => 'You’ve practised every card';

  @override
  String get practiceBack => 'Back to study';

  @override
  String studyTodayReviews(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reviews today',
      one: '1 review today',
    );
    return '$_temp0';
  }

  @override
  String studyLeft(int count) {
    return '$count left';
  }

  @override
  String studyLeftLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards left to study',
      one: '1 card left to study',
    );
    return '$_temp0';
  }

  @override
  String get swipeReleaseNext => 'Release for the next card';

  @override
  String get swipeReleasePrevious => 'Release for the previous card';

  @override
  String get undoAnswer => 'Undo last answer';

  @override
  String get studyCreateOrImport => 'Create or import cards';

  @override
  String get catalogAdded => 'Added';

  @override
  String get catalogSelect => 'Select several decks';

  @override
  String get catalogPick => 'Select';

  @override
  String catalogSelected(int count) {
    return '$count selected';
  }

  @override
  String catalogAddSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count decks',
      one: 'Add 1 deck',
      zero: 'Add decks',
    );
    return '$_temp0';
  }

  @override
  String get catalogAdding => 'Adding…';

  @override
  String catalogSelectLimit(int count) {
    return 'You can add up to $count decks at a time.';
  }

  @override
  String catalogBatchAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count decks to your learning',
      one: 'Added 1 deck to your learning',
    );
    return '$_temp0';
  }

  @override
  String catalogBatchPartial(int added, int total) {
    return 'Added $added of $total. The others are still selected.';
  }

  @override
  String get catalogBatchNone => 'No decks were added. They’re still selected.';

  @override
  String get catalogBatchOverlap => 'Has cards you already have. Add it on its own to decide.';

  @override
  String get backupTitle => 'Back up or move';

  @override
  String get backupHint => 'Keep a copy, or take everything to another server';

  @override
  String get backupIntro =>
      'A backup is one file with all your decks, their pictures and sound, and how well you know each card. Keep it somewhere safe, or restore it on another server, such as one you run yourself.';

  @override
  String get backupNoProgress =>
      'This server is too old to include study progress. The backup will hold your cards only.';

  @override
  String get backupSave => 'Save a backup';

  @override
  String get backupRestore => 'Restore a backup';

  @override
  String get backupStays =>
      'Your streak, daily history and shared decks stay with this account. Your account here is not changed or deleted.';

  @override
  String backupStep(int done, int total, String deck) {
    return '$done of $total: $deck';
  }

  @override
  String backupSaved(int decks, int cards) {
    String _temp0 = intl.Intl.pluralLogic(decks, locale: localeName, other: 'Saved $decks decks', one: 'Saved 1 deck');
    String _temp1 = intl.Intl.pluralLogic(cards, locale: localeName, other: '$cards cards', one: '1 card');
    return '$_temp0, with progress on $_temp1.';
  }

  @override
  String backupRestored(int decks, int cards) {
    String _temp0 = intl.Intl.pluralLogic(
      decks,
      locale: localeName,
      other: 'Added $decks decks',
      one: 'Added 1 deck',
      zero: 'No new decks',
    );
    String _temp1 = intl.Intl.pluralLogic(cards, locale: localeName, other: '$cards cards', one: '1 card');
    return '$_temp0. Progress is back on $_temp1.';
  }

  @override
  String backupAlreadyHere(int decks) {
    String _temp0 = intl.Intl.pluralLogic(
      decks,
      locale: localeName,
      other: '$decks decks were already here and were',
      one: '1 deck was already here and was',
    );
    return '$_temp0 not added again.';
  }

  @override
  String backupWithoutMedia(String decks) {
    return 'Saved without pictures and sound, because they are too large: $decks';
  }

  @override
  String backupFailed(String decks) {
    return 'Not included: $decks';
  }

  @override
  String get backupInterrupted =>
      'This stopped partway. Check your connection and try again. Restoring the same file continues where it stopped.';

  @override
  String get backupUnreadable => 'This isn’t a Memoswish backup, or the file is damaged.';

  @override
  String get backupNewer => 'This backup was made by a newer version of Memoswish. Update the app, then try again.';

  @override
  String get reminderTitle => 'Daily reminder';

  @override
  String get reminderHint => 'Only on days you haven’t studied yet';

  @override
  String get reminderBlocked => 'Notifications are off for Memoswish. Turn them on in your phone’s settings.';

  @override
  String get reminderTime => 'Reminder time';

  @override
  String get reminderNotification => 'Your cards for today are ready.';

  @override
  String updateTitle(String version) {
    return 'Memoswish $version is out';
  }

  @override
  String get updateHint => 'Get the new version from the website. Your cards and progress stay as they are.';

  @override
  String get communityShare => 'Share deck';

  @override
  String get catalogSort => 'Order';

  @override
  String get catalogSortPopular => 'Popular';

  @override
  String get catalogSortNewest => 'Newest';

  @override
  String get contentFileEncoding =>
      'The text in this file can’t be read. In your spreadsheet app, save it as “CSV UTF-8” and choose it again.';

  @override
  String get contentImportJson => 'Paste a deck as JSON';

  @override
  String get contentLanguageCode => 'Language code, such as en-US';

  @override
  String get contentTwoWay => 'Study both ways';

  @override
  String get contentTwoWayHint => 'Adds a second card that shows the back first.';

  @override
  String get contentSaveAnother => 'Save and add another';

  @override
  String get contentSavedNext => 'Saved. Here’s the next card.';

  @override
  String contentPasteSplit(int decks, int count) {
    return 'They’ll be split into $decks decks of up to $count cards.';
  }
}
