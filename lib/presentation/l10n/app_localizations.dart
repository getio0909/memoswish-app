import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('zh')];

  /// 启动时显示本机快照卡片的状态
  ///
  /// In zh, this message translates to:
  /// **'本机卡片'**
  String get startupSavedCard;

  /// 当前隐私政策无法验证时的学习状态
  ///
  /// In zh, this message translates to:
  /// **'暂时无法确认当前政策'**
  String get startupPolicyUnavailable;

  /// 界面文案 privacyTitle
  ///
  /// In zh, this message translates to:
  /// **'隐私'**
  String get privacyTitle;

  /// 界面文案 privacyPolicy
  ///
  /// In zh, this message translates to:
  /// **'隐私政策'**
  String get privacyPolicy;

  /// 界面文案 privacyTerms
  ///
  /// In zh, this message translates to:
  /// **'服务条款'**
  String get privacyTerms;

  /// 界面文案 privacyStartLearning
  ///
  /// In zh, this message translates to:
  /// **'开始学习'**
  String get privacyStartLearning;

  /// 界面文案 privacyUnavailable
  ///
  /// In zh, this message translates to:
  /// **'无法获取当前政策，请联网重试；尚未提交任何隐私选择。'**
  String get privacyUnavailable;

  /// 界面文案 privacyLinkFailed
  ///
  /// In zh, this message translates to:
  /// **'打不开这个页面，请稍后再试。'**
  String get privacyLinkFailed;

  /// 界面文案 privacyUnsupported
  ///
  /// In zh, this message translates to:
  /// **'这台服务器没有隐私选项。有疑问请联系管理员。'**
  String get privacyUnsupported;

  /// 界面文案 privacyNoticeChoice
  ///
  /// In zh, this message translates to:
  /// **'我已阅读隐私政策'**
  String get privacyNoticeChoice;

  /// 界面文案 privacyTermsChoice
  ///
  /// In zh, this message translates to:
  /// **'我同意服务条款'**
  String get privacyTermsChoice;

  /// 界面文案 privacyAge
  ///
  /// In zh, this message translates to:
  /// **'年龄和地区'**
  String get privacyAge;

  /// 界面文案 privacyRegion
  ///
  /// In zh, this message translates to:
  /// **'所在地区'**
  String get privacyRegion;

  /// 界面文案 privacyOtherRegion
  ///
  /// In zh, this message translates to:
  /// **'其他或不确定'**
  String get privacyOtherRegion;

  /// 界面文案 privacyAdult
  ///
  /// In zh, this message translates to:
  /// **'我已成年'**
  String get privacyAdult;

  /// 界面文案 privacyUnderage
  ///
  /// In zh, this message translates to:
  /// **'我未成年'**
  String get privacyUnderage;

  /// 界面文案 privacyUnknownAge
  ///
  /// In zh, this message translates to:
  /// **'不说明'**
  String get privacyUnknownAge;

  /// 界面文案 privacyAgeHint
  ///
  /// In zh, this message translates to:
  /// **'由你自己填写，只用来判断能否在这里学习。'**
  String get privacyAgeHint;

  /// 界面文案 privacyAgeSave
  ///
  /// In zh, this message translates to:
  /// **'保存年龄和地区'**
  String get privacyAgeSave;

  /// 界面文案 privacyRouteBlocked
  ///
  /// In zh, this message translates to:
  /// **'按目前的选择，还不能在这台服务器上学习。你仍可以体验演示，或导出、删除自己的数据。'**
  String get privacyRouteBlocked;

  /// 注册时政策版本已变化
  ///
  /// In zh, this message translates to:
  /// **'政策已更新。请查看当前版本，重新确认后再注册。'**
  String get registrationPolicyChanged;

  /// 界面文案 privacyRegistrationClosed
  ///
  /// In zh, this message translates to:
  /// **'此服务器尚未开放自助注册，请联系运营方。'**
  String get privacyRegistrationClosed;

  /// 界面文案 privacyTransfer
  ///
  /// In zh, this message translates to:
  /// **'每一项都可以随时关闭，关闭后不再发送新的内容；已经发出的内容无法收回。这些选择只对当前工作区有效。接收方、所在地区和保存时间见隐私政策。'**
  String get privacyTransfer;

  /// 界面文案 privacySaveFailed
  ///
  /// In zh, this message translates to:
  /// **'没能读取或保存你的选择。请重试，再看看保存了什么。'**
  String get privacySaveFailed;

  /// 界面文案 privacyOldPurpose
  ///
  /// In zh, this message translates to:
  /// **'你同意的是旧版政策。关闭后再打开，表示同意新版。'**
  String get privacyOldPurpose;

  /// 界面文案 privacyRefresh
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get privacyRefresh;

  /// 界面文案 privacyRights
  ///
  /// In zh, this message translates to:
  /// **'管理账号，下载或删除数据'**
  String get privacyRights;

  /// 界面文案 privacyHeuristic
  ///
  /// In zh, this message translates to:
  /// **'这些要点由内置规则整理，未经教师审核，可能有误。'**
  String get privacyHeuristic;

  /// 服务器返回内置要点时提示可能已向外部 AI 服务发送数据
  ///
  /// In zh, this message translates to:
  /// **'如果服务器之前尝试使用外部 AI 服务，可能已经向该服务发送了数据。'**
  String get privacyHeuristicExternalFallback;

  /// 界面文案 startupUnavailable
  ///
  /// In zh, this message translates to:
  /// **'启动失败，请检查应用安装和安全存储后重试'**
  String get startupUnavailable;

  /// 界面文案 oldestHistory
  ///
  /// In zh, this message translates to:
  /// **'已到达本次保留历史的起点'**
  String get oldestHistory;

  /// 界面文案 resumeAudio
  ///
  /// In zh, this message translates to:
  /// **'继续播放声音'**
  String get resumeAudio;

  /// 界面文案 audioInterrupted
  ///
  /// In zh, this message translates to:
  /// **'声音已暂停。'**
  String get audioInterrupted;

  /// 界面文案 appName
  ///
  /// In zh, this message translates to:
  /// **'Memoswish'**
  String get appName;

  /// 界面文案 brand
  ///
  /// In zh, this message translates to:
  /// **'Memoswish'**
  String get brand;

  /// 界面文案 slogan
  ///
  /// In zh, this message translates to:
  /// **'刷着刷着就学会'**
  String get slogan;

  /// 界面文案 serverUrl
  ///
  /// In zh, this message translates to:
  /// **'服务器地址'**
  String get serverUrl;

  /// 界面文案 serverUrlHint
  ///
  /// In zh, this message translates to:
  /// **'例如 learn.example.com'**
  String get serverUrlHint;

  /// 界面文案 connect
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get connect;

  /// 界面文案 email
  ///
  /// In zh, this message translates to:
  /// **'邮箱'**
  String get email;

  /// 界面文案 password
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get password;

  /// 界面文案 login
  ///
  /// In zh, this message translates to:
  /// **'登录'**
  String get login;

  /// 界面文案 register
  ///
  /// In zh, this message translates to:
  /// **'注册'**
  String get register;

  /// 界面文案 switchToRegister
  ///
  /// In zh, this message translates to:
  /// **'注册新账号'**
  String get switchToRegister;

  /// 界面文案 switchToLogin
  ///
  /// In zh, this message translates to:
  /// **'我已有账号'**
  String get switchToLogin;

  /// 界面文案 displayName
  ///
  /// In zh, this message translates to:
  /// **'你的称呼'**
  String get displayName;

  /// 界面文案 connecting
  ///
  /// In zh, this message translates to:
  /// **'正在连接…'**
  String get connecting;

  /// 界面文案 changeServer
  ///
  /// In zh, this message translates to:
  /// **'更换服务器'**
  String get changeServer;

  /// 界面文案 loading
  ///
  /// In zh, this message translates to:
  /// **'正在为你准备卡片…'**
  String get loading;

  /// 界面文案 retry
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// 界面文案 flip
  ///
  /// In zh, this message translates to:
  /// **'翻转'**
  String get flip;

  /// 界面文案 favorite
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get favorite;

  /// 界面文案 mute
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get mute;

  /// 界面文案 replay
  ///
  /// In zh, this message translates to:
  /// **'重播'**
  String get replay;

  /// 界面文案 settings
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settings;

  /// 界面文案 surprise
  ///
  /// In zh, this message translates to:
  /// **'惊喜'**
  String get surprise;

  /// 界面文案 due
  ///
  /// In zh, this message translates to:
  /// **'复习'**
  String get due;

  /// 界面文案 reinforce
  ///
  /// In zh, this message translates to:
  /// **'强化'**
  String get reinforce;

  /// 界面文案 newCard
  ///
  /// In zh, this message translates to:
  /// **'新卡'**
  String get newCard;

  /// 界面文案 buffering
  ///
  /// In zh, this message translates to:
  /// **'加载发音中…'**
  String get buffering;

  /// 界面文案 allDecks
  ///
  /// In zh, this message translates to:
  /// **'全部卡组'**
  String get allDecks;

  /// 界面文案 selectDeck
  ///
  /// In zh, this message translates to:
  /// **'选择卡组'**
  String get selectDeck;

  /// 界面文案 surpriseBanner
  ///
  /// In zh, this message translates to:
  /// **'惊喜回顾'**
  String get surpriseBanner;

  /// 界面文案 offlineModeBadge
  ///
  /// In zh, this message translates to:
  /// **'离线'**
  String get offlineModeBadge;

  /// 界面文案 demoModeBadge
  ///
  /// In zh, this message translates to:
  /// **'演示模式'**
  String get demoModeBadge;

  /// 进入离线演示预览
  ///
  /// In zh, this message translates to:
  /// **'离线预览应用'**
  String get selectDemo;

  /// 界面文案 snapshotSaveFailed
  ///
  /// In zh, this message translates to:
  /// **'在线内容已加载，离线快照保存失败'**
  String get snapshotSaveFailed;

  /// 界面文案 emptyDecks
  ///
  /// In zh, this message translates to:
  /// **'暂无卡组'**
  String get emptyDecks;

  /// 界面文案 pendingFavorites
  ///
  /// In zh, this message translates to:
  /// **'等待同步的收藏'**
  String get pendingFavorites;

  /// 界面文案 statsLoadFailed
  ///
  /// In zh, this message translates to:
  /// **'学习统计加载失败'**
  String get statsLoadFailed;

  /// 界面文案 starredLoadFailed
  ///
  /// In zh, this message translates to:
  /// **'收藏加载失败'**
  String get starredLoadFailed;

  /// 界面文案 learningStatsTitle
  ///
  /// In zh, this message translates to:
  /// **'学习统计'**
  String get learningStatsTitle;

  /// 界面文案 statsTotalCards
  ///
  /// In zh, this message translates to:
  /// **'总卡片'**
  String get statsTotalCards;

  /// 界面文案 statsSeenCards
  ///
  /// In zh, this message translates to:
  /// **'已学习'**
  String get statsSeenCards;

  /// 界面文案 statsDueCards
  ///
  /// In zh, this message translates to:
  /// **'待复习'**
  String get statsDueCards;

  /// 界面文案 statsStarredCards
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get statsStarredCards;

  /// 界面文案 statsRetrievability
  ///
  /// In zh, this message translates to:
  /// **'平均记忆率'**
  String get statsRetrievability;

  /// 界面文案 statsExposures
  ///
  /// In zh, this message translates to:
  /// **'累计浏览次数'**
  String get statsExposures;

  /// 界面文案 starredLibraryTitle
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get starredLibraryTitle;

  /// 界面文案 emptyStarredCards
  ///
  /// In zh, this message translates to:
  /// **'双击卡片，或点「收藏」，卡片就会出现在这里'**
  String get emptyStarredCards;

  /// 界面文案 deepExplainTitle
  ///
  /// In zh, this message translates to:
  /// **'AI 深度解析'**
  String get deepExplainTitle;

  /// 界面文案 explainSummary
  ///
  /// In zh, this message translates to:
  /// **'一句话理解'**
  String get explainSummary;

  /// 界面文案 explainKeyPoints
  ///
  /// In zh, this message translates to:
  /// **'逐点讲解'**
  String get explainKeyPoints;

  /// 界面文案 explainAnalogy
  ///
  /// In zh, this message translates to:
  /// **'记忆类比'**
  String get explainAnalogy;

  /// 界面文案 explainFollowUps
  ///
  /// In zh, this message translates to:
  /// **'点击继续追问'**
  String get explainFollowUps;

  /// 界面文案 explainQuestionHint
  ///
  /// In zh, this message translates to:
  /// **'问问这张卡片'**
  String get explainQuestionHint;

  /// 界面文案 explainAsk
  ///
  /// In zh, this message translates to:
  /// **'提问'**
  String get explainAsk;

  /// 界面文案 explainLoading
  ///
  /// In zh, this message translates to:
  /// **'正在生成深度解析…'**
  String get explainLoading;

  /// 界面文案 debugHud
  ///
  /// In zh, this message translates to:
  /// **'显示调试信息'**
  String get debugHud;

  /// 界面文案 server
  ///
  /// In zh, this message translates to:
  /// **'服务器'**
  String get server;

  /// 界面文案 singleUser
  ///
  /// In zh, this message translates to:
  /// **'个人使用，无需登录'**
  String get singleUser;

  /// 界面文案 multiTenant
  ///
  /// In zh, this message translates to:
  /// **'多人使用'**
  String get multiTenant;

  /// 界面文案 muteAll
  ///
  /// In zh, this message translates to:
  /// **'全部静音'**
  String get muteAll;

  /// 界面文案 bgmVolume
  ///
  /// In zh, this message translates to:
  /// **'背景音乐'**
  String get bgmVolume;

  /// 界面文案 pendingFeedback
  ///
  /// In zh, this message translates to:
  /// **'等待上传的作答'**
  String get pendingFeedback;

  /// 界面文案 prefetchHitRate
  ///
  /// In zh, this message translates to:
  /// **'卡片提前加载成功'**
  String get prefetchHitRate;

  /// 界面文案 languageLabel
  ///
  /// In zh, this message translates to:
  /// **'界面语言'**
  String get languageLabel;

  /// 界面文案 localeZh
  ///
  /// In zh, this message translates to:
  /// **'中文'**
  String get localeZh;

  /// 界面文案 refreshToken
  ///
  /// In zh, this message translates to:
  /// **'重新验证登录'**
  String get refreshToken;

  /// 界面文案 tokenRefreshed
  ///
  /// In zh, this message translates to:
  /// **'登录正常'**
  String get tokenRefreshed;

  /// 界面文案 quotaExceededNotice
  ///
  /// In zh, this message translates to:
  /// **'配额已达上限，请在设置中查看套餐用量或升级'**
  String get quotaExceededNotice;

  /// 界面文案 lifecycleDone
  ///
  /// In zh, this message translates to:
  /// **'已完成'**
  String get lifecycleDone;

  /// 界面文案 lifecyclePending
  ///
  /// In zh, this message translates to:
  /// **'已完成，服务器仍在清理文件'**
  String get lifecyclePending;

  /// 界面文案 leaveWorkspace
  ///
  /// In zh, this message translates to:
  /// **'离开工作区'**
  String get leaveWorkspace;

  /// 界面文案 deleteWorkspace
  ///
  /// In zh, this message translates to:
  /// **'删除工作区'**
  String get deleteWorkspace;

  /// 界面文案 closeAccount
  ///
  /// In zh, this message translates to:
  /// **'删除账号'**
  String get closeAccount;

  /// 界面文案 workspaceExport
  ///
  /// In zh, this message translates to:
  /// **'下载工作区的卡片'**
  String get workspaceExport;

  /// 界面文案 explicitCommand
  ///
  /// In zh, this message translates to:
  /// **'你的账号在多个工作区里，请选择离开工作区、删除工作区或删除账号。'**
  String get explicitCommand;

  /// 界面文案 legacyLifecycle
  ///
  /// In zh, this message translates to:
  /// **'这台服务器版本较旧，删除账号时会按旧规则处理。'**
  String get legacyLifecycle;

  /// 界面文案 secureUnavailable
  ///
  /// In zh, this message translates to:
  /// **'无法访问系统安全存储，请解锁设备后重试。已保存的登录不会回退到明文存储。'**
  String get secureUnavailable;

  /// 界面文案 retryAction
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retryAction;

  /// 界面文案 localCleanupFailed
  ///
  /// In zh, this message translates to:
  /// **'部分本机副本清理失败，请在系统设置中清除应用数据。'**
  String get localCleanupFailed;

  /// 界面文案 providerLogin
  ///
  /// In zh, this message translates to:
  /// **'使用 {name} 登录'**
  String providerLogin(String name);

  /// 界面文案 cancelAction
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancelAction;

  /// 界面文案 socialError
  ///
  /// In zh, this message translates to:
  /// **'登录已取消或验证失败，请重新开始'**
  String get socialError;

  /// 界面文案 accountTitle
  ///
  /// In zh, this message translates to:
  /// **'账号'**
  String get accountTitle;

  /// 界面文案 identitiesTitle
  ///
  /// In zh, this message translates to:
  /// **'其他登录方式'**
  String get identitiesTitle;

  /// Links an outside account for signing in
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get linkAction;

  /// 界面文案 unlinkAction
  ///
  /// In zh, this message translates to:
  /// **'断开'**
  String get unlinkAction;

  /// 界面文案 recentAuth
  ///
  /// In zh, this message translates to:
  /// **'关联和解绑须在交互登录后五分钟内完成。若被拒绝，请退出后重新登录；刷新令牌不能替代重新登录。'**
  String get recentAuth;

  /// 界面文案 exportAction
  ///
  /// In zh, this message translates to:
  /// **'下载我的数据'**
  String get exportAction;

  /// 界面文案 eraseWarning
  ///
  /// In zh, this message translates to:
  /// **'无法恢复。如果你是工作区的所有者，整个工作区和其中的成员会一起删除；否则只删除你的账号和学习记录。'**
  String get eraseWarning;

  /// 界面文案 erasePending
  ///
  /// In zh, this message translates to:
  /// **'账号已删除。服务器还在清理剩下的文件。'**
  String get erasePending;

  /// 界面文案 eraseDone
  ///
  /// In zh, this message translates to:
  /// **'账号已删除'**
  String get eraseDone;

  /// 界面文案 accountError
  ///
  /// In zh, this message translates to:
  /// **'没有成功。请重试；如果还不行，退出并重新登录后再试。'**
  String get accountError;

  /// 界面文案 exportSaved
  ///
  /// In zh, this message translates to:
  /// **'文件已保存。想另存一份，可以用系统分享。'**
  String get exportSaved;

  /// 界面文案 workspaceTitle
  ///
  /// In zh, this message translates to:
  /// **'选择工作区'**
  String get workspaceTitle;

  /// 界面文案 noWorkspaces
  ///
  /// In zh, this message translates to:
  /// **'这个账号已经没有可以学习的工作区。可以删除账号，再用同一个邮箱注册一个新的空账号，也可以退出后换一个账号。'**
  String get noWorkspaces;

  /// 界面文案 logoutEverywhere
  ///
  /// In zh, this message translates to:
  /// **'退出所有设备'**
  String get logoutEverywhere;

  /// 界面文案 logoutScope
  ///
  /// In zh, this message translates to:
  /// **'登录过这个账号的所有设备都要重新登录。已连接的 AI 助手和密钥仍可使用。'**
  String get logoutScope;

  /// 界面文案 readFullContent
  ///
  /// In zh, this message translates to:
  /// **'阅读完整内容'**
  String get readFullContent;

  /// 界面文案 frontFace
  ///
  /// In zh, this message translates to:
  /// **'正面'**
  String get frontFace;

  /// 界面文案 backFace
  ///
  /// In zh, this message translates to:
  /// **'背面'**
  String get backFace;

  /// 界面文案 previousCard
  ///
  /// In zh, this message translates to:
  /// **'上一张'**
  String get previousCard;

  /// 界面文案 nextCard
  ///
  /// In zh, this message translates to:
  /// **'下一张'**
  String get nextCard;

  /// 界面文案 hideCard
  ///
  /// In zh, this message translates to:
  /// **'隐藏卡片'**
  String get hideCard;

  /// 界面文案 unfavorite
  ///
  /// In zh, this message translates to:
  /// **'取消收藏'**
  String get unfavorite;

  /// 界面文案 unmute
  ///
  /// In zh, this message translates to:
  /// **'取消静音'**
  String get unmute;

  /// 界面文案 contentLinkFailed
  ///
  /// In zh, this message translates to:
  /// **'无法打开链接，请检查 HTTPS 地址或浏览器后重试'**
  String get contentLinkFailed;

  /// 界面文案 inlineImage
  ///
  /// In zh, this message translates to:
  /// **'内嵌图片未加载：{alt}'**
  String inlineImage(String alt);

  /// 界面文案 mathFallback
  ///
  /// In zh, this message translates to:
  /// **'公式无法渲染，显示原文'**
  String get mathFallback;

  /// 界面文案 plainSource
  ///
  /// In zh, this message translates to:
  /// **'不带格式'**
  String get plainSource;

  /// 界面文案 renderFallback
  ///
  /// In zh, this message translates to:
  /// **'内容较长，已按原文显示'**
  String get renderFallback;

  /// 界面文案 privacyPurpose
  ///
  /// In zh, this message translates to:
  /// **'{kind, select, external_ai{AI 讲解} external_tts{更自然的朗读} diagnostics{错误报告} research{研究} other{其他用途}}'**
  String privacyPurpose(String kind);

  /// 界面文案 cachedAt
  ///
  /// In zh, this message translates to:
  /// **'保存于 {acquiredAt}'**
  String cachedAt(DateTime acquiredAt);

  /// 界面文案 hitRate
  ///
  /// In zh, this message translates to:
  /// **'{rate}'**
  String hitRate(double rate);

  /// 界面文案 networkError
  ///
  /// In zh, this message translates to:
  /// **'无法连接服务器，请检查网络后重试'**
  String get networkError;

  /// 界面文案 genericError
  ///
  /// In zh, this message translates to:
  /// **'出错了，请稍后重试'**
  String get genericError;

  /// 界面文案 protocolError
  ///
  /// In zh, this message translates to:
  /// **'服务器返回的数据格式不正确'**
  String get protocolError;

  /// 界面文案 serverError
  ///
  /// In zh, this message translates to:
  /// **'服务器错误：{message}'**
  String serverError(String message);

  /// 界面文案 sessionExpired
  ///
  /// In zh, this message translates to:
  /// **'登录已失效，请重新登录'**
  String get sessionExpired;

  /// 界面文案 incompatibleServer
  ///
  /// In zh, this message translates to:
  /// **'服务器协议版本与 App 不兼容，请升级'**
  String get incompatibleServer;

  /// 界面文案 legacyServer
  ///
  /// In zh, this message translates to:
  /// **'此服务器的旧登录兼容期已结束，请升级服务器后继续'**
  String get legacyServer;

  /// 界面文案 reauthentication
  ///
  /// In zh, this message translates to:
  /// **'请重新登录。保存在这台设备上的卡片和作答都还在。'**
  String get reauthentication;

  /// 界面文案 revocationUnconfirmed
  ///
  /// In zh, this message translates to:
  /// **'本机已退出，但服务器还没有确认。联网后重新登录并退出一次，就能确认。'**
  String get revocationUnconfirmed;

  /// 英文语言选项
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get localeEn;

  /// 密码与邮箱验证页面文案 title
  ///
  /// In zh, this message translates to:
  /// **'密码和邮箱'**
  String get passwordTitle;

  /// 密码与邮箱验证页面文案 email
  ///
  /// In zh, this message translates to:
  /// **'登录邮箱'**
  String get passwordEmail;

  /// 密码与邮箱验证页面文案 current
  ///
  /// In zh, this message translates to:
  /// **'当前密码'**
  String get passwordCurrent;

  /// 密码与邮箱验证页面文案 next
  ///
  /// In zh, this message translates to:
  /// **'新密码'**
  String get passwordNext;

  /// 密码与邮箱验证页面文案 code
  ///
  /// In zh, this message translates to:
  /// **'邮件里的验证码'**
  String get passwordCode;

  /// 密码与邮箱验证页面文案 verify
  ///
  /// In zh, this message translates to:
  /// **'发送验证码'**
  String get passwordVerify;

  /// 密码与邮箱验证页面文案 resend
  ///
  /// In zh, this message translates to:
  /// **'重新发送验证码'**
  String get passwordResend;

  /// 密码与邮箱验证页面文案 confirm
  ///
  /// In zh, this message translates to:
  /// **'验证邮箱'**
  String get passwordConfirm;

  /// 密码与邮箱验证页面文案 requestReset
  ///
  /// In zh, this message translates to:
  /// **'发送重设验证码'**
  String get passwordRequestReset;

  /// 密码与邮箱验证页面文案 reset
  ///
  /// In zh, this message translates to:
  /// **'设置新密码'**
  String get passwordReset;

  /// 密码与邮箱验证页面文案 change
  ///
  /// In zh, this message translates to:
  /// **'修改密码'**
  String get passwordChange;

  /// 密码与邮箱验证页面文案 accepted
  ///
  /// In zh, this message translates to:
  /// **'如果这个邮箱可以使用，几分钟内会收到验证码。重新发送后，旧的验证码会失效。'**
  String get passwordAccepted;

  /// Shown after asking for a reset code; must not reveal whether the account exists
  ///
  /// In zh, this message translates to:
  /// **'如果这个邮箱以前验证过，几分钟内会收到验证码。重新发送后，旧的验证码会失效。一直没有收到，说明它没有验证过，请联系管理服务器的人重设密码。'**
  String get passwordResetAccepted;

  /// 密码与邮箱验证页面文案 verified
  ///
  /// In zh, this message translates to:
  /// **'邮箱已验证，可以用来重设密码。'**
  String get passwordVerified;

  /// 密码与邮箱验证页面文案 resetDone
  ///
  /// In zh, this message translates to:
  /// **'密码已更新，请用新密码登录。'**
  String get passwordResetDone;

  /// 密码与邮箱验证页面文案 error
  ///
  /// In zh, this message translates to:
  /// **'没有成功。请检查密码或验证码，验证码可能已过期。如果修改密码时断线，请先试试新密码。'**
  String get passwordError;

  /// 密码与邮箱验证页面文案 noPassword
  ///
  /// In zh, this message translates to:
  /// **'这个账号没有设置密码。'**
  String get passwordNoPassword;

  /// 密码与邮箱验证页面文案 noMail
  ///
  /// In zh, this message translates to:
  /// **'这台服务器不能发送邮件，忘记密码时请联系管理员。'**
  String get passwordNoMail;

  /// 密码与邮箱验证页面文案 hint
  ///
  /// In zh, this message translates to:
  /// **'验证过的邮箱才能用来重设密码。先输入当前密码，再填写邮件里的验证码。'**
  String get passwordHint;

  /// 诊断界面文案 diagnosticTitle
  ///
  /// In zh, this message translates to:
  /// **'发送错误报告'**
  String get diagnosticTitle;

  /// 诊断界面文案 diagnosticDescription
  ///
  /// In zh, this message translates to:
  /// **'只发送 App 版本、平台和错误类型，不含卡片内容。报告关联到你的账号，7 天后删除。'**
  String get diagnosticDescription;

  /// 诊断界面文案 diagnosticUnavailable
  ///
  /// In zh, this message translates to:
  /// **'先在“隐私”里确认政策、年龄和地区，才能打开。'**
  String get diagnosticUnavailable;

  /// 诊断界面文案 diagnosticFailed
  ///
  /// In zh, this message translates to:
  /// **'暂时无法确认，已关闭。'**
  String get diagnosticFailed;

  /// 诊断界面文案 diagnosticPolicy
  ///
  /// In zh, this message translates to:
  /// **'政策版本 {version}'**
  String diagnosticPolicy(String version);

  /// 诊断界面文案 diagnosticNotice
  ///
  /// In zh, this message translates to:
  /// **'隐私政策'**
  String get diagnosticNotice;

  /// 诊断界面文案 diagnosticWithdraw
  ///
  /// In zh, this message translates to:
  /// **'撤回之前的同意'**
  String get diagnosticWithdraw;

  /// 诊断界面文案 diagnosticRetry
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get diagnosticRetry;

  /// 私有内容管理：title
  ///
  /// In zh, this message translates to:
  /// **'我的内容'**
  String get contentTitle;

  /// 私有内容管理：unavailable
  ///
  /// In zh, this message translates to:
  /// **'需要更新的服务器才能写卡片。演示内容不能保存。'**
  String get contentUnavailable;

  /// 私有内容管理：create
  ///
  /// In zh, this message translates to:
  /// **'新建卡组'**
  String get contentCreate;

  /// 私有内容管理：starter
  ///
  /// In zh, this message translates to:
  /// **'选现成的卡组'**
  String get contentStarter;

  /// 私有内容管理：import
  ///
  /// In zh, this message translates to:
  /// **'导入文件'**
  String get contentImport;

  /// 私有内容管理：agent
  ///
  /// In zh, this message translates to:
  /// **'让 AI 助手来做'**
  String get contentAgent;

  /// 私有内容管理：addCard
  ///
  /// In zh, this message translates to:
  /// **'添加卡片'**
  String get contentAddCard;

  /// 私有内容管理：deckTitle
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get contentDeckTitle;

  /// 私有内容管理：description
  ///
  /// In zh, this message translates to:
  /// **'说明（可选）'**
  String get contentDescription;

  /// 私有内容管理：language
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get contentLanguage;

  /// 私有内容管理：createAction
  ///
  /// In zh, this message translates to:
  /// **'创建'**
  String get contentCreateAction;

  /// 私有内容管理：retry
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get contentRetry;

  /// 私有内容管理：more
  ///
  /// In zh, this message translates to:
  /// **'加载更多'**
  String get contentMore;

  /// 私有内容管理：editDeck
  ///
  /// In zh, this message translates to:
  /// **'修改卡组信息'**
  String get contentEditDeck;

  /// 私有内容管理：empty
  ///
  /// In zh, this message translates to:
  /// **'还没有卡组。写几张卡片、导入一份词表，或选一个现成的卡组。'**
  String get contentEmpty;

  /// 私有内容管理：private
  ///
  /// In zh, this message translates to:
  /// **'公开之前，别人看不到。'**
  String get contentPrivate;

  /// 私有内容管理：study
  ///
  /// In zh, this message translates to:
  /// **'开始学习'**
  String get contentStudy;

  /// 私有内容管理：install
  ///
  /// In zh, this message translates to:
  /// **'加入并学习'**
  String get contentInstall;

  /// 私有内容管理：importHint
  ///
  /// In zh, this message translates to:
  /// **'表格导出的 CSV 或文本、Anki 的 .apkg，或 .json 卡组文件。最大 4 MB（表格和文本）、10 MB（Anki）或 12 MB（.json）。'**
  String get contentImportHint;

  /// 私有内容管理：importDraft
  ///
  /// In zh, this message translates to:
  /// **'存为草稿'**
  String get contentImportDraft;

  /// 私有内容管理：importPublish
  ///
  /// In zh, this message translates to:
  /// **'加入学习'**
  String get contentImportPublish;

  /// 私有内容管理：卡组已导入，首次读取导入卡片失败
  ///
  /// In zh, this message translates to:
  /// **'卡组已经导入，但卡片没有加载出来。'**
  String get contentImportedCardsError;

  /// 私有内容管理：agentHint
  ///
  /// In zh, this message translates to:
  /// **'先把助手连接到 {brand}，再告诉它想要什么卡组。'**
  String contentAgentHint(String brand);

  /// 私有内容管理：front
  ///
  /// In zh, this message translates to:
  /// **'正面'**
  String get contentFront;

  /// 私有内容管理：frontBody
  ///
  /// In zh, this message translates to:
  /// **'正面补充（可选）'**
  String get contentFrontBody;

  /// 私有内容管理：back
  ///
  /// In zh, this message translates to:
  /// **'背面'**
  String get contentBack;

  /// 私有内容管理：backBody
  ///
  /// In zh, this message translates to:
  /// **'背面补充（可选）'**
  String get contentBackBody;

  /// 私有内容管理：draft
  ///
  /// In zh, this message translates to:
  /// **'草稿'**
  String get contentDraft;

  /// 私有内容管理：saved
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get contentSaved;

  /// 私有内容管理：conflict
  ///
  /// In zh, this message translates to:
  /// **'别处也改过，你的内容还在。看看服务器上的版本，再决定用哪一份。'**
  String get contentConflict;

  /// 私有内容管理：reload
  ///
  /// In zh, this message translates to:
  /// **'用那个版本'**
  String get contentReload;

  /// 私有内容管理：reapply
  ///
  /// In zh, this message translates to:
  /// **'保留我的'**
  String get contentReapply;

  /// 私有内容管理：rich
  ///
  /// In zh, this message translates to:
  /// **'这张卡片包含图片、代码等内容，这里只能改标题，其余保持原样。'**
  String get contentRich;

  /// 私有内容管理：origin
  ///
  /// In zh, this message translates to:
  /// **'来源与署名'**
  String get contentOrigin;

  /// 私有内容管理：claims
  ///
  /// In zh, this message translates to:
  /// **'这些信息由作者填写，未经核实。'**
  String get contentClaims;

  /// 私有内容管理：provenance
  ///
  /// In zh, this message translates to:
  /// **'来源链接'**
  String get contentProvenance;

  /// 私有内容管理：attribution
  ///
  /// In zh, this message translates to:
  /// **'作者或出处'**
  String get contentAttribution;

  /// 私有内容管理：rights
  ///
  /// In zh, this message translates to:
  /// **'使用许可'**
  String get contentRights;

  /// 私有内容管理：report
  ///
  /// In zh, this message translates to:
  /// **'报告问题'**
  String get contentReport;

  /// 私有内容管理：reportText
  ///
  /// In zh, this message translates to:
  /// **'哪里不对？'**
  String get contentReportText;

  /// 私有内容管理：reportSent
  ///
  /// In zh, this message translates to:
  /// **'已经记下这个问题。'**
  String get contentReportSent;

  /// 私有内容管理：reports
  ///
  /// In zh, this message translates to:
  /// **'报告过的问题'**
  String get contentReports;

  /// 私有内容管理：history
  ///
  /// In zh, this message translates to:
  /// **'以前的版本'**
  String get contentHistory;

  /// 私有内容管理：evidenceMissing
  ///
  /// In zh, this message translates to:
  /// **'那个版本没有保存下来'**
  String get contentEvidenceMissing;

  /// 私有内容管理：corrected
  ///
  /// In zh, this message translates to:
  /// **'已在此版本改好：'**
  String get contentCorrected;

  /// 私有内容管理：correct
  ///
  /// In zh, this message translates to:
  /// **'去修改'**
  String get contentCorrect;

  /// 私有内容管理：correcting
  ///
  /// In zh, this message translates to:
  /// **'保存后，这个问题会标记为已解决。'**
  String get contentCorrecting;

  /// 私有内容管理：error
  ///
  /// In zh, this message translates to:
  /// **'没有成功。检查一下填写的内容，再试一次。'**
  String get contentError;

  /// 私有内容管理：agentRecipe
  ///
  /// In zh, this message translates to:
  /// **'\'1. deck_create {\"title\":\"My topic\",\"language\":\"zh-CN\"}\n2. card_upsert {\"content_lifecycle\":true,\"auto_tts\":false,\"cards\":[{\"deck_id\":\"<deck_id>\",\"front\":{\"title\":\"Question\"},\"back\":{\"title\":\"Answer\"}}]}\n3. card_get {\"card_id\":\"<card_id>\"}\n4. card_publish {\"card_id\":\"<card_id>\",\"expected_revision\":1,\"publish\":true}\''**
  String get contentAgentRecipe;

  /// 私有内容管理：serverGeneration
  ///
  /// In zh, this message translates to:
  /// **'服务端生成记录：{value}'**
  String contentServerGeneration(String value);

  /// 私有内容管理：importedGeneration
  ///
  /// In zh, this message translates to:
  /// **'导入来源的生成声明：{value}'**
  String contentImportedGeneration(String value);

  /// 访问管理界面 accessHint
  ///
  /// In zh, this message translates to:
  /// **'不认识的设备，请退出它，再修改密码。'**
  String get accessHint;

  /// 访问管理界面 accessTokens
  ///
  /// In zh, this message translates to:
  /// **'API 密钥'**
  String get accessTokens;

  /// 访问管理界面 accessGrants
  ///
  /// In zh, this message translates to:
  /// **'AI 助手'**
  String get accessGrants;

  /// 访问管理界面 accessActive
  ///
  /// In zh, this message translates to:
  /// **'可以使用'**
  String get accessActive;

  /// 访问管理界面 accessRevoked
  ///
  /// In zh, this message translates to:
  /// **'已移除'**
  String get accessRevoked;

  /// 访问管理界面 accessExpired
  ///
  /// In zh, this message translates to:
  /// **'已过期'**
  String get accessExpired;

  /// 访问管理界面 accessInactive
  ///
  /// In zh, this message translates to:
  /// **'未使用'**
  String get accessInactive;

  /// 访问管理界面 accessUnknown
  ///
  /// In zh, this message translates to:
  /// **'状态未知'**
  String get accessUnknown;

  /// 访问管理界面 accessCurrent
  ///
  /// In zh, this message translates to:
  /// **'这台设备'**
  String get accessCurrent;

  /// 访问管理界面 accessEmpty
  ///
  /// In zh, this message translates to:
  /// **'这里还没有内容'**
  String get accessEmpty;

  /// 访问管理界面 accessRevoke
  ///
  /// In zh, this message translates to:
  /// **'移除'**
  String get accessRevoke;

  /// 访问管理界面 accessConfirm
  ///
  /// In zh, this message translates to:
  /// **'移除这项访问？'**
  String get accessConfirm;

  /// 访问管理界面 accessConfirmHint
  ///
  /// In zh, this message translates to:
  /// **'它将不能再操作你的卡片。以后需要时可以重新连接。'**
  String get accessConfirmHint;

  /// 访问管理界面 accessError
  ///
  /// In zh, this message translates to:
  /// **'没能读取或更新，请重试。'**
  String get accessError;

  /// 访问管理界面 accessChanged
  ///
  /// In zh, this message translates to:
  /// **'登录状态有变化，请返回后重新打开这一页。'**
  String get accessChanged;

  /// 访问管理界面 accessNext
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get accessNext;

  /// 访问管理界面 accessRefresh
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get accessRefresh;

  /// 访问管理界面 accessExpiry
  ///
  /// In zh, this message translates to:
  /// **'有效期至 {date}'**
  String accessExpiry(String date);

  /// 访问管理界面 accessAuthTime
  ///
  /// In zh, this message translates to:
  /// **'登录时间 {date}'**
  String accessAuthTime(String date);

  /// 访问管理界面的角色权限受限提示
  ///
  /// In zh, this message translates to:
  /// **'其中部分权限已不适用于你现在的角色'**
  String get accessScopesLimited;

  /// 访问管理界面 accessScopes
  ///
  /// In zh, this message translates to:
  /// **'可以：{scopes}'**
  String accessScopes(String scopes);

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'资料库'**
  String get libraryTitle;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'复习历史'**
  String get reviewHistory;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'上传记录'**
  String get deliveryHistory;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'搜索卡片'**
  String get librarySearch;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'这台服务器还不支持资料库，学习不受影响。'**
  String get libraryUnsupported;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'没有加载出来。检查网络后再试一次。'**
  String get librarySyncError;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'还没有卡片。写几张，或从社区加入一个卡组。'**
  String get libraryEmpty;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'加载更多'**
  String get libraryNext;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'已归档卡片'**
  String get archivedCard;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'{kind, select, scheduled{已计入复习} late_not_scheduled{送达太晚，未计入} future_not_scheduled{设备时间超前，未计入} not_rated{只浏览，未计入} legacy_unknown{旧记录} other{结果未知}}'**
  String reviewDisposition(String kind);

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'{kind, select, pending{等待同步} delivered{已同步} rejected{服务器未接受} failed{同步失败} conflict{收藏已在别处修改} other{状态未知}}'**
  String deliveryState(String kind);

  /// Learning scheduling control: learningControls
  ///
  /// In zh, this message translates to:
  /// **'学习计划'**
  String get learningControls;

  /// Learning scheduling control: retentionLabel
  ///
  /// In zh, this message translates to:
  /// **'想记住多少'**
  String get retentionLabel;

  /// Learning scheduling control: retentionHelp
  ///
  /// In zh, this message translates to:
  /// **'越高，复习越频繁，记得越牢；越低，每天的复习越少。只影响之后的安排。'**
  String get retentionHelp;

  /// Learning scheduling control: controlsUnavailable
  ///
  /// In zh, this message translates to:
  /// **'连上服务器后才能修改学习计划。'**
  String get controlsUnavailable;

  /// Learning scheduling control: controlsUnsaved
  ///
  /// In zh, this message translates to:
  /// **'没能确认是否已保存，重新读取后再改。'**
  String get controlsUnsaved;

  /// Learning scheduling control: controlsSaved
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get controlsSaved;

  /// Learning scheduling control: controlsSaving
  ///
  /// In zh, this message translates to:
  /// **'正在保存，请稍候'**
  String get controlsSaving;

  /// Learning scheduling control: controlsReload
  ///
  /// In zh, this message translates to:
  /// **'重新读取'**
  String get controlsReload;

  /// Learning scheduling control: controlsDefault
  ///
  /// In zh, this message translates to:
  /// **'恢复推荐设置'**
  String get controlsDefault;

  /// Learning scheduling control: hiddenCards
  ///
  /// In zh, this message translates to:
  /// **'已隐藏的卡片'**
  String get hiddenCards;

  /// Learning scheduling control: hiddenEmpty
  ///
  /// In zh, this message translates to:
  /// **'没有隐藏的卡片'**
  String get hiddenEmpty;

  /// Learning scheduling control: suspendCard
  ///
  /// In zh, this message translates to:
  /// **'一直隐藏'**
  String get suspendCard;

  /// Learning scheduling control: buryCard
  ///
  /// In zh, this message translates to:
  /// **'隐藏 24 小时'**
  String get buryCard;

  /// Learning scheduling control: resumeCard
  ///
  /// In zh, this message translates to:
  /// **'恢复学习'**
  String get resumeCard;

  /// Learning scheduling control: hiddenSuspended
  ///
  /// In zh, this message translates to:
  /// **'已隐藏，需手动恢复'**
  String get hiddenSuspended;

  /// Learning scheduling control: hiddenBuried
  ///
  /// In zh, this message translates to:
  /// **'24 小时后自动恢复'**
  String get hiddenBuried;

  /// Learning scheduling control: hiddenMore
  ///
  /// In zh, this message translates to:
  /// **'显示更多'**
  String get hiddenMore;

  /// Learning scheduling control: hideChoice
  ///
  /// In zh, this message translates to:
  /// **'隐藏这张卡片'**
  String get hideChoice;

  /// 调试面板本地化状态
  ///
  /// In zh, this message translates to:
  /// **'状态 {lifecycle} · 语音闪避 {duck} · 背景音量 {bgm}'**
  String hudAudio(String lifecycle, double duck, double bgm);

  /// 调试面板本地化状态
  ///
  /// In zh, this message translates to:
  /// **'预加载窗口 −{before}/+{after} · 驻留 {resident} · 命中 {rate}'**
  String hudPrefetch(int before, int after, int resident, double rate);

  /// 调试面板本地化状态
  ///
  /// In zh, this message translates to:
  /// **'待上报 {pending} · 已产生 {emitted}'**
  String hudFeedback(int pending, int emitted);

  /// 服务器协议版本标签
  ///
  /// In zh, this message translates to:
  /// **'协议 {version}'**
  String serverProtocol(String version);

  /// 账户角色显示，不改变权限判断
  ///
  /// In zh, this message translates to:
  /// **'{role, select, owner{所有者} member{成员} learner{学习者} other{{role}}}'**
  String accountRole(String role);

  /// 政策等待期间的本地学习恢复
  ///
  /// In zh, this message translates to:
  /// **'暂无可离线阅读的卡片。'**
  String get localLearningEmpty;

  /// UI1 appearance control themeMode
  ///
  /// In zh, this message translates to:
  /// **'主题'**
  String get themeMode;

  /// UI1 appearance control themeSystem
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get themeSystem;

  /// UI1 appearance control themeLight
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get themeLight;

  /// UI1 appearance control themeDark
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeDark;

  /// UI1 appearance control customBackground
  ///
  /// In zh, this message translates to:
  /// **'背景'**
  String get customBackground;

  /// UI1 appearance control backgroundDefault
  ///
  /// In zh, this message translates to:
  /// **'天空'**
  String get backgroundDefault;

  /// UI1 appearance control backgroundRose
  ///
  /// In zh, this message translates to:
  /// **'玫瑰'**
  String get backgroundRose;

  /// UI1 appearance control backgroundOcean
  ///
  /// In zh, this message translates to:
  /// **'海洋'**
  String get backgroundOcean;

  /// UI1 appearance control backgroundForest
  ///
  /// In zh, this message translates to:
  /// **'森林'**
  String get backgroundForest;

  /// UI1 appearance control backgroundImage
  ///
  /// In zh, this message translates to:
  /// **'我的照片'**
  String get backgroundImage;

  /// UI1 appearance control backgroundPick
  ///
  /// In zh, this message translates to:
  /// **'用自己的照片'**
  String get backgroundPick;

  /// UI1 appearance control backgroundLocalOnly
  ///
  /// In zh, this message translates to:
  /// **'照片只保存在这台设备上。换成其他背景、退出登录或切换账号后会删除。'**
  String get backgroundLocalOnly;

  /// UI1 appearance control backgroundDim
  ///
  /// In zh, this message translates to:
  /// **'调暗'**
  String get backgroundDim;

  /// UI1 appearance control backgroundBlur
  ///
  /// In zh, this message translates to:
  /// **'模糊'**
  String get backgroundBlur;

  /// UI1 appearance control appearanceError
  ///
  /// In zh, this message translates to:
  /// **'无法更新外观，请重试。'**
  String get appearanceError;

  /// 远程服务器凭据传输被拒绝时的提示
  ///
  /// In zh, this message translates to:
  /// **'连接远程服务器时，请使用 HTTPS 传输凭据。'**
  String get remoteHttpsRequired;

  /// 连接到构建时配置的公共服务器
  ///
  /// In zh, this message translates to:
  /// **'使用 {name} 公共服务器'**
  String usePublicServer(String name);

  /// 打开自托管服务器地址输入框
  ///
  /// In zh, this message translates to:
  /// **'使用自己的服务器'**
  String get useOwnServer;

  /// 设置页的公共服务器名称
  ///
  /// In zh, this message translates to:
  /// **'{name} 公共服务器'**
  String publicServer(String name);

  /// AI 助手 / MCP
  ///
  /// In zh, this message translates to:
  /// **'连接 AI 助手（MCP）'**
  String get mcpHelpTitle;

  /// MCP 服务地址
  ///
  /// In zh, this message translates to:
  /// **'服务器地址'**
  String get mcpEndpoint;

  /// 如果 Claude 云端可以访问此服务器，可在 Claude Desktop 中用此地址添加自定义连接器，或使用下方的 Claude Code 命令。其他客户端选择 Streamable HTTP 和 OAuth。如需客户端 ID，请使用服务管理员预先注册的 ID。
  ///
  /// In zh, this message translates to:
  /// **'在 Claude 里添加为自定义连接器，或运行上面的命令。其他应用选择“Streamable HTTP”和“OAuth”。如果要求填写客户端 ID，请向管理员索取。服务器需要能从互联网访问。'**
  String get mcpClientHelp;

  /// 工作区 ID
  ///
  /// In zh, this message translates to:
  /// **'工作区 ID'**
  String get mcpWorkspaceId;

  /// 在浏览器中用自己的账户密码登录，将下方工作区 ID 粘贴到登录表单。核对工作区和权限后再授权。之后在 App 中切换工作区，不会改变助手的授权范围。
  ///
  /// In zh, this message translates to:
  /// **'用你的账号密码登录，把工作区 ID 粘贴到登录页，核对权限后再同意。以后在 App 里切换工作区，不影响助手。'**
  String get mcpConsentHint;

  /// 此服务器未声明支持选择 MCP 工作区。请向管理员确认是否启用了 MCP OAuth。旧版服务器会使用默认工作区，请在授权前核对。
  ///
  /// In zh, this message translates to:
  /// **'这台服务器没有说明是否支持选择工作区。同意前请核对页面上显示的工作区，或询问管理员。'**
  String get mcpUnconfirmed;

  /// 使用 Claude 账户的远程连接器命令
  ///
  /// In zh, this message translates to:
  /// **'Claude Code（Claude 账号连接器）'**
  String get mcpClaude;

  /// Codex CLI（终端）
  ///
  /// In zh, this message translates to:
  /// **'Codex CLI（终端）'**
  String get mcpCli;

  /// 社区提案的授权和本人确认流程
  ///
  /// In zh, this message translates to:
  /// **'助手要准备公开卡组时，需要你单独同意，并先在“公开的卡组”里设置公开名字。准备好的卡组在“公开的卡组”里等你确认后才公开。'**
  String get mcpCommunityPublishHelp;

  /// 打开「Agent 授权」查看已连接的客户端，可逐项撤销授权。
  ///
  /// In zh, this message translates to:
  /// **'查看已连接的助手'**
  String get mcpGrantHelp;

  /// 当前会话无法在 App 内管理助手授权。可使用客户端提供的 OAuth 撤销功能，或联系服务管理员。
  ///
  /// In zh, this message translates to:
  /// **'请在助手的应用里断开连接，或联系管理员。'**
  String get mcpNoInventory;

  /// 复制{label}
  ///
  /// In zh, this message translates to:
  /// **'复制{label}'**
  String mcpCopy(String label);

  /// 已复制
  ///
  /// In zh, this message translates to:
  /// **'已复制'**
  String get mcpCopied;

  /// 社区
  ///
  /// In zh, this message translates to:
  /// **'社区'**
  String get communityTitle;

  /// 登录或注册
  ///
  /// In zh, this message translates to:
  /// **'登录或注册'**
  String get communitySignIn;

  /// 已加入我的学习
  ///
  /// In zh, this message translates to:
  /// **'已加入我的学习'**
  String get communityAdded;

  /// 关注卡组
  ///
  /// In zh, this message translates to:
  /// **'关注卡组'**
  String get communityFollow;

  /// 取消关注
  ///
  /// In zh, this message translates to:
  /// **'取消关注'**
  String get communityUnfollow;

  /// 已关注
  ///
  /// In zh, this message translates to:
  /// **'已关注'**
  String get communityFollowing;

  /// 有新版本
  ///
  /// In zh, this message translates to:
  /// **'有新版本'**
  String get communityNew;

  /// 隐藏卡组
  ///
  /// In zh, this message translates to:
  /// **'隐藏卡组'**
  String get communityHide;

  /// 屏蔽作者
  ///
  /// In zh, this message translates to:
  /// **'屏蔽作者'**
  String get communityBlock;

  /// Community card reporting: Action
  ///
  /// In zh, this message translates to:
  /// **'报告此卡问题'**
  String get cardReportAction;

  /// Community card reporting: Incorrect
  ///
  /// In zh, this message translates to:
  /// **'内容错误'**
  String get cardReportIncorrect;

  /// Community card reporting: Unclear
  ///
  /// In zh, this message translates to:
  /// **'表述不清'**
  String get cardReportUnclear;

  /// Community card reporting: Licence
  ///
  /// In zh, this message translates to:
  /// **'许可或署名有问题'**
  String get cardReportLicence;

  /// Community card reporting: Copyright
  ///
  /// In zh, this message translates to:
  /// **'版权'**
  String get cardReportCopyright;

  /// Community card reporting: Privacy
  ///
  /// In zh, this message translates to:
  /// **'隐私'**
  String get cardReportPrivacy;

  /// Community card reporting: Abuse
  ///
  /// In zh, this message translates to:
  /// **'辱骂或骚扰'**
  String get cardReportAbuse;

  /// Community card reporting: Spam
  ///
  /// In zh, this message translates to:
  /// **'垃圾内容'**
  String get cardReportSpam;

  /// Community card reporting: Unsafe
  ///
  /// In zh, this message translates to:
  /// **'不安全内容'**
  String get cardReportUnsafe;

  /// Community card reporting: Other
  ///
  /// In zh, this message translates to:
  /// **'其他'**
  String get cardReportOther;

  /// Community card reporting: Note
  ///
  /// In zh, this message translates to:
  /// **'补充说明（选填）'**
  String get cardReportNote;

  /// Community card reporting: NotePrivacy
  ///
  /// In zh, this message translates to:
  /// **'只有社区管理员能看到你的补充说明。'**
  String get cardReportNotePrivacy;

  /// Community card reporting: InvalidNote
  ///
  /// In zh, this message translates to:
  /// **'请使用单行文字，最多 500 字。'**
  String get cardReportInvalidNote;

  /// Community card reporting: Send
  ///
  /// In zh, this message translates to:
  /// **'提交报告'**
  String get cardReportSend;

  /// Community card reporting: Sent
  ///
  /// In zh, this message translates to:
  /// **'报告已提交。'**
  String get cardReportSent;

  /// 当前连接的服务器不支持逐卡报告
  ///
  /// In zh, this message translates to:
  /// **'此服务器不支持逐卡报告。'**
  String get cardReportUnavailable;

  /// Community card reporting: SignIn
  ///
  /// In zh, this message translates to:
  /// **'请登录后报告这张卡的问题。'**
  String get cardReportSignIn;

  /// 举报此版本
  ///
  /// In zh, this message translates to:
  /// **'举报卡组'**
  String get communityReport;

  /// 举报原因
  ///
  /// In zh, this message translates to:
  /// **'有什么问题？'**
  String get communityReason;

  /// 已保存
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get communityDone;

  /// 此服务器暂未提供该功能。
  ///
  /// In zh, this message translates to:
  /// **'此服务器暂未提供该功能。'**
  String get communityUnavailable;

  /// 这里暂时没有公开卡片。
  ///
  /// In zh, this message translates to:
  /// **'这里暂时没有公开卡片。'**
  String get communityEmpty;

  /// 连接 MCP Agent
  ///
  /// In zh, this message translates to:
  /// **'连接 AI 助手'**
  String get communityAgent;

  /// 复制链接
  ///
  /// In zh, this message translates to:
  /// **'复制链接'**
  String get communityCopy;

  /// 链接已复制
  ///
  /// In zh, this message translates to:
  /// **'链接已复制'**
  String get communityLinkCopied;

  /// 公开发布卡组
  ///
  /// In zh, this message translates to:
  /// **'公开一个卡组'**
  String get communityPublish;

  /// 公开笔名
  ///
  /// In zh, this message translates to:
  /// **'公开名字'**
  String get communityName;

  /// 我有权以 CC BY-SA 4.0 分享此版本，并允许本站存储、展示和分发。
  ///
  /// In zh, this message translates to:
  /// **'我有权以 CC BY-SA 4.0 许可公开这些卡片，并同意本服务器保存、展示和分发它们。'**
  String get communityRights;

  /// 贡献者与署名
  ///
  /// In zh, this message translates to:
  /// **'贡献者与署名'**
  String get communityCredits;

  /// 来源（每行一项）
  ///
  /// In zh, this message translates to:
  /// **'来源（每行一个）'**
  String get communitySources;

  /// 修改说明
  ///
  /// In zh, this message translates to:
  /// **'修改说明'**
  String get communityChanges;

  /// 同意并发布此版本
  ///
  /// In zh, this message translates to:
  /// **'公开'**
  String get communityApprove;

  /// 待我批准
  ///
  /// In zh, this message translates to:
  /// **'等你确认'**
  String get communityPending;

  /// 已从公开版中省略
  ///
  /// In zh, this message translates to:
  /// **'有些卡片带有图片、声音或附加信息，这些内容不会公开。'**
  String get communityOmitted;

  /// 语言
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get communityLanguage;

  /// 加载更多
  ///
  /// In zh, this message translates to:
  /// **'加载更多'**
  String get communityMore;

  /// 预览卡组
  ///
  /// In zh, this message translates to:
  /// **'预览卡组'**
  String get communityPreview;

  /// 选择可写工作区。该工作区的成员可以看到副本。
  ///
  /// In zh, this message translates to:
  /// **'加入到哪个工作区？'**
  String get communityDestination;

  /// 没有可写的工作区。
  ///
  /// In zh, this message translates to:
  /// **'没有可写的工作区。'**
  String get communityNoWorkspace;

  /// 已有 {count} 位学习者加入
  ///
  /// In zh, this message translates to:
  /// **'已有 {count} 位学习者加入'**
  String communityAddedCount(int count);

  /// 版本 {version}
  ///
  /// In zh, this message translates to:
  /// **'版本 {version}'**
  String communityVersion(int version);

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'社区作品署名'**
  String get communityAttribution;

  /// 尚未验证社区作者时的署名按钮文字
  ///
  /// In zh, this message translates to:
  /// **'署名'**
  String get communityCreditButton;

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'来源'**
  String get communitySourceList;

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'权利声明'**
  String get communityRightsStatement;

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'打开分享页'**
  String get communityOpenShare;

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'无法打开分享页。'**
  String get communityShareOpenFailed;

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'暂时无法查看完整署名。'**
  String get communityAttributionUnavailable;

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'关注的卡组会列在这里，有新版本时会提示你。'**
  String get communityFollowingEmpty;

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'这个卡组已无法在社区查看。'**
  String get communityDeckUnavailable;

  /// 此卡组没有可公开的已发布卡片。
  ///
  /// In zh, this message translates to:
  /// **'这个卡组里的卡片都还是草稿。先把卡片加入学习，再来公开。'**
  String get communityNoSource;

  /// 学习卡片界面文案 cardMoreActions
  ///
  /// In zh, this message translates to:
  /// **'更多操作'**
  String get cardMoreActions;

  /// 在学习卡片背面重新显示顶部栏
  ///
  /// In zh, this message translates to:
  /// **'显示顶部栏'**
  String get showStudyTopBar;

  /// 收起学习卡片背面的顶部栏
  ///
  /// In zh, this message translates to:
  /// **'隐藏顶部栏'**
  String get hideStudyTopBar;

  /// 学习卡片界面文案 cardCopied
  ///
  /// In zh, this message translates to:
  /// **'已复制'**
  String get cardCopied;

  /// 学习卡片界面文案 cardExamples
  ///
  /// In zh, this message translates to:
  /// **'用法示例'**
  String get cardExamples;

  /// 学习卡片界面文案 cardBackExamples
  ///
  /// In zh, this message translates to:
  /// **'背面 · 用法示例'**
  String get cardBackExamples;

  /// 学习卡片界面文案 cardTags
  ///
  /// In zh, this message translates to:
  /// **'标签'**
  String get cardTags;

  /// 学习卡片界面文案 cardUserAttributes
  ///
  /// In zh, this message translates to:
  /// **'卡片属性'**
  String get cardUserAttributes;

  /// 学习卡片界面文案 cardCreditSection
  ///
  /// In zh, this message translates to:
  /// **'署名'**
  String get cardCreditSection;

  /// 学习卡片界面文案 cardFormula
  ///
  /// In zh, this message translates to:
  /// **'公式'**
  String get cardFormula;

  /// 学习卡片界面文案 cardCloze
  ///
  /// In zh, this message translates to:
  /// **'填空'**
  String get cardCloze;

  /// 学习卡片界面文案 cardMoreTags
  ///
  /// In zh, this message translates to:
  /// **'+{count}'**
  String cardMoreTags(int count);

  /// 搜索卡组
  ///
  /// In zh, this message translates to:
  /// **'搜索卡组'**
  String get searchDecks;

  /// 导航菜单
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get navigationMenu;

  /// navStudy
  ///
  /// In zh, this message translates to:
  /// **'学习'**
  String get navStudy;

  /// navProfile
  ///
  /// In zh, this message translates to:
  /// **'我的'**
  String get navProfile;

  /// 服务器未开放社区时的说明
  ///
  /// In zh, this message translates to:
  /// **'这台服务器没有开放社区。'**
  String get navUnavailable;

  /// settingsAccount
  ///
  /// In zh, this message translates to:
  /// **'账号与数据'**
  String get settingsAccount;

  /// 本机学习卡片字号设置
  ///
  /// In zh, this message translates to:
  /// **'学习卡片字号'**
  String get cardTextSize;

  /// 本机学习卡片字号设置
  ///
  /// In zh, this message translates to:
  /// **'较小'**
  String get cardTextSmaller;

  /// 本机学习卡片字号设置
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get cardTextStandard;

  /// 本机学习卡片字号设置
  ///
  /// In zh, this message translates to:
  /// **'较大'**
  String get cardTextLarger;

  /// settingsAppearance
  ///
  /// In zh, this message translates to:
  /// **'外观'**
  String get settingsAppearance;

  /// catalogAllLanguages
  ///
  /// In zh, this message translates to:
  /// **'全部语言'**
  String get catalogAllLanguages;

  /// catalogOtherLanguage
  ///
  /// In zh, this message translates to:
  /// **'其他语言'**
  String get catalogOtherLanguage;

  /// Readable evidence from a command tag
  ///
  /// In zh, this message translates to:
  /// **'命令 {name}'**
  String catalogCommandEvidence(String name);

  /// catalogMatchingCards
  ///
  /// In zh, this message translates to:
  /// **'{count} 张卡练习 {query}'**
  String catalogMatchingCards(int count, String query);

  /// catalogMetadataMatch
  ///
  /// In zh, this message translates to:
  /// **'卡组信息匹配 {query}'**
  String catalogMetadataMatch(String query);

  /// catalogSearchHint
  ///
  /// In zh, this message translates to:
  /// **'输入要查找的概念或命令。'**
  String get catalogSearchHint;

  /// catalogSearchInvalid
  ///
  /// In zh, this message translates to:
  /// **'请输入不超过 120 个字符，且不含控制字符。'**
  String get catalogSearchInvalid;

  /// catalogSearchRateLimited
  ///
  /// In zh, this message translates to:
  /// **'搜索过于频繁，请稍后重试。'**
  String get catalogSearchRateLimited;

  /// catalogSearchUnavailable
  ///
  /// In zh, this message translates to:
  /// **'此服务器暂不支持概念搜索。'**
  String get catalogSearchUnavailable;

  /// catalogClearSearch
  ///
  /// In zh, this message translates to:
  /// **'清除搜索'**
  String get catalogClearSearch;

  /// catalogDifficulty
  ///
  /// In zh, this message translates to:
  /// **'难度'**
  String get catalogDifficulty;

  /// catalogAllDifficulties
  ///
  /// In zh, this message translates to:
  /// **'全部难度'**
  String get catalogAllDifficulties;

  /// catalogIntroductory
  ///
  /// In zh, this message translates to:
  /// **'入门'**
  String get catalogIntroductory;

  /// catalogIntermediate
  ///
  /// In zh, this message translates to:
  /// **'进阶'**
  String get catalogIntermediate;

  /// catalogAdvanced
  ///
  /// In zh, this message translates to:
  /// **'高级'**
  String get catalogAdvanced;

  /// catalogGuestPreviewSignIn
  ///
  /// In zh, this message translates to:
  /// **'登录后可试练此卡组。'**
  String get catalogGuestPreviewSignIn;

  /// catalogSearch
  ///
  /// In zh, this message translates to:
  /// **'搜索社区卡组'**
  String get catalogSearch;

  /// catalogNoSearchResults
  ///
  /// In zh, this message translates to:
  /// **'没有找到匹配的卡组。'**
  String get catalogNoSearchResults;

  /// catalogJoin
  ///
  /// In zh, this message translates to:
  /// **'加入学习'**
  String get catalogJoin;

  /// deckCardCount
  ///
  /// In zh, this message translates to:
  /// **'{count} 张卡片'**
  String deckCardCount(int count);

  /// catalogLearners
  ///
  /// In zh, this message translates to:
  /// **'{count} 人在学'**
  String catalogLearners(int count);

  /// 学习卡片背面标题栏中的当前命令示例和总数
  ///
  /// In zh, this message translates to:
  /// **'用法示例 · 示例 {current} / {total}'**
  String cardBackContextProgress(int current, int total);

  /// Study back end when the next page is unavailable
  ///
  /// In zh, this message translates to:
  /// **'已到底'**
  String get cardBackEnd;

  /// Study back end and gesture for advancing
  ///
  /// In zh, this message translates to:
  /// **'已到底 · 上滑下一张'**
  String get cardBackEndNext;

  /// cardCopyExact
  ///
  /// In zh, this message translates to:
  /// **'复制：{command}'**
  String cardCopyExact(String command);

  /// 界面文案 profileMetric
  ///
  /// In zh, this message translates to:
  /// **'{metric} {count}'**
  String profileMetric(String metric, int count);

  /// Visible label for the Study preview join dock action
  ///
  /// In zh, this message translates to:
  /// **'加入'**
  String get studyPreviewJoinShort;

  /// Continue studying the private copy from a Study preview
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get studyPreviewContinue;

  /// 界面文案 catalogContinue
  ///
  /// In zh, this message translates to:
  /// **'已加入 · 继续学习'**
  String get catalogContinue;

  /// 界面文案 catalogUpdate
  ///
  /// In zh, this message translates to:
  /// **'有新版本 · 更新'**
  String get catalogUpdate;

  /// 界面文案 catalogUpdateTo
  ///
  /// In zh, this message translates to:
  /// **'{title} 有新版本 · 更新到 v{version}'**
  String catalogUpdateTo(String title, int version);

  /// 界面文案 catalogAddVersion
  ///
  /// In zh, this message translates to:
  /// **'加入新版'**
  String get catalogAddVersion;

  /// 界面文案 catalogUpdateCopyHint
  ///
  /// In zh, this message translates to:
  /// **'新版会加入为单独的卡组。旧卡组及其复习记录会保留。'**
  String get catalogUpdateCopyHint;

  /// 卡组原地更新的确认提示
  ///
  /// In zh, this message translates to:
  /// **'会更新现有卡组并保留复习记录。你修改过的卡片会保留原样。作者移除的卡片会离开学习流。'**
  String get catalogUpdateHint;

  /// 原地更新结果计数
  ///
  /// In zh, this message translates to:
  /// **'已更新 {updated} 张，新增 {added} 张，移除 {archived} 张，保留你改过的 {keptLocal} 张。'**
  String catalogUpdateSummary(int updated, int added, int archived, int keptLocal);

  /// 学习卡片停靠操作栏中的重点按钮
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get studyDockSave;

  /// 学习卡片停靠操作栏中已加入重点的按钮
  ///
  /// In zh, this message translates to:
  /// **'已收藏'**
  String get studyDockSaved;

  /// cardMore
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get cardMore;

  /// communityUpdateAction
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get communityUpdateAction;

  /// communityDismissUpdate
  ///
  /// In zh, this message translates to:
  /// **'关闭版本提醒'**
  String get communityDismissUpdate;

  /// catalogDeckAction
  ///
  /// In zh, this message translates to:
  /// **'{action}：{deck}'**
  String catalogDeckAction(String action, String deck);

  /// 界面文案 feedEnd
  ///
  /// In zh, this message translates to:
  /// **'暂时刷完了。'**
  String get feedEnd;

  /// End of the cards that were saved for studying without a connection.
  ///
  /// In zh, this message translates to:
  /// **'手机上保存的卡片已经学完。你的答案已存好，联网后会自动上传。'**
  String get offlineEnd;

  /// 界面文案 communityJoin
  ///
  /// In zh, this message translates to:
  /// **'加入学习'**
  String get communityJoin;

  /// 社区目录及卡组预览 catalogDiscover
  ///
  /// In zh, this message translates to:
  /// **'发现'**
  String get catalogDiscover;

  /// 社区目录及卡组预览 previewTryCards
  ///
  /// In zh, this message translates to:
  /// **'试学 {count} 张'**
  String previewTryCards(int count);

  /// 社区目录及卡组预览 previewSamplePosition
  ///
  /// In zh, this message translates to:
  /// **'第 {number} 张，共 {count} 张'**
  String previewSamplePosition(int number, int count);

  /// 社区目录及卡组预览 previewPracticeOnly
  ///
  /// In zh, this message translates to:
  /// **'试学不计入学习进度。'**
  String get previewPracticeOnly;

  /// 社区目录及卡组预览 previewPrompt
  ///
  /// In zh, this message translates to:
  /// **'题目'**
  String get previewPrompt;

  /// 社区目录及卡组预览 previewAnswer
  ///
  /// In zh, this message translates to:
  /// **'答案'**
  String get previewAnswer;

  /// 社区目录及卡组预览 previewExplanation
  ///
  /// In zh, this message translates to:
  /// **'解析'**
  String get previewExplanation;

  /// 社区目录及卡组预览 previewRevealAnswer
  ///
  /// In zh, this message translates to:
  /// **'查看答案'**
  String get previewRevealAnswer;

  /// 社区目录及卡组预览 previewShowPrompt
  ///
  /// In zh, this message translates to:
  /// **'返回题目'**
  String get previewShowPrompt;

  /// 社区目录及卡组预览 previewViewAll
  ///
  /// In zh, this message translates to:
  /// **'查看全部 {count} 张'**
  String previewViewAll(int count);

  /// 社区目录及卡组预览 previewSourceLicence
  ///
  /// In zh, this message translates to:
  /// **'来源与许可'**
  String get previewSourceLicence;

  /// 社区目录及卡组预览 previewDeckDescription
  ///
  /// In zh, this message translates to:
  /// **'卡组简介'**
  String get previewDeckDescription;

  /// 社区目录及卡组预览 previewOutcomeFallback
  ///
  /// In zh, this message translates to:
  /// **'先试一张，看看能学到什么。'**
  String get previewOutcomeFallback;

  /// 社区目录及卡组预览 previewMore
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get previewMore;

  /// 社区目录及卡组预览 previewRetryFollowing
  ///
  /// In zh, this message translates to:
  /// **'重新加载关注状态'**
  String get previewRetryFollowing;

  /// 界面文案 communityDiffTitle
  ///
  /// In zh, this message translates to:
  /// **'更新了什么'**
  String get communityDiffTitle;

  /// 界面文案 communityDiffVersions
  ///
  /// In zh, this message translates to:
  /// **'第 {from} 版 → 第 {to} 版'**
  String communityDiffVersions(int from, int to);

  /// 界面文案 communityDiffAddedCount
  ///
  /// In zh, this message translates to:
  /// **'新增 {count} 张'**
  String communityDiffAddedCount(int count);

  /// 界面文案 communityDiffEditedCount
  ///
  /// In zh, this message translates to:
  /// **'修改 {count} 张'**
  String communityDiffEditedCount(int count);

  /// 界面文案 communityDiffArchivedCount
  ///
  /// In zh, this message translates to:
  /// **'移除 {count} 张'**
  String communityDiffArchivedCount(int count);

  /// 界面文案 communityDiffKeptCount
  ///
  /// In zh, this message translates to:
  /// **'保留你改过的 {count} 张'**
  String communityDiffKeptCount(int count);

  /// 界面文案 communityDiffUnchangedCount
  ///
  /// In zh, this message translates to:
  /// **'未变更 {count} 张'**
  String communityDiffUnchangedCount(int count);

  /// 界面文案 communityDiffAdded
  ///
  /// In zh, this message translates to:
  /// **'新增'**
  String get communityDiffAdded;

  /// 界面文案 communityDiffEdited
  ///
  /// In zh, this message translates to:
  /// **'修改 · 保留复习历史'**
  String get communityDiffEdited;

  /// 界面文案 communityDiffArchived
  ///
  /// In zh, this message translates to:
  /// **'移除 · 不再出现在学习里，复习记录保留'**
  String get communityDiffArchived;

  /// 界面文案 communityDiffKept
  ///
  /// In zh, this message translates to:
  /// **'保留你改过的内容和复习记录'**
  String get communityDiffKept;

  /// 界面文案 communityDiffLegacy
  ///
  /// In zh, this message translates to:
  /// **'原副本的卡片会保留，此版本的卡片会加入卡组。'**
  String get communityDiffLegacy;

  /// 界面文案 communityDiffFront
  ///
  /// In zh, this message translates to:
  /// **'正面'**
  String get communityDiffFront;

  /// 界面文案 communityDiffBack
  ///
  /// In zh, this message translates to:
  /// **'背面'**
  String get communityDiffBack;

  /// 界面文案 communityDiffLanguage
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get communityDiffLanguage;

  /// 界面文案 communityDiffTags
  ///
  /// In zh, this message translates to:
  /// **'标签'**
  String get communityDiffTags;

  /// 界面文案 communityDiffBefore
  ///
  /// In zh, this message translates to:
  /// **'更新前'**
  String get communityDiffBefore;

  /// 界面文案 communityDiffAfter
  ///
  /// In zh, this message translates to:
  /// **'更新后'**
  String get communityDiffAfter;

  /// 界面文案 communityDiffEmptyField
  ///
  /// In zh, this message translates to:
  /// **'空白'**
  String get communityDiffEmptyField;

  /// 界面文案 communityDiffLoading
  ///
  /// In zh, this message translates to:
  /// **'正在加载卡片变更…'**
  String get communityDiffLoading;

  /// 界面文案 communityDiffMore
  ///
  /// In zh, this message translates to:
  /// **'加载更多变更'**
  String get communityDiffMore;

  /// 界面文案 communityDiffRefresh
  ///
  /// In zh, this message translates to:
  /// **'重新加载变更'**
  String get communityDiffRefresh;

  /// 界面文案 communityDiffStale
  ///
  /// In zh, this message translates to:
  /// **'卡组已有变化，请重新加载以查看当前变更。'**
  String get communityDiffStale;

  /// 界面文案 communityOverlapTitle
  ///
  /// In zh, this message translates to:
  /// **'你可能已有这些卡片'**
  String get communityOverlapTitle;

  /// 界面文案 communityOverlapCount
  ///
  /// In zh, this message translates to:
  /// **'共 {total} 张卡片，其中 {count} 张重叠'**
  String communityOverlapCount(int count, int total);

  /// 界面文案 communityOverlapPartial
  ///
  /// In zh, this message translates to:
  /// **'共 {total} 张卡片，至少 {count} 张重叠'**
  String communityOverlapPartial(int count, int total);

  /// 界面文案 communityOverlapLineage
  ///
  /// In zh, this message translates to:
  /// **'来自同一个社区卡组'**
  String get communityOverlapLineage;

  /// 界面文案 communityOverlapOpen
  ///
  /// In zh, this message translates to:
  /// **'打开 {title}'**
  String communityOverlapOpen(String title);

  /// 界面文案 communityOverlapMore
  ///
  /// In zh, this message translates to:
  /// **'还有其他卡组存在重叠。'**
  String get communityOverlapMore;

  /// 界面文案 communityOverlapJoin
  ///
  /// In zh, this message translates to:
  /// **'仍然加入'**
  String get communityOverlapJoin;

  /// 界面文案 settingsAdvanced
  ///
  /// In zh, this message translates to:
  /// **'高级'**
  String get settingsAdvanced;

  /// 界面文案 keyPointsTitle
  ///
  /// In zh, this message translates to:
  /// **'要点整理'**
  String get keyPointsTitle;

  /// 界面文案 serverInfoLastRefreshed
  ///
  /// In zh, this message translates to:
  /// **'已保存的服务器信息 · 上次更新于 {date}'**
  String serverInfoLastRefreshed(String date);

  /// 界面文案 serverInfoRefreshUnknown
  ///
  /// In zh, this message translates to:
  /// **'已保存的服务器信息 · 更新时间未知'**
  String get serverInfoRefreshUnknown;

  /// 界面文案 listenMode
  ///
  /// In zh, this message translates to:
  /// **'自动朗读'**
  String get listenMode;

  /// 界面文案 listenModeDescription
  ///
  /// In zh, this message translates to:
  /// **'打开卡片时读正面，翻面时读第一个例句'**
  String get listenModeDescription;

  /// 界面文案 pronunciationRate
  ///
  /// In zh, this message translates to:
  /// **'朗读速度'**
  String get pronunciationRate;

  /// 界面文案 pronunciationSpeak
  ///
  /// In zh, this message translates to:
  /// **'朗读：{text}'**
  String pronunciationSpeak(String text);

  /// 界面文案 pronunciationMissingVoice
  ///
  /// In zh, this message translates to:
  /// **'请在 Android 文字转语音设置中安装 {language} 的离线语音。'**
  String pronunciationMissingVoice(String language);

  /// 设备没有注册文字转语音服务
  ///
  /// In zh, this message translates to:
  /// **'这部手机没有安装文字转语音服务。'**
  String get pronunciationNoService;

  /// 前往隐私页启用服务端发音的入口
  ///
  /// In zh, this message translates to:
  /// **'启用服务端发音'**
  String get pronunciationEnableServer;

  /// 外部语音用途的接收方说明
  ///
  /// In zh, this message translates to:
  /// **'语音服务是 ElevenLabs。'**
  String get pronunciationRecipient;

  /// 界面文案 pronunciationSettings
  ///
  /// In zh, this message translates to:
  /// **'文字转语音设置'**
  String get pronunciationSettings;

  /// 界面文案 pronunciationUnavailable
  ///
  /// In zh, this message translates to:
  /// **'暂时无法朗读。'**
  String get pronunciationUnavailable;

  /// AI 助手界面文案 byoAiTitle
  ///
  /// In zh, this message translates to:
  /// **'使用自己的 AI'**
  String get byoAiTitle;

  /// AI 助手界面文案 byoAiEnable
  ///
  /// In zh, this message translates to:
  /// **'使用自己的 AI 服务'**
  String get byoAiEnable;

  /// AI 助手界面文案 byoAiSettingsHint
  ///
  /// In zh, this message translates to:
  /// **'讲解和例句由你选择的 AI 服务生成，手机直接连接它，费用由它向你收取。支持 OpenAI 格式的服务都可以用。'**
  String get byoAiSettingsHint;

  /// AI 助手界面文案 byoAiBase
  ///
  /// In zh, this message translates to:
  /// **'服务地址'**
  String get byoAiBase;

  /// AI 助手界面文案 byoAiKey
  ///
  /// In zh, this message translates to:
  /// **'密钥'**
  String get byoAiKey;

  /// AI 助手界面文案 byoAiKeySaved
  ///
  /// In zh, this message translates to:
  /// **'已保存，留空则不变'**
  String get byoAiKeySaved;

  /// AI 助手界面文案 byoAiModel
  ///
  /// In zh, this message translates to:
  /// **'模型'**
  String get byoAiModel;

  /// AI 助手界面文案 byoAiDailyCap
  ///
  /// In zh, this message translates to:
  /// **'每天最多使用次数'**
  String get byoAiDailyCap;

  /// AI 助手界面文案 byoAiCapHint
  ///
  /// In zh, this message translates to:
  /// **'1 到 200 次，防止费用超出预期。选模型和测试连接也计入。'**
  String get byoAiCapHint;

  /// AI 助手界面文案 byoAiFetchModels
  ///
  /// In zh, this message translates to:
  /// **'从列表里选模型'**
  String get byoAiFetchModels;

  /// AI 助手界面文案 byoAiTest
  ///
  /// In zh, this message translates to:
  /// **'测试连接'**
  String get byoAiTest;

  /// AI 助手界面文案 byoAiSave
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get byoAiSave;

  /// AI 助手界面文案 byoAiWithdraw
  ///
  /// In zh, this message translates to:
  /// **'停止使用'**
  String get byoAiWithdraw;

  /// AI 助手界面文案 byoAiDelete
  ///
  /// In zh, this message translates to:
  /// **'删除密钥和设置'**
  String get byoAiDelete;

  /// AI 助手界面文案 byoAiConsentTitle
  ///
  /// In zh, this message translates to:
  /// **'允许使用此 AI 服务？'**
  String get byoAiConsentTitle;

  /// AI 助手界面文案 byoAiConsentText
  ///
  /// In zh, this message translates to:
  /// **'解释和生成例句时，手机会把卡片文字和你输入的问题直接发给此服务。检查句子时，还会发送你写的句子。服务可能存储这些文字并对请求收费。你可以在此撤回同意。'**
  String get byoAiConsentText;

  /// AI 助手界面文案 byoAiCleartextWarning
  ///
  /// In zh, this message translates to:
  /// **'此地址使用未加密的 HTTP。局域网中的其他人可能读到密钥和文字。仅在信任此网络时继续。'**
  String get byoAiCleartextWarning;

  /// AI 助手界面文案 byoAiAgree
  ///
  /// In zh, this message translates to:
  /// **'同意并继续'**
  String get byoAiAgree;

  /// AI 助手界面文案 byoAiInvalid
  ///
  /// In zh, this message translates to:
  /// **'请检查地址、密钥、模型和每天的次数。地址要用 https，本机和局域网地址可以用 http。'**
  String get byoAiInvalid;

  /// AI 助手界面文案 byoAiLimitReached
  ///
  /// In zh, this message translates to:
  /// **'今天的 AI 请求已达上限。'**
  String get byoAiLimitReached;

  /// AI 助手界面文案 byoAiUnavailable
  ///
  /// In zh, this message translates to:
  /// **'暂时无法从自带 AI 服务获取结果。'**
  String get byoAiUnavailable;

  /// AI 助手界面文案 byoAiModelsUnavailable
  ///
  /// In zh, this message translates to:
  /// **'无法获取模型列表。可以手动输入模型 ID，再测试连接。'**
  String get byoAiModelsUnavailable;

  /// AI 助手界面文案 byoAiConnected
  ///
  /// In zh, this message translates to:
  /// **'连接正常'**
  String get byoAiConnected;

  /// AI 助手界面文案 byoAiSaved
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get byoAiSaved;

  /// AI 助手界面文案 byoAiWithdrawn
  ///
  /// In zh, this message translates to:
  /// **'已停止使用'**
  String get byoAiWithdrawn;

  /// AI 助手界面文案 byoAiDeleted
  ///
  /// In zh, this message translates to:
  /// **'已删除'**
  String get byoAiDeleted;

  /// AI 助手界面文案 byoAiExplain
  ///
  /// In zh, this message translates to:
  /// **'解释这张卡'**
  String get byoAiExplain;

  /// AI 助手界面文案 byoAiExamples
  ///
  /// In zh, this message translates to:
  /// **'更多例句'**
  String get byoAiExamples;

  /// AI 助手界面文案 byoAiCheck
  ///
  /// In zh, this message translates to:
  /// **'检查我的句子'**
  String get byoAiCheck;

  /// AI 助手界面文案 byoAiSentence
  ///
  /// In zh, this message translates to:
  /// **'用卡片中的词或句型写一句话'**
  String get byoAiSentence;

  /// AI 助手界面文案 byoAiDisclosure
  ///
  /// In zh, this message translates to:
  /// **'AI 生成，可能有误'**
  String get byoAiDisclosure;

  /// AI 助手界面文案 byoAiPrivateCopy
  ///
  /// In zh, this message translates to:
  /// **'保存副本到私有卡组'**
  String get byoAiPrivateCopy;

  /// AI 助手界面文案 byoAiSaveNotice
  ///
  /// In zh, this message translates to:
  /// **'选择卡组后，例句会发送到当前学习服务器，并作为草稿卡片保存在该卡组中。'**
  String get byoAiSaveNotice;

  /// AI 助手界面文案 byoAiCopySaved
  ///
  /// In zh, this message translates to:
  /// **'例句已保存为草稿卡片。'**
  String get byoAiCopySaved;

  /// AI 助手界面文案 byoAiNoDeck
  ///
  /// In zh, this message translates to:
  /// **'请先在「我的」中创建私有卡组。'**
  String get byoAiNoDeck;

  /// AI 结果来源和准确性说明
  ///
  /// In zh, this message translates to:
  /// **'手机直连 · AI 生成，可能有误'**
  String get byoAiPhoneSource;

  /// AI 结果来源和准确性说明
  ///
  /// In zh, this message translates to:
  /// **'学习服务器 · AI 生成，可能有误'**
  String get byoAiServerSource;

  /// 登录表单中进入找回密码与邮箱验证页的链接
  ///
  /// In zh, this message translates to:
  /// **'忘记密码？'**
  String get forgotPassword;

  /// 注册表单中告知、条款与资格确认区的标题
  ///
  /// In zh, this message translates to:
  /// **'注册前请确认'**
  String get registrationConsentTitle;

  /// 确认未完成时注册按钮下方的提示
  ///
  /// In zh, this message translates to:
  /// **'勾选以上两项并选择所在地区后即可注册。'**
  String get registrationConsentPending;

  /// One tick that records both the notice and the terms at sign-up.
  ///
  /// In zh, this message translates to:
  /// **'我已阅读隐私告知，并接受服务条款'**
  String get registrationPolicyChoice;

  /// Declaration used when the server serves a single region.
  ///
  /// In zh, this message translates to:
  /// **'我自述居住在“{region}”，并已达到当地的成年年龄'**
  String registrationAdultIn(String region);

  /// Shown while the two sign-up declarations are not ticked.
  ///
  /// In zh, this message translates to:
  /// **'勾选以上两项后即可注册。'**
  String get registrationConsentPendingShort;

  /// 注册表单中年龄与地区自述的用途说明
  ///
  /// In zh, this message translates to:
  /// **'这些信息仅用于确认你能否使用此服务器。未成年人及不支持地区的用户无法在此注册。'**
  String get registrationAgeHint;

  /// 注册时所确认的告知与条款版本
  ///
  /// In zh, this message translates to:
  /// **'版本：{notice} · {terms}'**
  String policyVersions(String notice, String terms);

  /// 注册表单地区选择框的标签
  ///
  /// In zh, this message translates to:
  /// **'地区'**
  String get regionLabel;

  /// 密码输入框的显示按钮
  ///
  /// In zh, this message translates to:
  /// **'显示密码'**
  String get showPassword;

  /// 密码输入框的隐藏按钮
  ///
  /// In zh, this message translates to:
  /// **'隐藏密码'**
  String get hidePassword;

  /// 选择工作区页顶部的说明
  ///
  /// In zh, this message translates to:
  /// **'选择要进入学习的工作区。'**
  String get workspaceIntro;

  /// 选择工作区页下方账户操作区的标题
  ///
  /// In zh, this message translates to:
  /// **'账号'**
  String get workspaceAccountSection;

  /// 设置页显示安装包版本的行标题
  ///
  /// In zh, this message translates to:
  /// **'应用版本'**
  String get appVersionTitle;

  /// 未登录时学习页的标题
  ///
  /// In zh, this message translates to:
  /// **'你的学习流'**
  String get guestStudyTitle;

  /// 未登录时学习页的说明
  ///
  /// In zh, this message translates to:
  /// **'登录后会保存学习进度。从社区加入的卡组会出现在这里，到了该复习的时候卡片会再次出现。'**
  String get guestStudyBody;

  /// 未登录时学习页前往社区的按钮
  ///
  /// In zh, this message translates to:
  /// **'浏览社区卡组'**
  String get guestBrowseCommunity;

  /// 未登录时“我的”页顶部标题
  ///
  /// In zh, this message translates to:
  /// **'尚未登录'**
  String get guestProfileTitle;

  /// 未登录时“我的”页顶部说明
  ///
  /// In zh, this message translates to:
  /// **'浏览社区无需登录。登录后可以学习、保存进度并发布自己的卡组。'**
  String get guestProfileBody;

  /// 未登录点“加入”后登录页顶部的说明
  ///
  /// In zh, this message translates to:
  /// **'登录或免费注册后即可把这个卡组加入你的学习流，完成后会回到这里继续。'**
  String get connectIntentAdd;

  /// 未登录点“关注”后登录页顶部的说明
  ///
  /// In zh, this message translates to:
  /// **'登录或免费注册后即可关注这个卡组并收到更新。'**
  String get connectIntentFollow;

  /// 未登录点“发布卡组”后登录页顶部的说明
  ///
  /// In zh, this message translates to:
  /// **'登录或免费注册后即可发布自己的卡组。'**
  String get connectIntentPublish;

  /// 未登录触发其他需要账户的操作后登录页顶部的说明
  ///
  /// In zh, this message translates to:
  /// **'登录或免费注册后即可继续。'**
  String get connectIntentGeneric;

  /// 登录与注册表单的邮箱校验提示
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的邮箱地址。'**
  String get emailInvalid;

  /// 登录表单密码为空时的提示
  ///
  /// In zh, this message translates to:
  /// **'请输入密码。'**
  String get passwordRequired;

  /// 注册表单密码少于 8 个字符时的提示
  ///
  /// In zh, this message translates to:
  /// **'密码至少需要 8 个字符。'**
  String get passwordTooShort;

  /// 注册表单密码输入框下方的规则说明
  ///
  /// In zh, this message translates to:
  /// **'至少 8 个字符'**
  String get passwordRule;

  /// 注册表单显示名称为空时的提示
  ///
  /// In zh, this message translates to:
  /// **'请输入其他学习者看到的名称。'**
  String get displayNameRequired;

  /// 登录返回 401 时的提示
  ///
  /// In zh, this message translates to:
  /// **'邮箱或密码不正确。请检查后重试，或注册新账号。'**
  String get loginWrongCredentials;

  /// 注册时邮箱已被使用
  ///
  /// In zh, this message translates to:
  /// **'该邮箱已注册，请直接登录。'**
  String get registerEmailTaken;

  /// 注册返回 400 时的提示
  ///
  /// In zh, this message translates to:
  /// **'服务器未接受这些信息。请检查邮箱、密码和显示名称后重试。'**
  String get registerCheckFields;

  /// 登录或注册请求过于频繁时的提示
  ///
  /// In zh, this message translates to:
  /// **'尝试过于频繁，请稍后重试。'**
  String get authTooManyAttempts;

  /// 服务器拒绝新注册（403）时的提示
  ///
  /// In zh, this message translates to:
  /// **'此服务器当前不接受新账号注册。已有账号仍可登录。'**
  String get registerClosed;

  /// 登录或注册时服务器繁忙或暂时不可用的提示
  ///
  /// In zh, this message translates to:
  /// **'服务器繁忙或暂时不可用，请稍后重试。'**
  String get authServiceUnavailable;

  /// Community controls: settings entry for hidden decks and blocked authors
  ///
  /// In zh, this message translates to:
  /// **'隐藏的卡组和作者'**
  String get communityHiddenBlocked;

  /// Community controls: hidden decks heading
  ///
  /// In zh, this message translates to:
  /// **'已隐藏的卡组'**
  String get communityHiddenDecks;

  /// Community controls: no hidden decks
  ///
  /// In zh, this message translates to:
  /// **'你还没有隐藏社区卡组。'**
  String get communityHiddenDecksEmpty;

  /// Community controls: unhide a deck
  ///
  /// In zh, this message translates to:
  /// **'重新显示'**
  String get communityUnhide;

  /// Community controls: blocked authors heading
  ///
  /// In zh, this message translates to:
  /// **'屏蔽的作者'**
  String get communityBlockedAuthors;

  /// Community controls: no blocked authors
  ///
  /// In zh, this message translates to:
  /// **'你还没有屏蔽作者。'**
  String get communityBlockedAuthorsEmpty;

  /// Community controls: unblock an author
  ///
  /// In zh, this message translates to:
  /// **'取消屏蔽'**
  String get communityUnblock;

  /// Community lists: load the next page
  ///
  /// In zh, this message translates to:
  /// **'加载更多'**
  String get communityLoadMore;

  /// Publish sheet: discard a pending proposal
  ///
  /// In zh, this message translates to:
  /// **'不公开'**
  String get communityDiscardProposal;

  /// Publish sheet: proposal discarded notice
  ///
  /// In zh, this message translates to:
  /// **'没有公开。'**
  String get communityProposalDiscarded;

  /// Community: author removes a published deck
  ///
  /// In zh, this message translates to:
  /// **'停止公开'**
  String get communityUnpublish;

  /// Community: unpublish confirmation
  ///
  /// In zh, this message translates to:
  /// **'别人将无法再找到或加入这个卡组。已经加入的人会保留自己的那一份。'**
  String get communityUnpublishConfirm;

  /// Community: unpublish done
  ///
  /// In zh, this message translates to:
  /// **'已停止公开。'**
  String get communityUnpublished;

  /// Community: open card reports on the author’s published decks
  ///
  /// In zh, this message translates to:
  /// **'别人反馈的问题'**
  String get communityOwnerReports;

  /// Community: no open card reports
  ///
  /// In zh, this message translates to:
  /// **'没有人反馈问题。'**
  String get communityOwnerReportsEmpty;

  /// Community: reported card position and version
  ///
  /// In zh, this message translates to:
  /// **'第 {position} 张卡 · 版本 {version}'**
  String communityReportedCard(int position, int version);

  /// Content editor: delete card action
  ///
  /// In zh, this message translates to:
  /// **'删除卡片'**
  String get contentDeleteCard;

  /// Content editor: delete card confirmation
  ///
  /// In zh, this message translates to:
  /// **'这张卡片和它的复习进度会永久删除，无法恢复。'**
  String get contentDeleteCardConfirm;

  /// Content editor: card deleted notice
  ///
  /// In zh, this message translates to:
  /// **'卡片已删除'**
  String get contentCardDeleted;

  /// Settings: plan usage screen title
  ///
  /// In zh, this message translates to:
  /// **'本月用量'**
  String get usageTitle;

  /// Usage: billing period label
  ///
  /// In zh, this message translates to:
  /// **'{period}'**
  String usagePeriod(String period);

  /// Usage: TTS characters metric
  ///
  /// In zh, this message translates to:
  /// **'生成语音的字数'**
  String get usageTtsChars;

  /// Usage: MCP calls metric
  ///
  /// In zh, this message translates to:
  /// **'AI 助手操作次数'**
  String get usageMcpCalls;

  /// Usage: card writes metric
  ///
  /// In zh, this message translates to:
  /// **'新增和修改的卡片'**
  String get usageCardWrites;

  /// Usage: used of a monthly limit
  ///
  /// In zh, this message translates to:
  /// **'已用 {used} / {limit}'**
  String usageOf(String used, String limit);

  /// Usage: used without a limit
  ///
  /// In zh, this message translates to:
  /// **'已用 {used} · 不限额'**
  String usageNoLimit(String used);

  /// Usage: reserved but not yet settled amount
  ///
  /// In zh, this message translates to:
  /// **'{held} 为进行中的任务预留'**
  String usageHeld(String held);

  /// Usage: load failed
  ///
  /// In zh, this message translates to:
  /// **'暂时读不到用量。'**
  String get usageUnavailable;

  /// Button that opens the system file picker for a deck file to import.
  ///
  /// In zh, this message translates to:
  /// **'选择文件'**
  String get contentChooseFile;

  /// Tooltip of the button that removes the chosen import file.
  ///
  /// In zh, this message translates to:
  /// **'移除文件'**
  String get contentClearFile;

  /// Shown when the chosen import file exceeds the size limit.
  ///
  /// In zh, this message translates to:
  /// **'文件超过 {megabytes} MB，无法导入。'**
  String contentFileTooLarge(int megabytes);

  /// Shown when the chosen import file has an unsupported extension.
  ///
  /// In zh, this message translates to:
  /// **'请选择 .csv、.tsv、.txt、.apkg 或 .json 文件。'**
  String get contentFileUnsupported;

  /// Shown when the chosen import file could not be read.
  ///
  /// In zh, this message translates to:
  /// **'无法读取该文件，请重新选择。'**
  String get contentFileUnreadable;

  /// Button that exports the open deck as a portable JSON file and opens the share sheet.
  ///
  /// In zh, this message translates to:
  /// **'存成文件'**
  String get contentExportFile;

  /// Confirmation after the deck export file was handed to the share sheet.
  ///
  /// In zh, this message translates to:
  /// **'卡组文件已经准备好'**
  String get contentExported;

  /// Shown when the server accepted a paid explanation that is still running.
  ///
  /// In zh, this message translates to:
  /// **'完整解释仍在生成，先显示要点整理。'**
  String get explainStillPreparing;

  /// Button that fetches a still-running server explanation with the same request ID, without a new charge.
  ///
  /// In zh, this message translates to:
  /// **'再次查看'**
  String get explainCheckAgain;

  /// Short study-dock label for telling the scheduler the answer was not recalled.
  ///
  /// In zh, this message translates to:
  /// **'没记住'**
  String get recallFailedShort;

  /// Full label and tooltip for the not-recalled action on the card back.
  ///
  /// In zh, this message translates to:
  /// **'没记住，尽快再复习'**
  String get recallFailedAction;

  /// Full label for clearing the not-recalled mark before leaving the card.
  ///
  /// In zh, this message translates to:
  /// **'撤销“没记住”'**
  String get recallFailedUndo;

  /// Heading of the review activity section in the statistics sheet.
  ///
  /// In zh, this message translates to:
  /// **'学习节奏'**
  String get activityTitle;

  /// Current run of days with at least one review.
  ///
  /// In zh, this message translates to:
  /// **'{days, plural, =0{复习一张卡片，开始连续学习} other{连续学习 {days} 天}}'**
  String activityStreak(int days);

  /// Caption above the past review bars.
  ///
  /// In zh, this message translates to:
  /// **'最近 14 天的复习'**
  String get activityReviews;

  /// Caption above the upcoming due bars.
  ///
  /// In zh, this message translates to:
  /// **'未来 7 天要复习的卡片'**
  String get activityUpcoming;

  /// Accessible value of one activity bar.
  ///
  /// In zh, this message translates to:
  /// **'{day}：{count}'**
  String activityDay(String day, int count);

  /// Shown when the activity request failed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法加载学习节奏'**
  String get activityUnavailable;

  /// Heading of the daily new-card limit.
  ///
  /// In zh, this message translates to:
  /// **'每天的新卡'**
  String get dailyNewTitle;

  /// Explains the daily new-card limit.
  ///
  /// In zh, this message translates to:
  /// **'只限制没学过的卡片。每天凌晨 4 点重新计算。'**
  String get dailyNewHelp;

  /// Choice that removes the daily new-card limit.
  ///
  /// In zh, this message translates to:
  /// **'不限'**
  String get dailyNewNoLimit;

  /// New cards introduced so far today.
  ///
  /// In zh, this message translates to:
  /// **'今天已学 {count} 张新卡'**
  String dailyNewToday(int count);

  /// Empty feed text when a daily new-card limit has been reached.
  ///
  /// In zh, this message translates to:
  /// **'今天的新卡已经学完，暂时没有到期的复习。'**
  String get feedEmptyDailyLimit;

  /// Button that opens the study schedule from an empty feed.
  ///
  /// In zh, this message translates to:
  /// **'调整每天的新卡'**
  String get feedEmptyAdjustLimit;

  /// Button that permanently deletes the open deck.
  ///
  /// In zh, this message translates to:
  /// **'删除卡组'**
  String get contentDeleteDeck;

  /// Confirmation before deleting a deck.
  ///
  /// In zh, this message translates to:
  /// **'“{title}”和其中全部卡片、复习进度会永久删除，无法恢复。'**
  String contentDeleteDeckConfirm(String title);

  /// Shown after a deck was deleted.
  ///
  /// In zh, this message translates to:
  /// **'卡组已删除'**
  String get contentDeckDeleted;

  /// Button that opens the plain-text list importer.
  ///
  /// In zh, this message translates to:
  /// **'粘贴词表'**
  String get contentPaste;

  /// Explains the accepted plain-text list formats.
  ///
  /// In zh, this message translates to:
  /// **'每行一张卡片，先正面后背面。中间用短横线、冒号或制表符隔开；两种文字之间只空一格也可以，例如「apple - 苹果」或「apple 苹果」。也可以用 Q: 和 A: 分行书写。'**
  String get contentPasteHint;

  /// Label of the plain-text list field.
  ///
  /// In zh, this message translates to:
  /// **'词表'**
  String get contentPasteField;

  /// Number of cards recognised in the pasted list.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{还没有识别到卡片。} other{识别到 {count} 张卡片。}}'**
  String contentPasteFound(int count);

  /// Lines without a recognisable back side.
  ///
  /// In zh, this message translates to:
  /// **'{count} 行没有背面，将被跳过。'**
  String contentPasteSkipped(int count);

  /// Shown when the pasted list is too long.
  ///
  /// In zh, this message translates to:
  /// **'每次最多导入 {count} 张卡片。'**
  String contentPasteTooMany(int count);

  /// Tooltip of the explanation button beside a favourite card.
  ///
  /// In zh, this message translates to:
  /// **'解释这张卡片'**
  String get explainCard;

  /// Shown when the server has no AI result for examples or a sentence check.
  ///
  /// In zh, this message translates to:
  /// **'此服务器的 AI 暂时无法完成这项任务。请稍后重试，或在“设置 › AI 助手”中使用自己的 AI 服务。'**
  String get aiTaskUnavailable;

  /// Opens swiping through community cards without studying them.
  ///
  /// In zh, this message translates to:
  /// **'浏览社区卡片'**
  String get communityBrowse;

  /// Shown when there are no more community cards to browse.
  ///
  /// In zh, this message translates to:
  /// **'社区卡片都看过了，过些时候再来看看。'**
  String get communityBrowseEmpty;

  /// Leaves community browsing for the learner’s own cards.
  ///
  /// In zh, this message translates to:
  /// **'回到我的卡片'**
  String get communityBrowseBack;

  /// Shown on the study screen of a learner without any cards.
  ///
  /// In zh, this message translates to:
  /// **'还没有可学的卡片。先选一个现成的卡组，去社区找一个，或自己写几张。'**
  String get studyListEmpty;

  /// Due and new cards of one deck in the deck picker.
  ///
  /// In zh, this message translates to:
  /// **'到期 {due} · 新卡 {fresh}'**
  String studyListCounts(int due, int fresh);

  /// Button that keeps a deck but leaves it out of All decks.
  ///
  /// In zh, this message translates to:
  /// **'移出全部卡组'**
  String get studyListLeaveOut;

  /// Button that puts a deck back into All decks.
  ///
  /// In zh, this message translates to:
  /// **'加回全部卡组'**
  String get studyListInclude;

  /// Marks a deck that is left out of All decks.
  ///
  /// In zh, this message translates to:
  /// **'不在全部卡组中'**
  String get studyListExcluded;

  /// Title when no due or new cards are left to study.
  ///
  /// In zh, this message translates to:
  /// **'现在都学完了'**
  String get studyDone;

  /// When the next card is due, already formatted for the locale.
  ///
  /// In zh, this message translates to:
  /// **'下次学习：{when}'**
  String studyNextDue(String when);

  /// The next cards are due on the next study day.
  ///
  /// In zh, this message translates to:
  /// **'下次学习：明天'**
  String get studyNextDueTomorrow;

  /// Practises cards that are not due yet. Each answer still counts as a review.
  ///
  /// In zh, this message translates to:
  /// **'继续练习'**
  String get studyPractice;

  /// Explains practice below the finished state.
  ///
  /// In zh, this message translates to:
  /// **'练习的是还没到期的卡片，作答仍会计入复习。'**
  String get studyPracticeHint;

  /// Title when every card has been practised once.
  ///
  /// In zh, this message translates to:
  /// **'每张卡片都练过了'**
  String get practiceDone;

  /// Leaves practice for the normal study queue.
  ///
  /// In zh, this message translates to:
  /// **'回到学习'**
  String get practiceBack;

  /// Today's result on the finished screen.
  ///
  /// In zh, this message translates to:
  /// **'今天复习了 {count} 次'**
  String studyTodayReviews(int count);

  /// Cards left to study today, under the deck name in the Study title bar.
  ///
  /// In zh, this message translates to:
  /// **'还有 {count} 张要学'**
  String studyLeftLabel(int count);

  /// Shown while dragging far enough that letting go moves on.
  ///
  /// In zh, this message translates to:
  /// **'松手看下一张'**
  String get swipeReleaseNext;

  /// Shown while dragging far enough that letting go moves back.
  ///
  /// In zh, this message translates to:
  /// **'松手回到上一张'**
  String get swipeReleasePrevious;

  /// Takes back the answer to the previous card while it is still on this phone.
  ///
  /// In zh, this message translates to:
  /// **'撤销刚才的作答'**
  String get undoAnswer;

  /// Second choice on the empty study screen, opens the learner's own content.
  ///
  /// In zh, this message translates to:
  /// **'创建或导入卡片'**
  String get studyCreateOrImport;

  /// Shown on the community button right after adding a deck, while it is being saved.
  ///
  /// In zh, this message translates to:
  /// **'已加入'**
  String get catalogAdded;

  /// Button that starts selecting decks to add together.
  ///
  /// In zh, this message translates to:
  /// **'选几个一起加入'**
  String get catalogSelect;

  /// Screen reader action that ticks one deck while selecting.
  ///
  /// In zh, this message translates to:
  /// **'选择'**
  String get catalogPick;

  /// Title while selecting decks.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 个'**
  String catalogSelected(int count);

  /// Button that adds every selected deck.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{加入卡组} other{加入 {count} 个卡组}}'**
  String catalogAddSelected(int count);

  /// Shown while the selected decks are being added.
  ///
  /// In zh, this message translates to:
  /// **'正在加入…'**
  String get catalogAdding;

  /// Shown when selecting more decks than can be added together.
  ///
  /// In zh, this message translates to:
  /// **'一次最多加入 {count} 个卡组。'**
  String catalogSelectLimit(int count);

  /// All selected decks were added.
  ///
  /// In zh, this message translates to:
  /// **'已加入 {count} 个卡组'**
  String catalogBatchAdded(int count);

  /// Some selected decks could not be added.
  ///
  /// In zh, this message translates to:
  /// **'已加入 {added} 个，共选 {total} 个。其余的仍在选择中。'**
  String catalogBatchPartial(int added, int total);

  /// None of the selected decks could be added.
  ///
  /// In zh, this message translates to:
  /// **'没有加入任何卡组，仍保留选择。'**
  String get catalogBatchNone;

  /// Reason a deck was left out when adding several.
  ///
  /// In zh, this message translates to:
  /// **'和你已有的卡片重复，请单独加入再决定。'**
  String get catalogBatchOverlap;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'备份或搬家'**
  String get backupTitle;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'存一份副本，或搬到另一台服务器'**
  String get backupHint;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'备份是一个文件，包含你的全部卡组、图片、声音，以及每张卡片记得有多牢。可以妥善保存，也可以在另一个服务器上恢复，例如你自己运行的服务器。'**
  String get backupIntro;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'这个服务器版本较旧，备份只包含卡片，不包含学习进度。'**
  String get backupNoProgress;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'保存备份'**
  String get backupSave;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'恢复备份'**
  String get backupRestore;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'连续天数、每日记录和你分享的卡组留在这个账号里。这个账号不会被更改或删除。'**
  String get backupStays;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'第 {done} 个，共 {total} 个：{deck}'**
  String backupStep(int done, int total, String deck);

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'已保存 {decks} 个卡组，其中 {cards} 张卡片带有学习进度。'**
  String backupSaved(int decks, int cards);

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'新增 {decks} 个卡组，{cards} 张卡片恢复了学习进度。'**
  String backupRestored(int decks, int cards);

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'有 {decks} 个卡组这里已经有了，没有重复添加。'**
  String backupAlreadyHere(int decks);

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'图片和声音太大，以下卡组只保存了文字：{decks}'**
  String backupWithoutMedia(String decks);

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'没有包含：{decks}'**
  String backupFailed(String decks);

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'中途停下了。请检查网络后重试。再次恢复同一个文件会接着完成。'**
  String get backupInterrupted;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'这不是 Memoswish 的备份，或者文件已损坏。'**
  String get backupUnreadable;

  /// Back up or move your cards.
  ///
  /// In zh, this message translates to:
  /// **'这个备份来自更新版本的 Memoswish。请先更新 App 再试。'**
  String get backupNewer;

  /// Daily study reminder.
  ///
  /// In zh, this message translates to:
  /// **'每日提醒'**
  String get reminderTitle;

  /// Daily study reminder.
  ///
  /// In zh, this message translates to:
  /// **'只在当天还没学习时提醒'**
  String get reminderHint;

  /// Daily study reminder.
  ///
  /// In zh, this message translates to:
  /// **'手机设置中关闭了 Memoswish 的通知，请先打开。'**
  String get reminderBlocked;

  /// Daily study reminder.
  ///
  /// In zh, this message translates to:
  /// **'提醒时间'**
  String get reminderTime;

  /// Daily study reminder.
  ///
  /// In zh, this message translates to:
  /// **'今天的卡片准备好了。'**
  String get reminderNotification;

  /// Notice about a newer app version.
  ///
  /// In zh, this message translates to:
  /// **'Memoswish {version} 已发布'**
  String updateTitle(String version);

  /// Notice about a newer app version.
  ///
  /// In zh, this message translates to:
  /// **'从网站下载新版本，卡片和学习进度保持不变。'**
  String get updateHint;

  /// Finding and sharing community decks.
  ///
  /// In zh, this message translates to:
  /// **'分享卡组'**
  String get communityShare;

  /// Finding and sharing community decks.
  ///
  /// In zh, this message translates to:
  /// **'排列方式'**
  String get catalogSort;

  /// Finding and sharing community decks.
  ///
  /// In zh, this message translates to:
  /// **'最多人学'**
  String get catalogSortPopular;

  /// Finding and sharing community decks.
  ///
  /// In zh, this message translates to:
  /// **'最新'**
  String get catalogSortNewest;

  /// Making and importing cards.
  ///
  /// In zh, this message translates to:
  /// **'无法读取这个文件里的文字。请在表格软件中另存为“CSV UTF-8”，再重新选择。'**
  String get contentFileEncoding;

  /// Making and importing cards.
  ///
  /// In zh, this message translates to:
  /// **'改为粘贴 JSON'**
  String get contentImportJson;

  /// Making and importing cards.
  ///
  /// In zh, this message translates to:
  /// **'语言代码，例如 en-US'**
  String get contentLanguageCode;

  /// Making and importing cards.
  ///
  /// In zh, this message translates to:
  /// **'双向学习'**
  String get contentTwoWay;

  /// Making and importing cards.
  ///
  /// In zh, this message translates to:
  /// **'再加一张先显示背面的卡片。'**
  String get contentTwoWayHint;

  /// Making and importing cards.
  ///
  /// In zh, this message translates to:
  /// **'保存，写下一张'**
  String get contentSaveAnother;

  /// Making and importing cards.
  ///
  /// In zh, this message translates to:
  /// **'已保存，继续写下一张。'**
  String get contentSavedNext;

  /// Making and importing cards.
  ///
  /// In zh, this message translates to:
  /// **'会分成 {decks} 个卡组，每个最多 {count} 张。'**
  String contentPasteSplit(int decks, int count);

  /// 我公开的卡组页面标题
  ///
  /// In zh, this message translates to:
  /// **'公开的卡组'**
  String get sharedDecksTitle;

  /// 已公开卡组分组标题
  ///
  /// In zh, this message translates to:
  /// **'所有人都能找到'**
  String get sharedDecksPublic;

  /// 尚未公开卡组
  ///
  /// In zh, this message translates to:
  /// **'还没有公开过卡组。公开后，别人可以找到它并一起学习。'**
  String get sharedDecksEmpty;

  /// 公开卡组的说明
  ///
  /// In zh, this message translates to:
  /// **'公开后，社区里的人都能找到、学习和复制这个卡组。你的学习进度不会公开。'**
  String get publishIntro;

  /// 选择要公开的卡组
  ///
  /// In zh, this message translates to:
  /// **'卡组'**
  String get publishDeck;

  /// 未选择卡组
  ///
  /// In zh, this message translates to:
  /// **'先选一个卡组。'**
  String get publishDeckMissing;

  /// 没有可公开的卡组
  ///
  /// In zh, this message translates to:
  /// **'还没有可以公开的卡组。先在“我的内容”里新建一个，或加几张卡片。'**
  String get publishNoDecks;

  /// 卡组已公开的标记
  ///
  /// In zh, this message translates to:
  /// **'已公开'**
  String get publishAlreadyPublic;

  /// 超过公开张数上限
  ///
  /// In zh, this message translates to:
  /// **'公开的卡组最多 {limit} 张卡片。这里有 {count} 张，会公开前 {limit} 张。'**
  String publishTooMany(int limit, int count);

  /// 草稿不公开
  ///
  /// In zh, this message translates to:
  /// **'{count} 张草稿不会公开。'**
  String publishDraftsStay(int count);

  /// 更新已公开卡组的页面标题
  ///
  /// In zh, this message translates to:
  /// **'更新公开的卡组'**
  String get publishUpdateTitle;

  /// 更新而不是重复公开
  ///
  /// In zh, this message translates to:
  /// **'这个卡组已经公开（版本 {version}）。这次会更新它，不会多出一份。'**
  String publishUpdateHint(int version);

  /// 确认更新公开卡组
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get publishUpdateAction;

  /// 公开名字说明
  ///
  /// In zh, this message translates to:
  /// **'会显示在卡组旁边。别人看不到你的账号名和邮箱。'**
  String get publishNameHint;

  /// 未填写公开名字
  ///
  /// In zh, this message translates to:
  /// **'填一个公开名字。'**
  String get publishNameMissing;

  /// 卡片来源问题
  ///
  /// In zh, this message translates to:
  /// **'这些卡片是哪来的？'**
  String get publishOrigin;

  /// 卡片由本人编写
  ///
  /// In zh, this message translates to:
  /// **'是我自己写的'**
  String get publishOriginMine;

  /// 卡片使用了他人内容
  ///
  /// In zh, this message translates to:
  /// **'用了别人的内容'**
  String get publishOriginOthers;

  /// 他人内容举例
  ///
  /// In zh, this message translates to:
  /// **'比如课本、网站或别人的卡组'**
  String get publishOriginOthersHint;

  /// 未选择来源
  ///
  /// In zh, this message translates to:
  /// **'选一项，别人才知道内容从哪来。'**
  String get publishOriginMissing;

  /// 来源填写提示
  ///
  /// In zh, this message translates to:
  /// **'书名、网址或作者'**
  String get publishSourcesHint;

  /// 未填写来源
  ///
  /// In zh, this message translates to:
  /// **'至少写一个来源。'**
  String get publishSourcesMissing;

  /// 本人编写的来源说明
  ///
  /// In zh, this message translates to:
  /// **'{name} 自己编写'**
  String publishOwnSource(String name);

  /// 进入公开前的核对
  ///
  /// In zh, this message translates to:
  /// **'预览'**
  String get publishContinue;

  /// 公开前核对页面标题
  ///
  /// In zh, this message translates to:
  /// **'公开前看一遍'**
  String get publishReviewTitle;

  /// 公开作者
  ///
  /// In zh, this message translates to:
  /// **'作者 {name}'**
  String publishBy(String name);

  /// 改动说明标签
  ///
  /// In zh, this message translates to:
  /// **'改动'**
  String get publishChangesLabel;

  /// CC BY-SA 的通俗说明
  ///
  /// In zh, this message translates to:
  /// **'别人可以复制和修改，但要写明来自你，并用同样的方式分享。'**
  String get publishLicence;

  /// 未勾选授权
  ///
  /// In zh, this message translates to:
  /// **'勾选后才能公开。'**
  String get publishRightsMissing;

  /// 提案来自外部客户端
  ///
  /// In zh, this message translates to:
  /// **'由 {client} 准备'**
  String publishPreparedBy(String client);

  /// 放弃提案的确认标题
  ///
  /// In zh, this message translates to:
  /// **'不公开这个卡组？'**
  String get publishDiscardTitle;

  /// 放弃提案的确认说明
  ///
  /// In zh, this message translates to:
  /// **'这份待公开的内容会被删除，你自己的卡组不受影响。'**
  String get publishDiscardMessage;

  /// 公开成功
  ///
  /// In zh, this message translates to:
  /// **'卡组已公开'**
  String get publishDoneTitle;

  /// 更新成功
  ///
  /// In zh, this message translates to:
  /// **'公开的卡组已更新'**
  String get publishUpdatedTitle;

  /// 公开成功说明
  ///
  /// In zh, this message translates to:
  /// **'现在大家都能在社区里找到“{title}”。'**
  String publishDoneHint(String title);

  /// 打开公开的卡组
  ///
  /// In zh, this message translates to:
  /// **'在社区里查看'**
  String get publishOpen;

  /// 服务器拒绝公开
  ///
  /// In zh, this message translates to:
  /// **'服务器没有接受这个卡组。检查来源和名字里有没有私人链接或编号，再试一次。'**
  String get publishRefused;

  /// 卡组版本已变化
  ///
  /// In zh, this message translates to:
  /// **'卡组刚刚有变化。返回后再预览一次。'**
  String get publishChanged;

  /// 完成并关闭
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get doneAction;

  /// 离开未保存页面的确认标题
  ///
  /// In zh, this message translates to:
  /// **'放弃没保存的内容？'**
  String get unsavedTitle;

  /// 离开未保存页面的确认说明
  ///
  /// In zh, this message translates to:
  /// **'现在离开，刚才填的内容就没有了。'**
  String get unsavedMessage;

  /// 放弃未保存内容
  ///
  /// In zh, this message translates to:
  /// **'放弃'**
  String get unsavedDiscard;

  /// 返回继续编辑
  ///
  /// In zh, this message translates to:
  /// **'继续编辑'**
  String get unsavedKeep;

  /// Optional credits field when publishing a deck
  ///
  /// In zh, this message translates to:
  /// **'要感谢的人（可不填）'**
  String get publishCredits;

  /// Optional field describing what changed in a new public version
  ///
  /// In zh, this message translates to:
  /// **'改了什么（可不填）'**
  String get publishChanges;

  /// Settings group for the study plan and reminders
  ///
  /// In zh, this message translates to:
  /// **'学习'**
  String get settingsStudy;

  /// Settings group for reading aloud and music
  ///
  /// In zh, this message translates to:
  /// **'声音'**
  String get settingsSound;

  /// Settings group for the community
  ///
  /// In zh, this message translates to:
  /// **'社区'**
  String get settingsCommunity;

  /// Last settings group: advanced and about
  ///
  /// In zh, this message translates to:
  /// **'其他'**
  String get settingsMore;

  /// Opens the list of licences for the packages and the font in the app
  ///
  /// In zh, this message translates to:
  /// **'开放源代码许可'**
  String get settingsLicences;

  /// Hint under Advanced in settings
  ///
  /// In zh, this message translates to:
  /// **'AI 密钥、已连接的应用、服务器和故障排查'**
  String get settingsAdvancedHint;

  /// Current value of a setting that is on
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get settingOn;

  /// Current value of a setting that is off
  ///
  /// In zh, this message translates to:
  /// **'未开启'**
  String get settingOff;

  /// Hint under Study plan in settings
  ///
  /// In zh, this message translates to:
  /// **'新卡、复习和隐藏的卡片'**
  String get learningControlsHint;

  /// Current daily new-card limit shown in settings
  ///
  /// In zh, this message translates to:
  /// **'每天 {count} 张新卡'**
  String studyPlanLimit(int count);

  /// Shown in settings when there is no daily new-card limit
  ///
  /// In zh, this message translates to:
  /// **'新卡不限'**
  String get studyPlanNoLimit;

  /// Hint under Mute everything
  ///
  /// In zh, this message translates to:
  /// **'音乐和朗读都不出声'**
  String get muteAllHint;

  /// Switch that shows community decks and cards
  ///
  /// In zh, this message translates to:
  /// **'显示社区'**
  String get communityShow;

  /// Hint under Show the community
  ///
  /// In zh, this message translates to:
  /// **'关闭后只看自己的内容，已加入的卡组不受影响'**
  String get communityShowHint;

  /// Button that replaces the current background photo
  ///
  /// In zh, this message translates to:
  /// **'换一张照片'**
  String get backgroundChange;

  /// Hint under Account in settings
  ///
  /// In zh, this message translates to:
  /// **'登录方式、设备和你的数据'**
  String get accountHint;

  /// Group on the account page
  ///
  /// In zh, this message translates to:
  /// **'登录'**
  String get accountSignIn;

  /// Group on the account page
  ///
  /// In zh, this message translates to:
  /// **'你的数据'**
  String get accountData;

  /// Hint under Save a backup
  ///
  /// In zh, this message translates to:
  /// **'把全部卡组和进度存成一个文件'**
  String get backupSaveHint;

  /// Hint under Restore a backup
  ///
  /// In zh, this message translates to:
  /// **'从备份文件里取回卡组和进度'**
  String get backupRestoreHint;

  /// Hint under Privacy in settings
  ///
  /// In zh, this message translates to:
  /// **'哪些内容会被共享，由你决定'**
  String get privacyHint;

  /// Button that signs out on this device
  ///
  /// In zh, this message translates to:
  /// **'退出登录'**
  String get signOut;

  /// Title of the sign-out confirmation
  ///
  /// In zh, this message translates to:
  /// **'{action}？'**
  String signOutTitle(String action);

  /// Sign-out confirmation text
  ///
  /// In zh, this message translates to:
  /// **'卡片和进度都保存在服务器上。下次用邮箱和密码登录就能继续。'**
  String get signOutMessage;

  /// Leaves the built-in demo
  ///
  /// In zh, this message translates to:
  /// **'退出演示'**
  String get leaveDemo;

  /// Disconnects from a server without accounts
  ///
  /// In zh, this message translates to:
  /// **'断开连接'**
  String get disconnectServer;

  /// Confirmation text when disconnecting from a server without accounts
  ///
  /// In zh, this message translates to:
  /// **'卡片和进度都保存在服务器上。下次输入服务器地址就能继续。'**
  String get disconnectMessage;

  /// Title of the confirmation before changing server
  ///
  /// In zh, this message translates to:
  /// **'换一台服务器？'**
  String get changeServerTitle;

  /// Signs out and goes to the server address page
  ///
  /// In zh, this message translates to:
  /// **'换一台服务器'**
  String get changeServerAction;

  /// Hint under Use a different server
  ///
  /// In zh, this message translates to:
  /// **'会先退出登录，再输入新的服务器地址'**
  String get changeServerHint;

  /// Group on the Advanced page
  ///
  /// In zh, this message translates to:
  /// **'AI'**
  String get advancedAi;

  /// Group on the Advanced page
  ///
  /// In zh, this message translates to:
  /// **'故障排查'**
  String get advancedTroubleshooting;

  /// Hint under Use your own AI
  ///
  /// In zh, this message translates to:
  /// **'用自己的密钥生成讲解和例句'**
  String get byoAiHint;

  /// Hint under Connect an AI assistant
  ///
  /// In zh, this message translates to:
  /// **'让 Claude 或 Codex 替你做卡片'**
  String get mcpHint;

  /// Software version of the server
  ///
  /// In zh, this message translates to:
  /// **'版本 {version}'**
  String serverVersion(String version);

  /// Note under the usage list
  ///
  /// In zh, this message translates to:
  /// **'服务器可能为每个账号设有上限，每月重新计算。'**
  String get usageHint;

  /// Section title above the target recall slider
  ///
  /// In zh, this message translates to:
  /// **'复习的频率'**
  String get retentionTitle;

  /// Note under the empty hidden-card list
  ///
  /// In zh, this message translates to:
  /// **'学习时可以在“更多”里隐藏卡片，隐藏后会出现在这里。'**
  String get hiddenHint;

  /// Accessible name of the button that brings a hidden card back
  ///
  /// In zh, this message translates to:
  /// **'恢复学习：{title}'**
  String resumeCardNamed(String title);

  /// Shown for a sign-in provider that is not linked
  ///
  /// In zh, this message translates to:
  /// **'未连接'**
  String get notLinked;

  /// Hint under Download my data
  ///
  /// In zh, this message translates to:
  /// **'账号信息、学习记录和设置'**
  String get exportHint;

  /// Hint under Download the workspace’s cards
  ///
  /// In zh, this message translates to:
  /// **'包含这个工作区的全部卡组和素材'**
  String get workspaceExportHint;

  /// Group on the account page
  ///
  /// In zh, this message translates to:
  /// **'工作区'**
  String get workspaceSection;

  /// Note under the workspace group
  ///
  /// In zh, this message translates to:
  /// **'工作区是和别人共用卡片的地方。只有自己用时，不用理会这些选项。'**
  String get workspaceHint;

  /// Opens the workspace chooser
  ///
  /// In zh, this message translates to:
  /// **'切换工作区'**
  String get workspaceSwitch;

  /// Confirmation title
  ///
  /// In zh, this message translates to:
  /// **'离开这个工作区？'**
  String get leaveWorkspaceTitle;

  /// Confirmation text before leaving a workspace
  ///
  /// In zh, this message translates to:
  /// **'你在这个工作区的学习进度会删除，且无法恢复。共用的卡片会留给其他成员。'**
  String get leaveWorkspaceWarning;

  /// Confirmation title
  ///
  /// In zh, this message translates to:
  /// **'删除这个工作区？'**
  String get deleteWorkspaceTitle;

  /// Confirmation text before deleting a workspace
  ///
  /// In zh, this message translates to:
  /// **'工作区里的全部卡片和素材会从所有成员那里删除，且无法恢复。'**
  String get deleteWorkspaceWarning;

  /// Confirmation title
  ///
  /// In zh, this message translates to:
  /// **'删除你的账号？'**
  String get closeAccountTitle;

  /// Confirmation text before deleting an account
  ///
  /// In zh, this message translates to:
  /// **'你的账号会从这台服务器删除，所有工作区里的学习进度和只有你在用的卡片也一起删除，且无法恢复。用同一个邮箱重新注册，得到的是新的空账号。\n\n想保留卡片和进度，请先备份。'**
  String get closeAccountWarning;

  /// Extra line in the account deletion confirmation
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, other{只有你在用的 {count} 个工作区也会一起删除。}}'**
  String closeAccountWorkspaces(int count);

  /// Confirmation title
  ///
  /// In zh, this message translates to:
  /// **'退出所有设备？'**
  String get logoutEverywhereTitle;

  /// Page listing devices that are signed in
  ///
  /// In zh, this message translates to:
  /// **'登录过的设备'**
  String get accessDevicesTitle;

  /// Page listing AI assistants and API keys
  ///
  /// In zh, this message translates to:
  /// **'已连接的应用和密钥'**
  String get accessAppsTitle;

  /// Hint under Connected apps and keys
  ///
  /// In zh, this message translates to:
  /// **'查看或移除能操作你卡片的应用'**
  String get accessAppsHint;

  /// Intro on the connected apps page
  ///
  /// In zh, this message translates to:
  /// **'这些应用和密钥可以操作你的卡片。不认识或不再使用的，可以移除。'**
  String get accessAppsIntro;

  /// Name of a signed-in device without a label
  ///
  /// In zh, this message translates to:
  /// **'设备'**
  String get accessDevice;

  /// Name of a connected app without a label
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get accessApp;

  /// Signs one device out
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get accessSignOut;

  /// Confirmation title
  ///
  /// In zh, this message translates to:
  /// **'让这台设备退出登录？'**
  String get accessSignOutTitle;

  /// Confirmation text
  ///
  /// In zh, this message translates to:
  /// **'那台设备需要重新登录才能继续使用。'**
  String get accessSignOutHint;

  /// Confirmation text when signing out the current device
  ///
  /// In zh, this message translates to:
  /// **'这是你正在使用的设备，你需要重新登录。'**
  String get accessCurrentHint;

  /// One permission of a connected app or key
  ///
  /// In zh, this message translates to:
  /// **'{scope, select, content_read{查看卡片} content_write{新增和修改卡片} feed_read{查看学习内容} feedback_write{记录作答} media_read{查看图片和声音} media_write{添加图片和声音} tts_generate{生成语音} community_publish{提交公开卡组} other{其他操作}}'**
  String accessScope(String scope);

  /// Separator between items in a short list
  ///
  /// In zh, this message translates to:
  /// **'、'**
  String get listSeparator;

  /// Title of the password reset page before signing in
  ///
  /// In zh, this message translates to:
  /// **'忘记密码'**
  String get passwordResetTitle;

  /// Section title
  ///
  /// In zh, this message translates to:
  /// **'修改密码'**
  String get passwordChangeTitle;

  /// Note under Change password
  ///
  /// In zh, this message translates to:
  /// **'修改后，所有设备、AI 助手和密钥都要重新登录或连接。'**
  String get passwordChangeHint;

  /// Section title
  ///
  /// In zh, this message translates to:
  /// **'用邮件重设密码'**
  String get passwordForgotTitle;

  /// Note under the reset section
  ///
  /// In zh, this message translates to:
  /// **'只有以前验证过的邮箱才会收到验证码，30 分钟内有效。重设后，所有设备、AI 助手和密钥都要重新登录或连接。'**
  String get passwordForgotHint;

  /// Section title
  ///
  /// In zh, this message translates to:
  /// **'验证邮箱'**
  String get passwordVerifyTitle;

  /// Group on the privacy page
  ///
  /// In zh, this message translates to:
  /// **'政策与条款'**
  String get privacyAgreements;

  /// Version of a policy
  ///
  /// In zh, this message translates to:
  /// **'版本 {version}'**
  String privacyVersion(String version);

  /// Row that asks whether the person is an adult
  ///
  /// In zh, this message translates to:
  /// **'是否成年'**
  String get privacyAgeQuestion;

  /// Group on the privacy page
  ///
  /// In zh, this message translates to:
  /// **'可以共享给其他服务的内容'**
  String get privacyPurposes;

  /// What a data-sharing choice sends
  ///
  /// In zh, this message translates to:
  /// **'{kind, select, external_ai{把卡片内容、你的提问和语言发送给外部 AI 服务} external_tts{把要朗读的文字发送给外部语音服务} diagnostics{发送出错时的技术信息，不含卡片内容} research{用途见隐私政策} other{只能关闭，不能再打开}}'**
  String privacyPurposeHint(String kind);

  /// Shown when choices are required before studying
  ///
  /// In zh, this message translates to:
  /// **'开始学习前，请先确认下面几项。'**
  String get privacyGateHint;

  /// Intro on the MCP page
  ///
  /// In zh, this message translates to:
  /// **'连接后，AI 助手可以按你的要求新建、整理和修改卡片。'**
  String get mcpIntro;

  /// First step on the MCP page
  ///
  /// In zh, this message translates to:
  /// **'1. 添加这个地址'**
  String get mcpStepConnect;

  /// Second step on the MCP page
  ///
  /// In zh, this message translates to:
  /// **'2. 用浏览器登录'**
  String get mcpStepSignIn;

  /// Third step on the MCP page
  ///
  /// In zh, this message translates to:
  /// **'3. 随时查看或移除'**
  String get mcpStepManage;

  /// Group of fields for the AI service
  ///
  /// In zh, this message translates to:
  /// **'AI 服务'**
  String get byoAiProvider;

  /// Helper text under the service address
  ///
  /// In zh, this message translates to:
  /// **'在服务的说明里通常叫 Base URL'**
  String get byoAiBaseHint;

  /// Helper text under the key
  ///
  /// In zh, this message translates to:
  /// **'在服务的网站上创建，只保存在这台设备上'**
  String get byoAiKeyHint;

  /// Hint under Stop using it
  ///
  /// In zh, this message translates to:
  /// **'不再向它发送内容，密钥仍会保留'**
  String get byoAiWithdrawHint;

  /// Confirmation title
  ///
  /// In zh, this message translates to:
  /// **'删除密钥和设置？'**
  String get byoAiDeleteTitle;

  /// Confirmation text
  ///
  /// In zh, this message translates to:
  /// **'想再使用时，需要重新填写。'**
  String get byoAiDeleteMessage;

  /// Shown when the server has no policy configured
  ///
  /// In zh, this message translates to:
  /// **'这台服务器没有设置隐私政策，外部 AI 和语音服务因此保持关闭。有疑问请联系管理员。'**
  String get privacyNoPolicy;

  /// 通用的保存按钮
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get saveAction;

  /// 公开的卡组页里还没有公开名字
  ///
  /// In zh, this message translates to:
  /// **'还没有设置'**
  String get publicNameUnset;

  /// 我的内容底部的主要按钮和选择面板标题
  ///
  /// In zh, this message translates to:
  /// **'添加卡组'**
  String get contentAdd;

  /// 新建卡组的说明
  ///
  /// In zh, this message translates to:
  /// **'自己写卡片'**
  String get contentCreateHint;

  /// 粘贴词表的说明
  ///
  /// In zh, this message translates to:
  /// **'一行一张卡片'**
  String get contentPasteShort;

  /// 导入文件的说明
  ///
  /// In zh, this message translates to:
  /// **'表格、Anki 或 Memoswish 卡组'**
  String get contentImportShort;

  /// 现成卡组的说明
  ///
  /// In zh, this message translates to:
  /// **'加入后马上可以学'**
  String get contentStarterHint;

  /// AI 助手创建的说明
  ///
  /// In zh, this message translates to:
  /// **'用你自己的 Claude 或 Codex'**
  String get contentAgentShort;

  /// AI 助手命令一组的标题
  ///
  /// In zh, this message translates to:
  /// **'助手会用到的步骤'**
  String get contentAgentSteps;

  /// 卡组页卡片清单的标题
  ///
  /// In zh, this message translates to:
  /// **'卡片'**
  String get contentCards;

  /// 空卡组的说明
  ///
  /// In zh, this message translates to:
  /// **'这个卡组还没有卡片。'**
  String get contentDeckEmpty;

  /// 卡组页读取卡片失败
  ///
  /// In zh, this message translates to:
  /// **'卡片没有加载出来。'**
  String get contentCardsError;

  /// 卡组菜单里公开卡组
  ///
  /// In zh, this message translates to:
  /// **'公开到社区'**
  String get contentPublishDeck;

  /// 卡组名称留空的提示
  ///
  /// In zh, this message translates to:
  /// **'给卡组起个名字。'**
  String get contentDeckTitleMissing;

  /// 修改卡片页的标题
  ///
  /// In zh, this message translates to:
  /// **'修改卡片'**
  String get contentEditCard;

  /// 只读卡片页的标题
  ///
  /// In zh, this message translates to:
  /// **'卡片'**
  String get contentCard;

  /// 正面留空的提示
  ///
  /// In zh, this message translates to:
  /// **'先写正面。'**
  String get contentFrontMissing;

  /// 卡片是否加入学习的开关
  ///
  /// In zh, this message translates to:
  /// **'学习这张卡片'**
  String get contentStudyCard;

  /// 关闭学习这张卡片时的说明
  ///
  /// In zh, this message translates to:
  /// **'先存成草稿，学习时不会出现'**
  String get contentStudyCardOff;

  /// 粘贴 JSON 的输入框
  ///
  /// In zh, this message translates to:
  /// **'卡组 JSON'**
  String get contentImportJsonField;

  /// 词表预览的标题
  ///
  /// In zh, this message translates to:
  /// **'会变成这样的卡片'**
  String get contentPastePreview;

  /// 冲突时服务器上的内容
  ///
  /// In zh, this message translates to:
  /// **'服务器上的版本'**
  String get contentServerVersion;

  /// 导入内容无法解析
  ///
  /// In zh, this message translates to:
  /// **'这不是能识别的卡组。检查一下文件或文字。'**
  String get contentFormatError;

  /// 来源与署名的说明
  ///
  /// In zh, this message translates to:
  /// **'用了别人的材料时填写'**
  String get contentOriginHint;

  /// 来源链接的格式说明
  ///
  /// In zh, this message translates to:
  /// **'每行一个，以 https:// 开头，最多 8 个'**
  String get contentProvenanceHint;

  /// 发送问题报告
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get contentReportSend;

  /// 没有问题报告
  ///
  /// In zh, this message translates to:
  /// **'没有人报告过问题。'**
  String get contentReportsEmpty;

  /// 没有修改记录
  ///
  /// In zh, this message translates to:
  /// **'还没有以前的版本。'**
  String get contentHistoryEmpty;

  /// 我的内容里前往连接说明的提示
  ///
  /// In zh, this message translates to:
  /// **'地址和步骤'**
  String get mcpHelpEntryHint;

  /// 上传记录为空
  ///
  /// In zh, this message translates to:
  /// **'还没有上传记录。'**
  String get deliveryEmpty;

  /// 资料库的第一个标签
  ///
  /// In zh, this message translates to:
  /// **'全部卡片'**
  String get libraryAll;

  /// 收藏同步失败
  ///
  /// In zh, this message translates to:
  /// **'收藏还没有同步，联网后会再试。'**
  String get librarySaveError;

  /// 资料库搜索没有结果
  ///
  /// In zh, this message translates to:
  /// **'没有符合的卡片。'**
  String get libraryNoMatch;

  /// 收藏为空
  ///
  /// In zh, this message translates to:
  /// **'学习时点“收藏”，卡片就会出现在这里。'**
  String get librarySavedEmpty;

  /// 复习历史为空
  ///
  /// In zh, this message translates to:
  /// **'复习过的卡片会出现在这里。'**
  String get libraryHistoryEmpty;

  /// 社区目录里自己公开的卡组
  ///
  /// In zh, this message translates to:
  /// **'你的卡组 · 学习'**
  String get catalogOwn;

  /// 关注为空时的按钮
  ///
  /// In zh, this message translates to:
  /// **'去发现卡组'**
  String get communityFindDecks;

  /// 隐藏卡组的说明
  ///
  /// In zh, this message translates to:
  /// **'不再出现在你的社区里。'**
  String get communityHideHint;

  /// 屏蔽作者的说明
  ///
  /// In zh, this message translates to:
  /// **'不再看到这位作者的任何卡组。'**
  String get communityBlockHint;

  /// 隐藏或屏蔽后的提示
  ///
  /// In zh, this message translates to:
  /// **'已隐藏。可以在「设置」的「隐藏的卡组和作者」里恢复。'**
  String get communityHidden;

  /// 举报卡组后的提示
  ///
  /// In zh, this message translates to:
  /// **'已举报，会有人查看。'**
  String get communityReported;

  /// 一直隐藏的说明
  ///
  /// In zh, this message translates to:
  /// **'可以在「设置」的「已隐藏的卡片」里恢复'**
  String get suspendCardHint;

  /// 隐藏一天的说明
  ///
  /// In zh, this message translates to:
  /// **'之后会自动回来'**
  String get buryCardHint;

  /// 卡组选择器的说明
  ///
  /// In zh, this message translates to:
  /// **'关掉开关，这个卡组就不会出现在「全部卡组」里。'**
  String get studyListHint;

  /// 社区卡组页的标题
  ///
  /// In zh, this message translates to:
  /// **'卡组'**
  String get communityDeck;

  /// 社区页菜单：逐张浏览
  ///
  /// In zh, this message translates to:
  /// **'一张张浏览卡片'**
  String get communitySwipe;

  /// 邮箱输入框里的示例
  ///
  /// In zh, this message translates to:
  /// **'name@example.com'**
  String get emailExample;

  /// 词表输入框里的示例
  ///
  /// In zh, this message translates to:
  /// **'apple - 苹果\nbread - 面包'**
  String get contentPasteExample;

  /// 卡组名称输入框里的示例
  ///
  /// In zh, this message translates to:
  /// **'例如：厨房单词'**
  String get contentDeckTitleExample;

  /// 服务器地址框下方的说明
  ///
  /// In zh, this message translates to:
  /// **'不知道地址，可以问管理服务器的人'**
  String get serverUrlHelp;

  /// 服务器地址格式不对
  ///
  /// In zh, this message translates to:
  /// **'地址写得不对，应该像 learn.example.com 这样'**
  String get serverUrlInvalid;

  /// 演示模式下社区页的说明
  ///
  /// In zh, this message translates to:
  /// **'登录服务器后，就能看到大家分享的卡组。'**
  String get communityNeedsServer;

  /// 未登录时某项功能的说明
  ///
  /// In zh, this message translates to:
  /// **'登录后可用'**
  String get guestAfterSignIn;

  /// 社区页在本人关闭社区后的说明
  ///
  /// In zh, this message translates to:
  /// **'你在设置里关闭了社区。'**
  String get communityTurnedOff;

  /// 界面文案 emptyAccountWarning
  ///
  /// In zh, this message translates to:
  /// **'你的登录信息会从这台服务器删除。之后可以用同一个邮箱重新注册，得到的是新的空账号。'**
  String get emptyAccountWarning;

  /// 界面文案 unlinkError
  ///
  /// In zh, this message translates to:
  /// **'没有成功。请重试；如果还不行，重新登录后再试。最后一种登录方式不能断开。'**
  String get unlinkError;

  /// Deleting an account that owns a workspace other people use
  ///
  /// In zh, this message translates to:
  /// **'还有其他人在用这个工作区。请先删除工作区，再删除账号。'**
  String get closeSharedError;

  /// 界面文案 leaveOwnerError
  ///
  /// In zh, this message translates to:
  /// **'工作区需要有所有者，所以你不能退出这个工作区，但可以删除它。'**
  String get leaveOwnerError;

  /// 界面文案 contentGone
  ///
  /// In zh, this message translates to:
  /// **'它已经被删除，可能是在另一台设备上删的。先复制还需要的内容，再返回。'**
  String get contentGone;

  /// Title of the first-study guide.
  ///
  /// In zh, this message translates to:
  /// **'怎么学'**
  String get studyGuideTitle;

  /// First-study guide: flip, swipe on, or mark as forgotten.
  ///
  /// In zh, this message translates to:
  /// **'点一下卡片看答案，再点「记住了」或「没记住」；直接向上滑也算记住。Memoswish 会安排它哪天再出现。'**
  String get studyGuideBody;

  /// Dismisses the first-study guide.
  ///
  /// In zh, this message translates to:
  /// **'知道了'**
  String get studyGuideDone;

  /// Offer to spread overdue reviews over several days.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 张卡片等着复习'**
  String reviewPaceTitle(int count);

  /// Explains spreading overdue reviews.
  ///
  /// In zh, this message translates to:
  /// **'每天学一些就好，从记得比较牢的开始；赶上进度之前先不加新卡。'**
  String get reviewPaceBody;

  /// Title of the choice of daily reviews.
  ///
  /// In zh, this message translates to:
  /// **'每天复习多少张？'**
  String get reviewPaceQuestion;

  /// Choice that keeps every overdue card in today's queue.
  ///
  /// In zh, this message translates to:
  /// **'现在全部复习'**
  String get reviewPaceAll;

  /// Explains the choice without a daily limit.
  ///
  /// In zh, this message translates to:
  /// **'每天不设上限'**
  String get reviewPaceAllHint;

  /// Offer to choose a daily number of new cards.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 张新卡可以学'**
  String newPaceTitle(int count);

  /// Explains why a daily number of new cards helps.
  ///
  /// In zh, this message translates to:
  /// **'每张新卡接下来几天都要复习，每天学一些更容易坚持。'**
  String get newPaceBody;

  /// Title of the choice of daily new cards.
  ///
  /// In zh, this message translates to:
  /// **'每天学多少张新卡？'**
  String get newPaceQuestion;

  /// Opens the choice of cards per day.
  ///
  /// In zh, this message translates to:
  /// **'选择节奏'**
  String get paceChoose;

  /// A number of cards per day.
  ///
  /// In zh, this message translates to:
  /// **'每天 {count} 张'**
  String paceADay(int count);

  /// How long the overdue cards take at this pace.
  ///
  /// In zh, this message translates to:
  /// **'大约 {days} 天赶上进度'**
  String paceDays(int days);

  /// Shown when the daily share of overdue cards is finished.
  ///
  /// In zh, this message translates to:
  /// **'今天的复习完成了'**
  String get studyPortionDone;

  /// Overdue cards left for later days.
  ///
  /// In zh, this message translates to:
  /// **'还有 {count} 张等着复习，照这个节奏大约 {days} 天'**
  String studyPortionLater(int count, int days);

  /// Adds another share of overdue cards today.
  ///
  /// In zh, this message translates to:
  /// **'再学 {count} 张'**
  String studyPortionMore(int count);

  /// Heading of the daily review limit.
  ///
  /// In zh, this message translates to:
  /// **'每天的复习'**
  String get dailyReviewTitle;

  /// Explains the daily review limit.
  ///
  /// In zh, this message translates to:
  /// **'等着复习的卡片更多时，先出现记得比较牢的，赶上进度之前不加新卡。只在这台设备上生效。'**
  String get dailyReviewHelp;

  /// Result of an Anki import.
  ///
  /// In zh, this message translates to:
  /// **'导入了 {count} 张卡片。'**
  String ankiImported(int count);

  /// Result of a large Anki import split into decks.
  ///
  /// In zh, this message translates to:
  /// **'导入了 {count} 张卡片，分成 {decks} 个卡组，每个最多 500 张。'**
  String ankiImportedParts(int count, int decks);

  /// Cards that continue with their Anki schedule.
  ///
  /// In zh, this message translates to:
  /// **'其中 {count} 张接着 Anki 的进度学。'**
  String ankiProgressKept(int count);

  /// Anki cards that could not be converted.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 张在这里无法显示，没有导入。'**
  String ankiSkipped(int count);

  /// Added when the Anki file contained audio.
  ///
  /// In zh, this message translates to:
  /// **'没有导入录音。'**
  String get ankiNoSound;

  /// Progress of a large Anki import.
  ///
  /// In zh, this message translates to:
  /// **'正在导入第 {part} 部分，共 {parts} 部分…'**
  String ankiImportPart(int part, int parts);

  /// Shown when an older server cannot read a file from a current Anki.
  ///
  /// In zh, this message translates to:
  /// **'服务器还读不了这个 Anki 文件。请在 Anki 里勾选兼容旧版的选项（Support older Anki versions）重新导出，或者更新服务器。'**
  String get ankiNeedsOlderFormat;

  /// The Anki file has more cards than an import takes.
  ///
  /// In zh, this message translates to:
  /// **'这个 Anki 文件里的卡片太多。请在 Anki 里一次只导出一个卡组。'**
  String get ankiTooMany;

  /// The Anki file uses an unknown newer format.
  ///
  /// In zh, this message translates to:
  /// **'这个文件来自更新版本的 Anki。请在 Anki 里勾选兼容旧版的选项（Support older Anki versions）重新导出。'**
  String get ankiTooNew;

  /// Nothing in the Anki file could be imported.
  ///
  /// In zh, this message translates to:
  /// **'这个 Anki 文件里没有能在这里显示的卡片。'**
  String get ankiNoCards;

  /// Which deck a pasted or imported list goes into
  ///
  /// In zh, this message translates to:
  /// **'加到'**
  String get contentListTarget;

  /// Deck menu entry
  ///
  /// In zh, this message translates to:
  /// **'添加一份清单'**
  String get contentAddList;

  /// Result of adding a list to a deck
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{没有新的卡片。} other{添加了 {count} 张卡片。}}'**
  String contentListAdded(int count);

  /// Cards skipped because the deck has them
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, other{有 {count} 张卡组里已经有了。}}'**
  String contentListSkipped(int count);

  /// Wrong file for adding to an existing deck
  ///
  /// In zh, this message translates to:
  /// **'请选择 .csv、.tsv 或 .txt 文件。Anki 和 .json 文件会导入成新卡组。'**
  String get contentListOnly;

  /// Hint under the file button
  ///
  /// In zh, this message translates to:
  /// **'CSV、TSV 或文本，最大 4 MB'**
  String get contentListFileHint;

  /// Search field in a deck
  ///
  /// In zh, this message translates to:
  /// **'在这个卡组里查找'**
  String get contentDeckSearch;

  /// Card menu entry
  ///
  /// In zh, this message translates to:
  /// **'移到另一个卡组'**
  String get contentMove;

  /// Shown after moving a card
  ///
  /// In zh, this message translates to:
  /// **'已移到「{deck}」'**
  String contentMoved(String deck);

  /// No target for moving a card
  ///
  /// In zh, this message translates to:
  /// **'还没有别的卡组。'**
  String get contentMoveNone;

  /// Deck menu entry
  ///
  /// In zh, this message translates to:
  /// **'存成表格'**
  String get contentExportSheet;

  /// Hint for the spreadsheet export
  ///
  /// In zh, this message translates to:
  /// **'CSV 文件，可以用 Excel 打开'**
  String get contentExportSheetHint;

  /// Button on an earlier version of a card
  ///
  /// In zh, this message translates to:
  /// **'用这个版本'**
  String get contentRestore;

  /// Shown after choosing an earlier version
  ///
  /// In zh, this message translates to:
  /// **'已填入以前的内容，保存后生效。'**
  String get contentRestored;

  /// Reader menu entry
  ///
  /// In zh, this message translates to:
  /// **'打开所在的卡组'**
  String get contentOpenDeck;

  /// Delete account dialog with several workspaces
  ///
  /// In zh, this message translates to:
  /// **'每份备份只包含当前打开的工作区，请逐个备份。'**
  String get closeAccountEach;

  /// Delete account dialog button
  ///
  /// In zh, this message translates to:
  /// **'先去备份'**
  String get closeAccountBackup;

  /// Deck file export refused because of its size
  ///
  /// In zh, this message translates to:
  /// **'这个卡组太大，存不进一个卡组文件（最多 500 张卡片、8 MB 图片和声音）。可以存成表格，或在设置的「备份或搬家」里备份。'**
  String get contentExportTooBig;

  /// 卡片背面的回答按钮：记住了
  ///
  /// In zh, this message translates to:
  /// **'记住了'**
  String get recallRemembered;

  /// 回答按钮「记住了」的完整说法
  ///
  /// In zh, this message translates to:
  /// **'我记住了'**
  String get recallRememberedAction;

  /// 更多菜单里从背面翻回正面
  ///
  /// In zh, this message translates to:
  /// **'翻回正面'**
  String get flipToFront;

  /// 经常忘记的卡片背面的提示
  ///
  /// In zh, this message translates to:
  /// **'这张卡片你忘过 {count} 次。把问题改短一点，或写一个自己的例子，会好记得多。'**
  String cardOftenForgotten(int count);

  /// 现成卡组页里不是界面语言的一组
  ///
  /// In zh, this message translates to:
  /// **'其他语言'**
  String get contentStarterOther;

  /// 演示模式的最后一页标题
  ///
  /// In zh, this message translates to:
  /// **'演示到这里就结束了'**
  String get demoEnd;

  /// 演示模式的最后一页说明
  ///
  /// In zh, this message translates to:
  /// **'登录或连接服务器，就能学现成的卡组和自己的卡片，Memoswish 会在合适的日子让每张卡片再出现。'**
  String get demoEndBody;

  /// 演示模式的最后一页：回到第一张
  ///
  /// In zh, this message translates to:
  /// **'再看一遍'**
  String get demoRestart;

  /// 关注卡组后的提示
  ///
  /// In zh, this message translates to:
  /// **'已关注，有新版本时会显示在「已关注」里。'**
  String get communityFollowed;

  /// 取消关注后的提示
  ///
  /// In zh, this message translates to:
  /// **'已取消关注。'**
  String get communityUnfollowed;

  /// 学习页和更多菜单里打开听写和跟读
  ///
  /// In zh, this message translates to:
  /// **'听写和跟读'**
  String get practiceOpen;

  /// 听写和跟读的页面标题
  ///
  /// In zh, this message translates to:
  /// **'听写和跟读'**
  String get practiceTitle;

  /// 这一轮练多少个词
  ///
  /// In zh, this message translates to:
  /// **'{count} 个词'**
  String practiceWords(int count);

  /// 听写的名称
  ///
  /// In zh, this message translates to:
  /// **'听写'**
  String get practiceDictation;

  /// 听写的说明
  ///
  /// In zh, this message translates to:
  /// **'听一个词，用手写下来'**
  String get practiceDictationHint;

  /// 跟读的名称
  ///
  /// In zh, this message translates to:
  /// **'跟读'**
  String get practiceSpeaking;

  /// 跟读的说明
  ///
  /// In zh, this message translates to:
  /// **'读一个词，看看哪个音不对'**
  String get practiceSpeakingHint;

  /// 选择卡组里的词是哪种语言
  ///
  /// In zh, this message translates to:
  /// **'词的语言'**
  String get practiceLanguage;

  /// 不另外指定语言
  ///
  /// In zh, this message translates to:
  /// **'按卡片上写的'**
  String get practiceLanguageAuto;

  /// 没有外语词
  ///
  /// In zh, this message translates to:
  /// **'这里没有可以练的词'**
  String get practiceEmptyTitle;

  /// 没有外语词时的说明
  ///
  /// In zh, this message translates to:
  /// **'听写和跟读用的是一面写着外语词的卡片。这个卡组如果有这样的卡片，在下面选一下词的语言。'**
  String get practiceEmpty;

  /// 说明不上传也不改变日程
  ///
  /// In zh, this message translates to:
  /// **'字迹和录音只在这部手机上核对，不保存，也不上传。练习不影响卡片什么时候再出现。'**
  String get practiceNote;

  /// 练到第几个
  ///
  /// In zh, this message translates to:
  /// **'第 {index} 个，共 {total} 个'**
  String practiceProgress(int index, int total);

  /// 到下一个词
  ///
  /// In zh, this message translates to:
  /// **'下一个'**
  String get practiceNext;

  /// 最后一个词之后
  ///
  /// In zh, this message translates to:
  /// **'看结果'**
  String get practiceFinish;

  /// 手机不能判断时由学习者自己对照
  ///
  /// In zh, this message translates to:
  /// **'自己对照一下'**
  String get practiceCompare;

  /// 跟读页没有录音就换下一个词
  ///
  /// In zh, this message translates to:
  /// **'跳过'**
  String get practiceSkip;

  /// 自己判断没有写对或读对
  ///
  /// In zh, this message translates to:
  /// **'还不对'**
  String get practiceNotYet;

  /// 自己判断写对或读对了
  ///
  /// In zh, this message translates to:
  /// **'对了'**
  String get practiceSelfRight;

  /// 一轮的结果
  ///
  /// In zh, this message translates to:
  /// **'{total} 个词对了 {right} 个'**
  String practiceSomeRight(int right, int total);

  /// 一轮全对
  ///
  /// In zh, this message translates to:
  /// **'{total} 个词全对'**
  String practiceAllRight(int total);

  /// 重练错的词
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =1{把错的这个再练一遍} other{把错的 {count} 个再练一遍}}'**
  String practiceRepeat(int count);

  /// 练下一批词
  ///
  /// In zh, this message translates to:
  /// **'再来 {count} 个词'**
  String practiceMore(int count);

  /// 结束练习
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get practiceClose;

  /// 静音时的提示
  ///
  /// In zh, this message translates to:
  /// **'App 已静音，听不到词。'**
  String get practiceSoundOff;

  /// 取消静音
  ///
  /// In zh, this message translates to:
  /// **'打开声音'**
  String get practiceSoundOn;

  /// 没有对应语言的语音
  ///
  /// In zh, this message translates to:
  /// **'这部手机不能朗读{language}。'**
  String practiceNoVoice(String language);

  /// 更多菜单里练写一张卡片的词
  ///
  /// In zh, this message translates to:
  /// **'手写这个词'**
  String get practiceWriteWord;

  /// 更多菜单里跟读一张卡片的词
  ///
  /// In zh, this message translates to:
  /// **'跟读这个词'**
  String get practiceSayWord;

  /// 听写的题目
  ///
  /// In zh, this message translates to:
  /// **'听一听，写下来'**
  String get dictationListen;

  /// 没有声音时按意思写
  ///
  /// In zh, this message translates to:
  /// **'看意思，写出这个词'**
  String get dictationFromMeaning;

  /// 没有声音也没有意思时先看再写
  ///
  /// In zh, this message translates to:
  /// **'看清楚，动笔后就盖住'**
  String get dictationCopy;

  /// 重放
  ///
  /// In zh, this message translates to:
  /// **'再听一遍'**
  String get dictationReplay;

  /// 放慢重放
  ///
  /// In zh, this message translates to:
  /// **'慢一点'**
  String get dictationSlow;

  /// 手写区域的读屏名称
  ///
  /// In zh, this message translates to:
  /// **'白板'**
  String get dictationBoard;

  /// 空白板上的提示
  ///
  /// In zh, this message translates to:
  /// **'写在这里'**
  String get dictationBoardHint;

  /// 撤回一笔
  ///
  /// In zh, this message translates to:
  /// **'撤回上一笔'**
  String get dictationUndo;

  /// 清空白板
  ///
  /// In zh, this message translates to:
  /// **'擦掉重写'**
  String get dictationClear;

  /// 核对写的字
  ///
  /// In zh, this message translates to:
  /// **'核对'**
  String get dictationCheck;

  /// 不写了直接看答案
  ///
  /// In zh, this message translates to:
  /// **'看答案'**
  String get dictationReveal;

  /// 改用键盘输入
  ///
  /// In zh, this message translates to:
  /// **'改用键盘'**
  String get dictationType;

  /// 改回手写
  ///
  /// In zh, this message translates to:
  /// **'改用手写'**
  String get dictationHand;

  /// 键盘输入框的名称
  ///
  /// In zh, this message translates to:
  /// **'你写的词'**
  String get dictationTypeLabel;

  /// 听写正确
  ///
  /// In zh, this message translates to:
  /// **'写对了'**
  String get dictationRight;

  /// 听写有错
  ///
  /// In zh, this message translates to:
  /// **'再看一眼'**
  String get dictationWrong;

  /// 直接看答案时的标题
  ///
  /// In zh, this message translates to:
  /// **'答案'**
  String get dictationAnswer;

  /// 手机认出来的字
  ///
  /// In zh, this message translates to:
  /// **'认出来是「{text}」'**
  String dictationRead(String text);

  /// 没认出来
  ///
  /// In zh, this message translates to:
  /// **'没有认出写的是什么。'**
  String get dictationUnread;

  /// 机器认错时由学习者改判
  ///
  /// In zh, this message translates to:
  /// **'我写对了'**
  String get dictationMine;

  /// 重写
  ///
  /// In zh, this message translates to:
  /// **'再写一遍'**
  String get dictationAgain;

  /// 开始录音
  ///
  /// In zh, this message translates to:
  /// **'点一下，开始读'**
  String get speakingStart;

  /// 结束录音
  ///
  /// In zh, this message translates to:
  /// **'读完了'**
  String get speakingStop;

  /// 录音中
  ///
  /// In zh, this message translates to:
  /// **'正在听'**
  String get speakingListening;

  /// 核对中
  ///
  /// In zh, this message translates to:
  /// **'正在核对'**
  String get speakingChecking;

  /// 听示范
  ///
  /// In zh, this message translates to:
  /// **'示范'**
  String get speakingExample;

  /// 听自己的录音
  ///
  /// In zh, this message translates to:
  /// **'我的声音'**
  String get speakingMine;

  /// 重读
  ///
  /// In zh, this message translates to:
  /// **'再读一遍'**
  String get speakingAgain;

  /// 跟读正确
  ///
  /// In zh, this message translates to:
  /// **'每个音都对了'**
  String get speakingGood;

  /// 个别音不对
  ///
  /// In zh, this message translates to:
  /// **'差一点，看标红的地方'**
  String get speakingClose;

  /// 整个不像
  ///
  /// In zh, this message translates to:
  /// **'听起来不像这个词'**
  String get speakingDifferent;

  /// 没有听到
  ///
  /// In zh, this message translates to:
  /// **'没有听清，靠近一点再读一遍。'**
  String get speakingUnheard;

  /// 听起来像哪个音
  ///
  /// In zh, this message translates to:
  /// **'像 {sound}'**
  String speakingHeard(String sound);

  /// 漏读的音
  ///
  /// In zh, this message translates to:
  /// **'没听到'**
  String get speakingMissing;

  /// 声调不对
  ///
  /// In zh, this message translates to:
  /// **'要读{expected, select, 0{轻声} other{第 {expected} 声}}，听起来像{heard, select, 0{轻声} other{第 {heard} 声}}'**
  String speakingTone(String expected, String heard);

  /// 说明核对的范围
  ///
  /// In zh, this message translates to:
  /// **'只核对读的是哪个音，不评价口音。'**
  String get speakingScope;

  /// 不支持的语言或词
  ///
  /// In zh, this message translates to:
  /// **'这个词手机还核对不了。听听示范和自己的声音，比一比。'**
  String get speakingByEar;

  /// 不支持的词且没有示范
  ///
  /// In zh, this message translates to:
  /// **'这个词手机还核对不了，也没有示范。听听自己读的，对照卡片上的读音。'**
  String get speakingByEarAlone;

  /// 拒绝麦克风权限
  ///
  /// In zh, this message translates to:
  /// **'没有麦克风权限，听不到你读的。'**
  String get speakingDenied;

  /// 打开系统设置
  ///
  /// In zh, this message translates to:
  /// **'去设置里打开'**
  String get speakingAllow;

  /// 麦克风不可用
  ///
  /// In zh, this message translates to:
  /// **'麦克风现在用不了，可能正被别的应用占用。'**
  String get speakingNoMic;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
