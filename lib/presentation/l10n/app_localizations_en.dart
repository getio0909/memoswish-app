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
  String get privacyTitle => 'Privacy';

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
  String get privacyLinkFailed => 'Couldn’t open this page. Try again later.';

  @override
  String get privacyUnsupported => 'This server has no privacy settings. Ask the person who runs it about its policy.';

  @override
  String get privacyNoticeChoice => 'I’ve read the privacy policy';

  @override
  String get privacyTermsChoice => 'I accept the terms of service';

  @override
  String get privacyAge => 'Age and region';

  @override
  String get privacyRegion => 'Your region';

  @override
  String get privacyOtherRegion => 'Another region, or not sure';

  @override
  String get privacyAdult => 'I’m an adult where I live';

  @override
  String get privacyUnderage => 'I’m under age';

  @override
  String get privacyUnknownAge => 'I’d rather not say';

  @override
  String get privacyAgeHint => 'You fill this in yourself. It only decides whether you can study here.';

  @override
  String get privacyAgeSave => 'Save age and region';

  @override
  String get privacyRouteBlocked =>
      'With these answers you can’t study on this server. You can still try the demo, or download and delete your data.';

  @override
  String get registrationPolicyChanged =>
      'The policy was updated. Review and confirm the current versions to register.';

  @override
  String get privacyRegistrationClosed => 'This server isn’t open for sign-up yet. Contact the operator.';

  @override
  String get privacyTransfer =>
      'You can turn each one off at any time. Nothing new is sent after that, but what was already sent can’t be called back. These choices apply to this workspace. The privacy policy says who receives the data, where, and for how long.';

  @override
  String get privacySaveFailed => 'Couldn’t load or save your choices. Try again to see what’s saved.';

  @override
  String get privacyOldPurpose =>
      'You agreed to an older policy. Turn this off and on again to agree to the current one.';

  @override
  String get privacyRefresh => 'Try again';

  @override
  String get privacyRights => 'Manage your account, or download and delete your data';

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
  String get resumeAudio => 'Resume sound';

  @override
  String get audioInterrupted => 'Sound is paused.';

  @override
  String get appName => 'Memoswish';

  @override
  String get brand => 'Memoswish';

  @override
  String get slogan => 'Learn as you scroll';

  @override
  String get serverUrl => 'Server address';

  @override
  String get serverUrlHint => 'learn.example.com';

  @override
  String get connect => 'Connect';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get login => 'Sign in';

  @override
  String get register => 'Create account';

  @override
  String get switchToRegister => 'Create an account';

  @override
  String get switchToLogin => 'I have an account';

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
  String get favorite => 'Save card';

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
  String get pendingFavorites => 'Saved cards waiting to sync';

  @override
  String get statsLoadFailed => 'Couldn’t load your study stats';

  @override
  String get starredLoadFailed => 'Couldn’t load your saved cards';

  @override
  String get learningStatsTitle => 'Study stats';

  @override
  String get statsTotalCards => 'Total cards';

  @override
  String get statsSeenCards => 'Studied';

  @override
  String get statsDueCards => 'Due';

  @override
  String get statsStarredCards => 'Saved';

  @override
  String get statsRetrievability => 'Average recall';

  @override
  String get statsExposures => 'Times shown';

  @override
  String get starredLibraryTitle => 'Saved';

  @override
  String get emptyStarredCards => 'Double-tap a card, or tap Save, and it shows up here';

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
  String get explainQuestionHint => 'Ask about this card';

  @override
  String get explainAsk => 'Ask';

  @override
  String get explainLoading => 'Generating explanation…';

  @override
  String get debugHud => 'Show debug overlay';

  @override
  String get server => 'Server';

  @override
  String get singleUser => 'Personal, no sign-in';

  @override
  String get multiTenant => 'For several people';

  @override
  String get muteAll => 'Mute everything';

  @override
  String get bgmVolume => 'Background music';

  @override
  String get pendingFeedback => 'Answers waiting to upload';

  @override
  String get prefetchHitRate => 'Cards loaded in advance';

  @override
  String get languageLabel => 'Language';

  @override
  String get localeZh => '中文';

  @override
  String get refreshToken => 'Check my sign-in';

  @override
  String get tokenRefreshed => 'You’re signed in';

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
  String get closeAccount => 'Delete account';

  @override
  String get workspaceExport => 'Download the workspace’s cards';

  @override
  String get explicitCommand =>
      'Your account is in more than one workspace. Choose Leave workspace, Delete workspace or Delete account.';

  @override
  String get legacyLifecycle => 'This server is older and uses its earlier rules for deleting accounts.';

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
  String get socialError => 'Sign-in was canceled or didn’t go through. Please start again.';

  @override
  String get accountTitle => 'Account';

  @override
  String get identitiesTitle => 'Other ways to sign in';

  @override
  String get linkAction => 'Connect';

  @override
  String get unlinkAction => 'Disconnect';

  @override
  String get recentAuth =>
      'Linking and unlinking require interactive login within five minutes. If refused, sign out and sign in again; refreshing the token does not renew this permission.';

  @override
  String get exportAction => 'Download my data';

  @override
  String get eraseWarning =>
      'This can’t be undone. If you own the workspace, the whole workspace and its members are deleted too. Otherwise only your account and study history are.';

  @override
  String get erasePending => 'Account deleted. The server is still removing the remaining files.';

  @override
  String get eraseDone => 'Account deleted';

  @override
  String get accountError => 'That didn’t work. Try again. If it still fails, sign out, sign in again and retry.';

  @override
  String get exportSaved => 'File saved. Use Share to keep another copy.';

  @override
  String get workspaceTitle => 'Choose a workspace';

  @override
  String get noWorkspaces =>
      'This account has no workspace left to study in. Delete the account and sign up again with the same email to start with a new, empty one, or sign out and use another one.';

  @override
  String get logoutEverywhere => 'Sign out everywhere';

  @override
  String get logoutScope =>
      'Every device using this account has to sign in again. Connected AI assistants and keys keep working.';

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
  String get unfavorite => 'Remove from saved';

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
  String get plainSource => 'Without formatting';

  @override
  String get renderFallback => 'This content is too long to format, so it’s shown as plain text';

  @override
  String privacyPurpose(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'external_ai': 'AI explanations',
      'external_tts': 'More natural voices',
      'diagnostics': 'Error reports',
      'research': 'Research',
      'other': 'Other use',
    });
    return '$_temp0';
  }

  @override
  String cachedAt(DateTime acquiredAt) {
    final intl.DateFormat acquiredAtDateFormat = intl.DateFormat.yMd(localeName);
    final String acquiredAtString = acquiredAtDateFormat.format(acquiredAt);

    return 'Saved $acquiredAtString';
  }

  @override
  String hitRate(double rate) {
    final intl.NumberFormat rateNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String rateString = rateNumberFormat.format(rate);

    return '$rateString';
  }

  @override
  String get networkError => 'Can’t reach the server. Check your connection and try again.';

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
  String get reauthentication => 'Please sign in again. The cards and answers saved on this device are still here.';

  @override
  String get revocationUnconfirmed =>
      'You’re signed out on this device, but the server couldn’t confirm it. Sign in and sign out again when you’re online to be sure.';

  @override
  String get localeEn => 'English';

  @override
  String get passwordTitle => 'Password and email';

  @override
  String get passwordEmail => 'Email';

  @override
  String get passwordCurrent => 'Current password';

  @override
  String get passwordNext => 'New password';

  @override
  String get passwordCode => 'Code from the email';

  @override
  String get passwordVerify => 'Send me a code';

  @override
  String get passwordResend => 'Send a new code';

  @override
  String get passwordConfirm => 'Verify email';

  @override
  String get passwordRequestReset => 'Email me a reset code';

  @override
  String get passwordReset => 'Set new password';

  @override
  String get passwordChange => 'Change password';

  @override
  String get passwordAccepted =>
      'If this email can be used, a code arrives within a few minutes. Asking again cancels the earlier code.';

  @override
  String get passwordResetAccepted =>
      'If this email was verified earlier, a code arrives within a few minutes. Asking again cancels the earlier code. If nothing comes, it was never verified: ask the person who runs the server to reset your password.';

  @override
  String get passwordVerified => 'Your email is verified and can reset your password.';

  @override
  String get passwordResetDone => 'Password updated. Sign in with the new one.';

  @override
  String get passwordError =>
      'That didn’t work. Check the password or code; the code may have expired. If the connection dropped while you changed it, try the new password first.';

  @override
  String get passwordNoPassword => 'This account has no password.';

  @override
  String get passwordNoMail => 'This server can’t send email. If you forget your password, ask the person who runs it.';

  @override
  String get passwordHint =>
      'Only a verified email can reset your password. Enter your current password, then the code we send.';

  @override
  String get diagnosticTitle => 'Send error reports';

  @override
  String get diagnosticDescription =>
      'Sends only the app version, platform and type of error, never your cards. Reports are linked to your account and deleted after 7 days.';

  @override
  String get diagnosticUnavailable => 'To turn this on, first confirm the policy, your age and region in Privacy.';

  @override
  String get diagnosticFailed => 'Couldn’t confirm this just now, so it is off.';

  @override
  String diagnosticPolicy(String version) {
    return 'Policy version $version';
  }

  @override
  String get diagnosticNotice => 'Privacy policy';

  @override
  String get diagnosticWithdraw => 'Withdraw my earlier consent';

  @override
  String get diagnosticRetry => 'Try again';

  @override
  String get contentTitle => 'My content';

  @override
  String get contentUnavailable => 'You need a newer server to write cards. Demo content can’t be saved.';

  @override
  String get contentCreate => 'New deck';

  @override
  String get contentStarter => 'Pick a ready-made deck';

  @override
  String get contentImport => 'Import a file';

  @override
  String get contentAgent => 'Let an AI assistant make it';

  @override
  String get contentAddCard => 'Add a card';

  @override
  String get contentDeckTitle => 'Name';

  @override
  String get contentDescription => 'Description (optional)';

  @override
  String get contentLanguage => 'Language';

  @override
  String get contentCreateAction => 'Create';

  @override
  String get contentRetry => 'Retry';

  @override
  String get contentMore => 'Load more';

  @override
  String get contentEditDeck => 'Edit deck details';

  @override
  String get contentEmpty => 'No decks yet. Write a few cards, import a word list or pick a ready-made deck.';

  @override
  String get contentPrivate => 'Nobody else sees a deck until you publish it.';

  @override
  String get contentStudy => 'Study';

  @override
  String get contentInstall => 'Add and study';

  @override
  String get contentImportHint =>
      'CSV or text from a spreadsheet, an Anki .apkg or a .json deck. Up to 4 MB for spreadsheets and text, 10 MB for Anki and 12 MB for .json.';

  @override
  String get contentImportDraft => 'Keep as drafts';

  @override
  String get contentImportPublish => 'Add to study';

  @override
  String get contentImportedCardsError => 'The deck was imported, but its cards didn’t load.';

  @override
  String contentAgentHint(String brand) {
    return 'First connect the assistant to $brand, then tell it which deck you want.';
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
  String get contentSaved => 'Saved';

  @override
  String get contentConflict =>
      'This was also changed somewhere else. What you typed is still here. Look at the other version, then choose which one to keep.';

  @override
  String get contentReload => 'Use the other version';

  @override
  String get contentReapply => 'Keep mine';

  @override
  String get contentRich =>
      'This card has pictures, code or other content. You can change its titles here, and the rest stays as it is.';

  @override
  String get contentOrigin => 'Source and credit';

  @override
  String get contentClaims => 'The author entered this. Nobody has checked it.';

  @override
  String get contentProvenance => 'Source links';

  @override
  String get contentAttribution => 'Who made it';

  @override
  String get contentRights => 'License or permission';

  @override
  String get contentReport => 'Report a problem';

  @override
  String get contentReportText => 'What’s wrong?';

  @override
  String get contentReportSent => 'The problem was recorded.';

  @override
  String get contentReports => 'Reported problems';

  @override
  String get contentHistory => 'Earlier versions';

  @override
  String get contentEvidenceMissing => 'That version wasn’t kept';

  @override
  String get contentCorrected => 'Fixed in version';

  @override
  String get contentCorrect => 'Fix it';

  @override
  String get contentCorrecting => 'Saving also marks the reported problem as fixed.';

  @override
  String get contentError => 'That didn’t work. Check what you entered and try again.';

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
  String get accessHint => 'If you see a device you don’t recognize, sign it out and change your password.';

  @override
  String get accessTokens => 'API keys';

  @override
  String get accessGrants => 'AI assistants';

  @override
  String get accessActive => 'Has access';

  @override
  String get accessRevoked => 'Removed';

  @override
  String get accessExpired => 'Expired';

  @override
  String get accessInactive => 'Not in use';

  @override
  String get accessUnknown => 'Status unknown';

  @override
  String get accessCurrent => 'This device';

  @override
  String get accessEmpty => 'Nothing here yet';

  @override
  String get accessRevoke => 'Remove';

  @override
  String get accessConfirm => 'Remove this access?';

  @override
  String get accessConfirmHint => 'It can no longer use your cards. You can connect it again later.';

  @override
  String get accessError => 'Couldn’t load or update this. Try again.';

  @override
  String get accessChanged => 'Your sign-in has changed. Go back and open this page again.';

  @override
  String get accessNext => 'Next page';

  @override
  String get accessRefresh => 'Refresh';

  @override
  String accessExpiry(String date) {
    return 'Until $date';
  }

  @override
  String accessAuthTime(String date) {
    return 'Signed in $date';
  }

  @override
  String get accessScopesLimited => 'Some of these no longer apply to your role';

  @override
  String accessScopes(String scopes) {
    return 'Can: $scopes';
  }

  @override
  String get libraryTitle => 'Library';

  @override
  String get reviewHistory => 'History';

  @override
  String get deliveryHistory => 'Upload history';

  @override
  String get librarySearch => 'Search your cards';

  @override
  String get libraryUnsupported => 'This server doesn’t have the library yet. Studying still works.';

  @override
  String get librarySyncError => 'That didn’t load. Check your connection and try again.';

  @override
  String get libraryEmpty => 'No cards yet. Write a few, or add a deck from the community.';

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
  String get learningControls => 'Study plan';

  @override
  String get retentionLabel => 'How much to remember';

  @override
  String get retentionHelp =>
      'Higher means more reviews and fewer forgotten cards. Lower means less to do each day. Applies from now on.';

  @override
  String get controlsUnavailable => 'Connect to your server to change the study plan.';

  @override
  String get controlsUnsaved => 'Couldn’t confirm that this was saved. Load it again before changing it.';

  @override
  String get controlsSaved => 'Saved';

  @override
  String get controlsSaving => 'Saving, please wait';

  @override
  String get controlsReload => 'Load again';

  @override
  String get controlsDefault => 'Use the recommended setting';

  @override
  String get hiddenCards => 'Hidden cards';

  @override
  String get hiddenEmpty => 'No hidden cards';

  @override
  String get suspendCard => 'Hide until I bring it back';

  @override
  String get buryCard => 'Hide for 24 hours';

  @override
  String get resumeCard => 'Bring back';

  @override
  String get hiddenSuspended => 'Hidden until you bring it back';

  @override
  String get hiddenBuried => 'Hidden for 24 hours';

  @override
  String get hiddenMore => 'Show more';

  @override
  String get hideChoice => 'Hide this card';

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
    return 'protocol $version';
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
  String get backgroundDefault => 'Sky';

  @override
  String get backgroundRose => 'Rose';

  @override
  String get backgroundOcean => 'Ocean';

  @override
  String get backgroundForest => 'Forest';

  @override
  String get backgroundImage => 'My photo';

  @override
  String get backgroundPick => 'Use my own photo';

  @override
  String get backgroundLocalOnly =>
      'Your photo stays on this device. It is removed when you pick another background, sign out or switch accounts.';

  @override
  String get backgroundDim => 'Darken';

  @override
  String get backgroundBlur => 'Blur';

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
  String get mcpHelpTitle => 'Connect an AI assistant (MCP)';

  @override
  String get mcpEndpoint => 'Server address';

  @override
  String get mcpClientHelp =>
      'In Claude, add it as a custom connector, or run a command above. In other apps, choose Streamable HTTP and OAuth. If asked for a client ID, get it from the person who runs the server. The server must be reachable from the internet.';

  @override
  String get mcpWorkspaceId => 'Workspace ID';

  @override
  String get mcpConsentHint =>
      'Sign in with your account password, paste the workspace ID into the form, and check the permissions before you agree. Switching workspace in the app later doesn’t move the assistant.';

  @override
  String get mcpUnconfirmed =>
      'This server doesn’t say whether you can choose a workspace. Check the one shown before you agree, or ask the person who runs it.';

  @override
  String get mcpClaude => 'Claude Code (Claude account connector)';

  @override
  String get mcpCli => 'Codex CLI (shell)';

  @override
  String get mcpCommunityPublishHelp =>
      'To prepare a public deck, the assistant needs your separate consent and the public name you set in Shared decks. The deck then waits there until you publish it.';

  @override
  String get mcpGrantHelp => 'See the assistants you connected';

  @override
  String get mcpNoInventory => 'Disconnect in the assistant’s own app, or ask the person who runs the server.';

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
  String get cardReportLicence => 'License or credit problem';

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
  String get communityReport => 'Report this deck';

  @override
  String get communityReason => 'What’s wrong with it?';

  @override
  String get communityDone => 'Saved';

  @override
  String get communityUnavailable => 'This feature is unavailable on this server.';

  @override
  String get communityEmpty => 'No public cards here yet.';

  @override
  String get communityAgent => 'Connect an AI assistant';

  @override
  String get communityCopy => 'Copy link';

  @override
  String get communityLinkCopied => 'Link copied';

  @override
  String get communityPublish => 'Publish a deck';

  @override
  String get communityName => 'Your public name';

  @override
  String get communityRights =>
      'I have the right to share these cards under CC BY-SA 4.0, and this server may store, show and distribute them.';

  @override
  String get communityCredits => 'Contributors and credits';

  @override
  String get communitySources => 'Sources (one per line)';

  @override
  String get communityChanges => 'Modifications';

  @override
  String get communityApprove => 'Publish';

  @override
  String get communityPending => 'Waiting for your OK';

  @override
  String get communityOmitted => 'Some cards have pictures, sound or extra details. Those parts stay private.';

  @override
  String get communityLanguage => 'Language';

  @override
  String get communityMore => 'Load more';

  @override
  String get communityPreview => 'Preview deck';

  @override
  String get communityDestination => 'Add to which workspace?';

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
  String get communityFollowingEmpty => 'Decks you follow are listed here, and you’ll see when there’s a new version.';

  @override
  String get communityDeckUnavailable => 'This deck is no longer available in the community.';

  @override
  String get communityNoSource => 'Every card in this deck is still a draft. Add cards to study first, then publish.';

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
  String get navigationMenu => 'More';

  @override
  String get navStudy => 'Study';

  @override
  String get navProfile => 'My space';

  @override
  String get navUnavailable => 'This server has no community.';

  @override
  String get settingsAccount => 'Account and data';

  @override
  String get cardTextSize => 'Card text size';

  @override
  String get cardTextSmaller => 'Smaller';

  @override
  String get cardTextStandard => 'Standard';

  @override
  String get cardTextLarger => 'Larger';

  @override
  String get settingsAppearance => 'Appearance';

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
      other: '$count cards practice $query',
      one: '1 card practices $query',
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
  String profileMetric(String metric, int count) {
    return '$metric $count';
  }

  @override
  String get studyPreviewJoinShort => 'Add';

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
    return 'Updated $updated, added $added, removed $archived, kept $keptLocal you edited.';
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
  String get communityDismissUpdate => 'Hide this notice';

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
  String previewViewAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'All $count cards', one: 'See the card');
    return '$_temp0';
  }

  @override
  String get previewSourceLicence => 'Source & license';

  @override
  String get previewDeckDescription => 'Deck description';

  @override
  String get previewOutcomeFallback => 'Try a card to see what you’ll learn.';

  @override
  String get previewMore => 'More';

  @override
  String get previewRetryFollowing => 'Retry loading follows';

  @override
  String get communityDiffTitle => 'What’s changing';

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
    return 'Removed: $count';
  }

  @override
  String communityDiffKeptCount(int count) {
    return 'Your edits kept: $count';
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
  String get communityDiffArchived => 'Removed · Leaves Study, review history is kept';

  @override
  String get communityDiffKept => 'Your version is kept, with its review history';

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
  String get listenMode => 'Read cards aloud';

  @override
  String get listenModeDescription => 'Says the front when a card opens, and the first example when you turn it over';

  @override
  String get pronunciationRate => 'Reading speed';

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
  String get pronunciationRecipient => 'The speech service is ElevenLabs.';

  @override
  String get pronunciationSettings => 'Text-to-speech settings';

  @override
  String get pronunciationUnavailable => 'Pronunciation is unavailable right now.';

  @override
  String get byoAiTitle => 'Use your own AI';

  @override
  String get byoAiEnable => 'Use my own AI service';

  @override
  String get byoAiSettingsHint =>
      'Explanations and examples come from the AI service you choose. Your phone connects to it directly, and it bills you. Any service that speaks the OpenAI format works.';

  @override
  String get byoAiBase => 'Service address';

  @override
  String get byoAiKey => 'Key';

  @override
  String get byoAiKeySaved => 'Saved. Leave blank to keep it';

  @override
  String get byoAiModel => 'Model';

  @override
  String get byoAiDailyCap => 'Most uses a day';

  @override
  String get byoAiCapHint => 'From 1 to 200, so the bill stays in check. Choosing a model and testing count too.';

  @override
  String get byoAiFetchModels => 'Choose a model from the list';

  @override
  String get byoAiTest => 'Test the connection';

  @override
  String get byoAiSave => 'Save';

  @override
  String get byoAiWithdraw => 'Stop using it';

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
      'Check the address, key, model and daily number. The address needs https, except for this device or your local network.';

  @override
  String get byoAiLimitReached => 'The daily AI request limit has been reached.';

  @override
  String get byoAiUnavailable => 'Your AI provider couldn’t return a result.';

  @override
  String get byoAiModelsUnavailable => 'Couldn’t fetch models. Enter a model ID manually and test the connection.';

  @override
  String get byoAiConnected => 'The connection works';

  @override
  String get byoAiSaved => 'Saved';

  @override
  String get byoAiWithdrawn => 'Your AI service is turned off';

  @override
  String get byoAiDeleted => 'Deleted';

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
  String get communityHiddenBlocked => 'Hidden decks and authors';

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
  String get communityDiscardProposal => 'Don’t publish';

  @override
  String get communityProposalDiscarded => 'Not published.';

  @override
  String get communityUnpublish => 'Stop sharing';

  @override
  String get communityUnpublishConfirm =>
      'People won’t be able to find or add this deck any more. Those who already added it keep their copy.';

  @override
  String get communityUnpublished => 'This deck is no longer public.';

  @override
  String get communityOwnerReports => 'Problems people reported';

  @override
  String get communityOwnerReportsEmpty => 'Nobody has reported a problem.';

  @override
  String communityReportedCard(int position, int version) {
    return 'Card $position · version $version';
  }

  @override
  String get contentDeleteCard => 'Delete card';

  @override
  String get contentDeleteCardConfirm => 'This deletes the card and its review progress for good.';

  @override
  String get contentCardDeleted => 'Card deleted';

  @override
  String get usageTitle => 'This month’s usage';

  @override
  String usagePeriod(String period) {
    return '$period';
  }

  @override
  String get usageTtsChars => 'Characters turned into speech';

  @override
  String get usageMcpCalls => 'AI assistant actions';

  @override
  String get usageCardWrites => 'Cards added or changed';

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
  String get usageUnavailable => 'Couldn’t load your usage.';

  @override
  String get contentChooseFile => 'Choose file';

  @override
  String get contentClearFile => 'Remove the file';

  @override
  String contentFileTooLarge(int megabytes) {
    return 'This file is larger than $megabytes MB, so it can’t be imported.';
  }

  @override
  String get contentFileUnsupported => 'Choose a .csv, .tsv, .txt, .apkg or .json file.';

  @override
  String get contentFileUnreadable => 'The file couldn’t be read. Try choosing it again.';

  @override
  String get contentExportFile => 'Save as a file';

  @override
  String get contentExported => 'The deck file is ready';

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
  String get dailyNewTitle => 'New cards a day';

  @override
  String get dailyNewHelp => 'Only limits cards you haven’t seen. A new day starts at 4 AM.';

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
  String get contentDeleteDeck => 'Delete deck';

  @override
  String contentDeleteDeckConfirm(String title) {
    return 'This deletes “$title”, all its cards and their review progress for good.';
  }

  @override
  String get contentDeckDeleted => 'Deck deleted';

  @override
  String get contentPaste => 'Paste a word list';

  @override
  String get contentPasteHint =>
      'One card per line, front first, then back. Put a dash, a colon, a tab or a space between two languages, for example “apple - 苹果” or “apple 苹果”. Q: and A: on separate lines work too.';

  @override
  String get contentPasteField => 'Word list';

  @override
  String contentPasteFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards found.',
      one: '$count card found.',
      zero: 'No cards found yet.',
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
      'No cards to study yet. Start with a ready-made deck, find one in the community, or write your own.';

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
    return 'Next cards: $when';
  }

  @override
  String get studyNextDueTomorrow => 'Next cards: tomorrow';

  @override
  String get studyPractice => 'Keep practicing';

  @override
  String get studyPracticeHint => 'Practice covers cards that aren’t due yet, and your answers still count.';

  @override
  String get practiceDone => 'You’ve practiced every card';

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
  String get catalogSelect => 'Pick several to add';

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
  String get backupHint => 'Keep a copy, or move to another server';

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
  String get contentImportJson => 'Paste JSON instead';

  @override
  String get contentLanguageCode => 'Language code, such as en-US';

  @override
  String get contentTwoWay => 'Study both ways';

  @override
  String get contentTwoWayHint => 'Adds a second card that shows the back first.';

  @override
  String get contentSaveAnother => 'Save and next';

  @override
  String get contentSavedNext => 'Saved. Here’s the next card.';

  @override
  String contentPasteSplit(int decks, int count) {
    return 'They’ll be split into $decks decks of up to $count cards.';
  }

  @override
  String get sharedDecksTitle => 'Shared decks';

  @override
  String get sharedDecksPublic => 'Everyone can find these';

  @override
  String get sharedDecksEmpty => 'You haven’t shared a deck yet. When you do, others can find it and learn with it.';

  @override
  String get publishIntro =>
      'Anyone in the community will be able to find, study and copy this deck. Your own progress stays private.';

  @override
  String get publishDeck => 'Deck';

  @override
  String get publishDeckMissing => 'Choose a deck first.';

  @override
  String get publishNoDecks => 'You don’t have a deck to publish yet. Create one in My content and add a few cards.';

  @override
  String get publishAlreadyPublic => 'Already public';

  @override
  String publishTooMany(int limit, int count) {
    return 'A public deck can hold $limit cards. This one has $count, so the first $limit will be published.';
  }

  @override
  String publishDraftsStay(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count drafts won’t be published.',
      one: '$count draft won’t be published.',
    );
    return '$_temp0';
  }

  @override
  String get publishUpdateTitle => 'Update your public deck';

  @override
  String publishUpdateHint(int version) {
    return 'This deck is already public (version $version). Publishing updates it, so there won’t be a second copy.';
  }

  @override
  String get publishUpdateAction => 'Update';

  @override
  String get publishNameHint => 'Shown next to the deck. Nobody sees your account name or email.';

  @override
  String get publishNameMissing => 'Enter a public name.';

  @override
  String get publishOrigin => 'Where are these cards from?';

  @override
  String get publishOriginMine => 'I wrote them myself';

  @override
  String get publishOriginOthers => 'I used someone else’s material';

  @override
  String get publishOriginOthersHint => 'A textbook, a website or another deck, for example';

  @override
  String get publishOriginMissing => 'Pick one so people know where the cards come from.';

  @override
  String get publishSourcesHint => 'A title, link or author';

  @override
  String get publishSourcesMissing => 'Add at least one source.';

  @override
  String publishOwnSource(String name) {
    return 'Written by $name';
  }

  @override
  String get publishContinue => 'Preview';

  @override
  String get publishReviewTitle => 'Check before publishing';

  @override
  String publishBy(String name) {
    return 'By $name';
  }

  @override
  String get publishChangesLabel => 'Changes';

  @override
  String get publishLicence => 'Others may copy and change them if they credit you and share the result the same way.';

  @override
  String get publishRightsMissing => 'Tick this to publish.';

  @override
  String publishPreparedBy(String client) {
    return 'Prepared by $client';
  }

  @override
  String get publishDiscardTitle => 'Don’t publish this deck?';

  @override
  String get publishDiscardMessage => 'This prepared version is deleted. Your own deck stays as it is.';

  @override
  String get publishDoneTitle => 'Your deck is public';

  @override
  String get publishUpdatedTitle => 'Your public deck is updated';

  @override
  String publishDoneHint(String title) {
    return 'Everyone can now find “$title” in the community.';
  }

  @override
  String get publishOpen => 'See it in the community';

  @override
  String get publishRefused =>
      'The server didn’t accept this deck. Check that the sources and name don’t contain private links or IDs, then try again.';

  @override
  String get publishChanged => 'The deck has just changed. Go back and preview it again.';

  @override
  String get doneAction => 'Done';

  @override
  String get unsavedTitle => 'Discard your changes?';

  @override
  String get unsavedMessage => 'If you leave now, what you entered is lost.';

  @override
  String get unsavedDiscard => 'Discard';

  @override
  String get unsavedKeep => 'Keep editing';

  @override
  String get publishCredits => 'People to credit (optional)';

  @override
  String get publishChanges => 'What changed (optional)';

  @override
  String get settingsStudy => 'Study';

  @override
  String get settingsSound => 'Sound';

  @override
  String get settingsCommunity => 'Community';

  @override
  String get settingsMore => 'More';

  @override
  String get settingsLicences => 'Open-source licenses';

  @override
  String get settingsAdvancedHint => 'AI keys, connected apps, server and troubleshooting';

  @override
  String get settingOn => 'On';

  @override
  String get settingOff => 'Off';

  @override
  String get learningControlsHint => 'New cards, reviews and hidden cards';

  @override
  String studyPlanLimit(int count) {
    return '$count new a day';
  }

  @override
  String get studyPlanNoLimit => 'No daily limit';

  @override
  String get muteAllHint => 'No music and no reading aloud';

  @override
  String get communityShow => 'Show the community';

  @override
  String get communityShowHint => 'Turn this off to see only your own cards. Decks you added stay';

  @override
  String get backgroundChange => 'Choose another photo';

  @override
  String get accountHint => 'Sign-in, devices and your data';

  @override
  String get accountSignIn => 'Sign-in';

  @override
  String get accountData => 'Your data';

  @override
  String get backupSaveHint => 'Puts all your decks and progress in one file';

  @override
  String get backupRestoreHint => 'Brings decks and progress back from a file';

  @override
  String get privacyHint => 'What is shared, and your choices';

  @override
  String get signOut => 'Sign out';

  @override
  String signOutTitle(String action) {
    return '$action?';
  }

  @override
  String get signOutMessage =>
      'Your cards and progress are kept on the server. Sign in with your email and password to continue.';

  @override
  String get leaveDemo => 'Leave the demo';

  @override
  String get disconnectServer => 'Disconnect';

  @override
  String get disconnectMessage => 'Your cards and progress are kept on the server. Enter its address to connect again.';

  @override
  String get changeServerTitle => 'Use a different server?';

  @override
  String get changeServerAction => 'Use a different server';

  @override
  String get changeServerHint => 'Signs you out first, then asks for the new address';

  @override
  String get advancedAi => 'AI';

  @override
  String get advancedTroubleshooting => 'Troubleshooting';

  @override
  String get byoAiHint => 'Explanations and examples with your own key';

  @override
  String get mcpHint => 'Let Claude or Codex make cards for you';

  @override
  String serverVersion(String version) {
    return 'Version $version';
  }

  @override
  String get usageHint => 'The server may set a limit for each account. Counts start again every month.';

  @override
  String get retentionTitle => 'How often to review';

  @override
  String get hiddenHint => 'You can hide a card from More while studying. Hidden cards show up here.';

  @override
  String resumeCardNamed(String title) {
    return 'Bring back: $title';
  }

  @override
  String get notLinked => 'Not connected';

  @override
  String get exportHint => 'Account details, study history and settings';

  @override
  String get workspaceExportHint => 'All decks and files in this workspace';

  @override
  String get workspaceSection => 'Workspace';

  @override
  String get workspaceHint =>
      'A workspace is where people share cards. If you study on your own, you can ignore these.';

  @override
  String get workspaceSwitch => 'Switch workspace';

  @override
  String get leaveWorkspaceTitle => 'Leave this workspace?';

  @override
  String get leaveWorkspaceWarning =>
      'Your progress in this workspace is deleted and can’t be restored. Shared cards stay for the other members.';

  @override
  String get deleteWorkspaceTitle => 'Delete this workspace?';

  @override
  String get deleteWorkspaceWarning => 'Every card and file in it is deleted for all members. This can’t be undone.';

  @override
  String get closeAccountTitle => 'Delete your account?';

  @override
  String get closeAccountWarning =>
      'Your account is deleted from this server, with your progress and the cards only you use in every workspace. This can’t be undone. Signing up again with the same email starts a new, empty account.\n\nTo keep your cards and progress, save a backup first.';

  @override
  String closeAccountWorkspaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count workspaces that only you use are deleted too.',
      one: '$count workspace that only you use is deleted too.',
    );
    return '$_temp0';
  }

  @override
  String get logoutEverywhereTitle => 'Sign out everywhere?';

  @override
  String get accessDevicesTitle => 'Signed-in devices';

  @override
  String get accessAppsTitle => 'Connected apps and keys';

  @override
  String get accessAppsHint => 'See or remove apps that can use your cards';

  @override
  String get accessAppsIntro =>
      'These apps and keys can use your cards. Remove any you don’t recognize or no longer use.';

  @override
  String get accessDevice => 'Device';

  @override
  String get accessApp => 'App';

  @override
  String get accessSignOut => 'Sign out';

  @override
  String get accessSignOutTitle => 'Sign this device out?';

  @override
  String get accessSignOutHint => 'That device has to sign in again to continue.';

  @override
  String get accessCurrentHint => 'This is the device you are using. You’ll have to sign in again.';

  @override
  String accessScope(String scope) {
    String _temp0 = intl.Intl.selectLogic(scope, {
      'content_read': 'see your cards',
      'content_write': 'add and change cards',
      'feed_read': 'see what you study',
      'feedback_write': 'record answers',
      'media_read': 'see pictures and sound',
      'media_write': 'add pictures and sound',
      'tts_generate': 'make speech',
      'community_publish': 'propose public decks',
      'other': 'other actions',
    });
    return '$_temp0';
  }

  @override
  String get listSeparator => ', ';

  @override
  String get passwordResetTitle => 'Forgot password';

  @override
  String get passwordChangeTitle => 'Change password';

  @override
  String get passwordChangeHint => 'Afterwards every device, AI assistant and key has to sign in or connect again.';

  @override
  String get passwordForgotTitle => 'Reset it by email';

  @override
  String get passwordForgotHint =>
      'Only an email you verified earlier gets a code, and it works for 30 minutes. Afterwards every device, AI assistant and key has to sign in or connect again.';

  @override
  String get passwordVerifyTitle => 'Verify your email';

  @override
  String get privacyAgreements => 'Policy and terms';

  @override
  String privacyVersion(String version) {
    return 'Version $version';
  }

  @override
  String get privacyAgeQuestion => 'Your age';

  @override
  String get privacyPurposes => 'What may be shared with other services';

  @override
  String privacyPurposeHint(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'external_ai': 'Sends the card, your question and its language to an outside AI service',
      'external_tts': 'Sends the text to read to an outside speech service',
      'diagnostics': 'Sends technical details when something goes wrong, never your cards',
      'research': 'Described in the privacy policy',
      'other': 'You can only turn this off',
    });
    return '$_temp0';
  }

  @override
  String get privacyGateHint => 'Before you start studying, confirm the points below.';

  @override
  String get mcpIntro => 'Once connected, an AI assistant can create, organize and change cards when you ask it to.';

  @override
  String get mcpStepConnect => '1. Add this address';

  @override
  String get mcpStepSignIn => '2. Sign in from the browser';

  @override
  String get mcpStepManage => '3. Check or remove it any time';

  @override
  String get byoAiProvider => 'AI service';

  @override
  String get byoAiBaseHint => 'Often called the base URL in its documentation';

  @override
  String get byoAiKeyHint => 'Create it on the service’s website. It stays on this device';

  @override
  String get byoAiWithdrawHint => 'Nothing more is sent to it. Your key is kept';

  @override
  String get byoAiDeleteTitle => 'Delete the key and settings?';

  @override
  String get byoAiDeleteMessage => 'You’ll have to enter them again to use it.';

  @override
  String get privacyNoPolicy =>
      'This server has no privacy policy, so outside AI and speech services stay off. Ask the person who runs it if you have questions.';

  @override
  String get saveAction => 'Save';

  @override
  String get publicNameUnset => 'Not set yet';

  @override
  String get contentAdd => 'Add a deck';

  @override
  String get contentCreateHint => 'Write the cards yourself';

  @override
  String get contentPasteShort => 'One card on each line';

  @override
  String get contentImportShort => 'A spreadsheet, Anki or a Memoswish deck';

  @override
  String get contentStarterHint => 'Add one and start right away';

  @override
  String get contentAgentShort => 'With your own Claude or Codex';

  @override
  String get contentAgentSteps => 'The steps the assistant uses';

  @override
  String get contentCards => 'Cards';

  @override
  String get contentDeckEmpty => 'This deck has no cards yet.';

  @override
  String get contentCardsError => 'The cards didn’t load.';

  @override
  String get contentPublishDeck => 'Publish to the community';

  @override
  String get contentDeckTitleMissing => 'Give the deck a name.';

  @override
  String get contentEditCard => 'Edit card';

  @override
  String get contentCard => 'Card';

  @override
  String get contentFrontMissing => 'Write the front first.';

  @override
  String get contentStudyCard => 'Study this card';

  @override
  String get contentStudyCardOff => 'Kept as a draft, so it won’t come up in Study';

  @override
  String get contentImportJsonField => 'Deck JSON';

  @override
  String get contentPastePreview => 'Your cards will look like this';

  @override
  String get contentServerVersion => 'The other version';

  @override
  String get contentFormatError => 'This isn’t a deck Memoswish can read. Check the file or the text.';

  @override
  String get contentOriginHint => 'Fill this in if you used someone else’s material';

  @override
  String get contentProvenanceHint => 'One per line, starting with https://, up to 8';

  @override
  String get contentReportSend => 'Send';

  @override
  String get contentReportsEmpty => 'Nobody has reported a problem.';

  @override
  String get contentHistoryEmpty => 'There are no earlier versions.';

  @override
  String get mcpHelpEntryHint => 'The address and the steps';

  @override
  String get deliveryEmpty => 'Nothing has been sent yet.';

  @override
  String get libraryAll => 'All cards';

  @override
  String get librarySaveError => 'Not synced yet. It’ll try again when you’re online.';

  @override
  String get libraryNoMatch => 'No cards match.';

  @override
  String get librarySavedEmpty => 'Tap Save while you study and the card shows up here.';

  @override
  String get libraryHistoryEmpty => 'Cards you’ve reviewed show up here.';

  @override
  String get catalogOwn => 'Yours · Study';

  @override
  String get communityFindDecks => 'Find decks';

  @override
  String get communityHideHint => 'You won’t see it in the community any more.';

  @override
  String get communityBlockHint => 'You won’t see any decks by this person.';

  @override
  String get communityHidden => 'Hidden. You can undo this in Settings, under Hidden decks and authors.';

  @override
  String get communityReported => 'Reported. Someone will look at it.';

  @override
  String get suspendCardHint => 'Bring it back in Settings, under Hidden cards';

  @override
  String get buryCardHint => 'It comes back by itself';

  @override
  String get studyListHint => 'Switch a deck off to leave it out of All decks.';

  @override
  String get communityDeck => 'Deck';

  @override
  String get communitySwipe => 'Swipe through single cards';

  @override
  String get emailExample => 'name@example.com';

  @override
  String get contentPasteExample => 'apple - manzana\nbread - pan';

  @override
  String get contentDeckTitleExample => 'For example: Kitchen words';

  @override
  String get serverUrlHelp => 'Ask the person who runs your server if you don’t know it';

  @override
  String get serverUrlInvalid => 'That isn’t an address. It looks like learn.example.com.';

  @override
  String get communityNeedsServer => 'Sign in to a server to see the decks people share.';

  @override
  String get guestAfterSignIn => 'After you sign in';

  @override
  String get communityTurnedOff => 'You turned the community off in Settings.';

  @override
  String get emptyAccountWarning =>
      'Your sign-in is deleted from this server. You can sign up again with the same email, but that starts a new, empty account.';

  @override
  String get unlinkError =>
      'That didn’t work. Try again, or sign in again first. The last way to sign in can’t be disconnected.';

  @override
  String get closeSharedError => 'Other people use this workspace too. Delete the workspace first, then your account.';

  @override
  String get leaveOwnerError => 'A workspace needs an owner, so you can’t leave this one. You can delete it instead.';

  @override
  String get contentGone => 'This was deleted, perhaps on another device. Copy anything you still need, then go back.';

  @override
  String get studyGuideTitle => 'How studying works';

  @override
  String get studyGuideBody =>
      'Tap the card to see the answer, then tap Got it or Forgot. Swiping up counts as Got it. Memoswish then picks the day the card comes back.';

  @override
  String get studyGuideDone => 'OK';

  @override
  String reviewPaceTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards are waiting',
      one: '$count card is waiting',
    );
    return '$_temp0';
  }

  @override
  String get reviewPaceBody =>
      'Take a few a day, starting with the ones you remember best. New cards wait until you’ve caught up.';

  @override
  String get reviewPaceQuestion => 'How many reviews a day?';

  @override
  String get reviewPaceAll => 'All of them now';

  @override
  String get reviewPaceAllHint => 'No daily limit';

  @override
  String newPaceTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new cards are ready',
      one: '$count new card is ready',
    );
    return '$_temp0';
  }

  @override
  String get newPaceBody =>
      'Each new card comes back for review over the next days, so a few a day is easier to keep up.';

  @override
  String get newPaceQuestion => 'How many new cards a day?';

  @override
  String get paceChoose => 'Choose a pace';

  @override
  String paceADay(int count) {
    return '$count a day';
  }

  @override
  String paceDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Caught up in about $days days',
      one: 'Caught up in about $days day',
    );
    return '$_temp0';
  }

  @override
  String get studyPortionDone => 'Today’s reviews are done';

  @override
  String studyPortionLater(int count, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more are waiting',
      one: '$count more is waiting',
    );
    String _temp1 = intl.Intl.pluralLogic(days, locale: localeName, other: '$days days', one: '$days day');
    return '$_temp0, about $_temp1 at this pace';
  }

  @override
  String studyPortionMore(int count) {
    return 'Study $count more';
  }

  @override
  String get dailyReviewTitle => 'Reviews a day';

  @override
  String get dailyReviewHelp =>
      'When more cards are waiting, the ones you remember best come first and new cards wait until you’ve caught up. Applies on this device.';

  @override
  String ankiImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards imported.',
      one: '$count card imported.',
    );
    return '$_temp0';
  }

  @override
  String ankiImportedParts(int count, int decks) {
    return '$count cards imported into $decks decks of up to 500.';
  }

  @override
  String ankiProgressKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count keep their Anki progress.',
      one: '$count keeps its Anki progress.',
    );
    return '$_temp0';
  }

  @override
  String ankiSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count were left out because they can’t be shown here.',
      one: '$count was left out because it can’t be shown here.',
    );
    return '$_temp0';
  }

  @override
  String get ankiNoSound => 'Sound isn’t imported.';

  @override
  String ankiImportPart(int part, int parts) {
    return 'Importing part $part of $parts…';
  }

  @override
  String get ankiNeedsOlderFormat =>
      'Your server can’t read this Anki file yet. In Anki, export it again with “Support older Anki versions” ticked, or update the server.';

  @override
  String get ankiTooMany => 'This Anki file has too many cards. Export one deck at a time from Anki.';

  @override
  String get ankiTooNew =>
      'This Anki file comes from a newer version of Anki. In Anki, export it again with “Support older Anki versions” ticked.';

  @override
  String get ankiNoCards => 'There are no cards in this Anki file that can be shown here.';

  @override
  String get contentListTarget => 'Add to';

  @override
  String get contentAddList => 'Add a list of cards';

  @override
  String contentListAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards added.',
      one: '1 card added.',
      zero: 'No new cards.',
    );
    return '$_temp0';
  }

  @override
  String contentListSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count were already in the deck.',
      one: '1 was already in the deck.',
    );
    return '$_temp0';
  }

  @override
  String get contentListOnly => 'Choose a .csv, .tsv or .txt file. Anki and .json files are imported as a new deck.';

  @override
  String get contentListFileHint => 'CSV, TSV or text, up to 4 MB';

  @override
  String get contentDeckSearch => 'Search this deck';

  @override
  String get contentMove => 'Move to another deck';

  @override
  String contentMoved(String deck) {
    return 'Moved to $deck';
  }

  @override
  String get contentMoveNone => 'You have no other deck yet.';

  @override
  String get contentExportSheet => 'Save as a spreadsheet';

  @override
  String get contentExportSheetHint => 'A CSV file for Excel or Google Sheets';

  @override
  String get contentRestore => 'Use this version';

  @override
  String get contentRestored => 'Earlier version filled in. Save to keep it.';

  @override
  String get contentOpenDeck => 'Open its deck';

  @override
  String get closeAccountEach => 'A backup holds only the workspace you have open, so make one for each.';

  @override
  String get closeAccountBackup => 'Back up first';

  @override
  String get contentExportTooBig =>
      'This deck is too big for one deck file, which holds up to 500 cards and 8 MB of pictures and sound. Save it as a spreadsheet, or use Back up or move in Settings.';

  @override
  String get recallRemembered => 'Got it';

  @override
  String get recallRememberedAction => 'I remembered this';

  @override
  String get flipToFront => 'Flip back to the question';

  @override
  String cardOftenForgotten(int count) {
    return 'You’ve forgotten this card $count times. A shorter question, or an example of your own, usually helps.';
  }

  @override
  String get contentStarterOther => 'In other languages';

  @override
  String get demoEnd => 'That’s the end of the demo';

  @override
  String get demoEndBody =>
      'Sign in or connect to a server to study ready-made decks or your own cards. Memoswish then brings each card back on the right day.';

  @override
  String get demoRestart => 'Start again';

  @override
  String get communityFollowed => 'Followed. New versions show up under Following.';

  @override
  String get communityUnfollowed => 'You no longer follow this deck.';

  @override
  String get practiceOpen => 'Write and say the words';

  @override
  String get practiceTitle => 'Write and say';

  @override
  String practiceWords(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count words', one: '1 word');
    return '$_temp0';
  }

  @override
  String get practiceDictation => 'Dictation';

  @override
  String get practiceDictationHint => 'Hear a word and write it by hand';

  @override
  String get practiceSpeaking => 'Say it aloud';

  @override
  String get practiceSpeakingHint => 'Say a word and see which sounds were off';

  @override
  String get practiceLanguage => 'Language of the words';

  @override
  String get practiceLanguageAuto => 'As marked on the cards';

  @override
  String get practiceEmptyTitle => 'No words to practice here';

  @override
  String get practiceEmpty =>
      'Dictation and speaking use cards with a word in the language you are learning on one side. If this deck has them, choose that language below.';

  @override
  String get practiceNote =>
      'Your handwriting and your voice are checked on this phone. Nothing is saved or sent. Practice does not change when cards come back.';

  @override
  String practiceProgress(int index, int total) {
    return '$index of $total';
  }

  @override
  String get practiceNext => 'Next';

  @override
  String get practiceFinish => 'See how it went';

  @override
  String get practiceCompare => 'Compare it yourself';

  @override
  String get practiceSkip => 'Skip';

  @override
  String get practiceNotYet => 'Not yet';

  @override
  String get practiceSelfRight => 'I got it';

  @override
  String practiceSomeRight(int right, int total) {
    return '$right of $total right';
  }

  @override
  String practiceAllRight(int total) {
    String _temp0 = intl.Intl.pluralLogic(total, locale: localeName, other: 'All $total right', one: 'Right!');
    return '$_temp0';
  }

  @override
  String practiceRepeat(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Practice those $count again',
      one: 'Practice that one again',
    );
    return '$_temp0';
  }

  @override
  String practiceMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count more words', one: '1 more word');
    return '$_temp0';
  }

  @override
  String get practiceClose => 'Done';

  @override
  String get practiceSoundOff => 'Sound is off in the app, so you will not hear the word.';

  @override
  String get practiceSoundOn => 'Turn sound on';

  @override
  String practiceNoVoice(String language) {
    return 'This phone cannot read $language aloud.';
  }

  @override
  String get practiceWriteWord => 'Write this word';

  @override
  String get practiceSayWord => 'Say this word';

  @override
  String get dictationListen => 'Listen, then write it';

  @override
  String get dictationFromMeaning => 'Write the word for this';

  @override
  String get dictationCopy => 'Take a good look. It hides once you start writing';

  @override
  String get dictationReplay => 'Play again';

  @override
  String get dictationSlow => 'Slower';

  @override
  String get dictationBoard => 'Whiteboard';

  @override
  String get dictationBoardHint => 'Write here';

  @override
  String get dictationUndo => 'Undo the last stroke';

  @override
  String get dictationClear => 'Wipe the board';

  @override
  String get dictationCheck => 'Check';

  @override
  String get dictationReveal => 'Show me';

  @override
  String get dictationType => 'Type instead';

  @override
  String get dictationHand => 'Write by hand';

  @override
  String get dictationTypeLabel => 'Your answer';

  @override
  String get dictationRight => 'Right';

  @override
  String get dictationWrong => 'Have another look';

  @override
  String get dictationAnswer => 'Answer';

  @override
  String dictationRead(String text) {
    return 'It reads “$text”';
  }

  @override
  String get dictationUnread => 'I could not read that.';

  @override
  String get dictationMine => 'I wrote it right';

  @override
  String get dictationAgain => 'Write it again';

  @override
  String get speakingStart => 'Tap and speak';

  @override
  String get speakingStop => 'Done speaking';

  @override
  String get speakingListening => 'Listening';

  @override
  String get speakingChecking => 'Checking';

  @override
  String get speakingExample => 'Example';

  @override
  String get speakingMine => 'My voice';

  @override
  String get speakingAgain => 'Say it again';

  @override
  String get speakingGood => 'Every sound was right';

  @override
  String get speakingClose => 'Nearly. Look at the marked sounds';

  @override
  String get speakingDifferent => 'That sounded like another word';

  @override
  String get speakingUnheard => 'I did not catch that. Try a little closer to the phone.';

  @override
  String speakingHeard(String sound) {
    return 'like $sound';
  }

  @override
  String get speakingMissing => 'not heard';

  @override
  String speakingTone(String expected, String heard) {
    String _temp0 = intl.Intl.selectLogic(expected, {'0': 'the neutral tone', 'other': 'tone $expected'});
    String _temp1 = intl.Intl.selectLogic(heard, {'0': 'the neutral tone', 'other': 'tone $heard'});
    return 'Say $_temp0. It sounded like $_temp1';
  }

  @override
  String get speakingScope => 'This checks which sounds you said, not your accent.';

  @override
  String get speakingByEar => 'The phone cannot check this one yet. Play the example and your own voice and compare.';

  @override
  String get speakingByEarAlone =>
      'The phone cannot check this one yet and has no example of it. Play your own voice and compare it with the card.';

  @override
  String get speakingDenied => 'Without the microphone the app cannot hear you.';

  @override
  String get speakingAllow => 'Open settings';

  @override
  String get speakingNoMic => 'The microphone is not available right now. Another app may be using it.';
}
