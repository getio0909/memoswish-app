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
  /// **'隐私与数据用途'**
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
  /// **'无法打开政策链接，请检查运营方地址或浏览器后重试。'**
  String get privacyLinkFailed;

  /// 界面文案 privacyUnsupported
  ///
  /// In zh, this message translates to:
  /// **'此服务器未提供隐私设置，请联系运营方查看政策。'**
  String get privacyUnsupported;

  /// 界面文案 privacyNoticeChoice
  ///
  /// In zh, this message translates to:
  /// **'我已阅读当前隐私告知'**
  String get privacyNoticeChoice;

  /// 界面文案 privacyTermsChoice
  ///
  /// In zh, this message translates to:
  /// **'我接受当前服务条款'**
  String get privacyTermsChoice;

  /// 界面文案 privacyAge
  ///
  /// In zh, this message translates to:
  /// **'年龄与地区'**
  String get privacyAge;

  /// 界面文案 privacyRegion
  ///
  /// In zh, this message translates to:
  /// **'请选择所在地区'**
  String get privacyRegion;

  /// 界面文案 privacyOtherRegion
  ///
  /// In zh, this message translates to:
  /// **'其他或未知地区'**
  String get privacyOtherRegion;

  /// 界面文案 privacyAdult
  ///
  /// In zh, this message translates to:
  /// **'我自述已达到所选地区的成年门槛'**
  String get privacyAdult;

  /// 界面文案 privacyUnderage
  ///
  /// In zh, this message translates to:
  /// **'我未成年'**
  String get privacyUnderage;

  /// 界面文案 privacyUnknownAge
  ///
  /// In zh, this message translates to:
  /// **'年龄未知或暂不提供'**
  String get privacyUnknownAge;

  /// 界面文案 privacyAgeHint
  ///
  /// In zh, this message translates to:
  /// **'年龄自述仅用于路由，不代表已完成年龄核验。未知、未成年或不支持的地区不能进入托管学习或外部传输。'**
  String get privacyAgeHint;

  /// 界面文案 privacyAgeSave
  ///
  /// In zh, this message translates to:
  /// **'保存年龄与地区选择'**
  String get privacyAgeSave;

  /// 界面文案 privacyRouteBlocked
  ///
  /// In zh, this message translates to:
  /// **'当前选择不能进入托管学习；可使用离线演示，已有账户仍可登录管理隐私、导出或删除数据。'**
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
  /// **'外部 AI 可能传输卡片正文、问题和语言；外部语音可能传输待朗读文本。请先查看运营方政策中的接收方、地区及保留说明，再分别选择。用途授权仅适用于本人当前工作区；通知、条款和年龄记录属于账户。'**
  String get privacyTransfer;

  /// 界面文案 privacyWithdrawal
  ///
  /// In zh, this message translates to:
  /// **'关闭开关即可撤回。服务器确认后阻止后续准入，已准入的传输可能已开始，无法召回；失效结果不再发布，费用和清理证据可能保留。历史内容与备份按运营方保留和恢复政策处理，不承诺立即清除全部副本。'**
  String get privacyWithdrawal;

  /// 界面文案 privacySaveFailed
  ///
  /// In zh, this message translates to:
  /// **'无法确认当前隐私状态或保存结果。请重新获取服务器状态再选择；冲突或离线不会被视为已授权。'**
  String get privacySaveFailed;

  /// 界面文案 privacyOldPurpose
  ///
  /// In zh, this message translates to:
  /// **'旧政策授权：请撤回后按当前政策重新选择'**
  String get privacyOldPurpose;

  /// 界面文案 privacyRefresh
  ///
  /// In zh, this message translates to:
  /// **'重新获取政策与状态'**
  String get privacyRefresh;

  /// 界面文案 privacyRights
  ///
  /// In zh, this message translates to:
  /// **'管理账户、导出或删除数据'**
  String get privacyRights;

  /// 界面文案 privacyDisconnect
  ///
  /// In zh, this message translates to:
  /// **'断开连接'**
  String get privacyDisconnect;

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
  /// **'继续播放'**
  String get resumeAudio;

  /// 界面文案 audioInterrupted
  ///
  /// In zh, this message translates to:
  /// **'音频已暂停，请点击继续播放'**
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
  /// **'例如 learn.example.com（HTTPS）或 127.0.0.1:8787（HTTP）'**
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
  /// **'没有账号？注册新账号'**
  String get switchToRegister;

  /// 界面文案 switchToLogin
  ///
  /// In zh, this message translates to:
  /// **'已有账号？返回登录'**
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
  /// **'本机待同步收藏'**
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
  /// **'学习统计与收藏'**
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
  /// **'双击卡片即可收藏'**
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
  /// **'输入你的追问（例如：怎么造句？有什么易错点？）'**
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
  /// **'实时调试 HUD'**
  String get debugHud;

  /// 界面文案 server
  ///
  /// In zh, this message translates to:
  /// **'服务器'**
  String get server;

  /// 界面文案 deploymentMode
  ///
  /// In zh, this message translates to:
  /// **'服务器类型'**
  String get deploymentMode;

  /// 界面文案 singleUser
  ///
  /// In zh, this message translates to:
  /// **'个人服务器（免登录）'**
  String get singleUser;

  /// 界面文案 multiTenant
  ///
  /// In zh, this message translates to:
  /// **'多用户服务器'**
  String get multiTenant;

  /// 界面文案 account
  ///
  /// In zh, this message translates to:
  /// **'账号'**
  String get account;

  /// 界面文案 muteAll
  ///
  /// In zh, this message translates to:
  /// **'静音（BGM 与发音）'**
  String get muteAll;

  /// 界面文案 bgmVolume
  ///
  /// In zh, this message translates to:
  /// **'背景音乐音量'**
  String get bgmVolume;

  /// 界面文案 logout
  ///
  /// In zh, this message translates to:
  /// **'断开连接 / 退出登录'**
  String get logout;

  /// 界面文案 pendingFeedback
  ///
  /// In zh, this message translates to:
  /// **'待上报学习行为'**
  String get pendingFeedback;

  /// 界面文案 prefetchHitRate
  ///
  /// In zh, this message translates to:
  /// **'预加载命中率'**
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
  /// **'续期登录'**
  String get refreshToken;

  /// 界面文案 tokenRefreshed
  ///
  /// In zh, this message translates to:
  /// **'登录已续期'**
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
  /// **'离开当前工作区'**
  String get leaveWorkspace;

  /// 界面文案 deleteWorkspace
  ///
  /// In zh, this message translates to:
  /// **'删除当前工作区'**
  String get deleteWorkspace;

  /// 界面文案 closeAccount
  ///
  /// In zh, this message translates to:
  /// **'关闭账户'**
  String get closeAccount;

  /// 界面文案 workspaceExport
  ///
  /// In zh, this message translates to:
  /// **'导出当前工作区材料'**
  String get workspaceExport;

  /// 界面文案 lifecycleWarning
  ///
  /// In zh, this message translates to:
  /// **'离开会移除你在此工作区的学习数据，保留共享材料。删除工作区会删除所有成员共享的材料。关闭账户会删除此服务器全部工作区中的个人数据，并删除下列已确认的独占工作区。本机只清理能够确认归属的数据。'**
  String get lifecycleWarning;

  /// 界面文案 explicitCommand
  ///
  /// In zh, this message translates to:
  /// **'账户有多个工作区，请分别选择离开工作区、删除工作区或关闭账户。'**
  String get explicitCommand;

  /// 界面文案 legacyLifecycle
  ///
  /// In zh, this message translates to:
  /// **'此服务器使用旧版账户删除规则。请升级服务器后使用独立的工作区和账户操作。'**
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
  /// **'账户管理'**
  String get accountTitle;

  /// 界面文案 identitiesTitle
  ///
  /// In zh, this message translates to:
  /// **'已关联身份'**
  String get identitiesTitle;

  /// 界面文案 noIdentities
  ///
  /// In zh, this message translates to:
  /// **'尚未关联第三方身份'**
  String get noIdentities;

  /// 界面文案 linkAction
  ///
  /// In zh, this message translates to:
  /// **'关联 {name}'**
  String linkAction(String name);

  /// 界面文案 unlinkAction
  ///
  /// In zh, this message translates to:
  /// **'解除关联'**
  String get unlinkAction;

  /// 界面文案 recentAuth
  ///
  /// In zh, this message translates to:
  /// **'关联和解绑须在交互登录后五分钟内完成。若被拒绝，请退出后重新登录；刷新令牌不能替代重新登录。'**
  String get recentAuth;

  /// 界面文案 exportAction
  ///
  /// In zh, this message translates to:
  /// **'保存并分享完整账户资料'**
  String get exportAction;

  /// 界面文案 eraseAction
  ///
  /// In zh, this message translates to:
  /// **'永久删除账户'**
  String get eraseAction;

  /// 界面文案 eraseWarning
  ///
  /// In zh, this message translates to:
  /// **'此操作无法撤销。所有者会删除整个工作区及全部成员；其他成员只删除本人账户与学习资料。服务器会撤销凭据，并可能在后台继续清理资产。本机缓存也将清除。'**
  String get eraseWarning;

  /// 界面文案 eraseConfirm
  ///
  /// In zh, this message translates to:
  /// **'我确认永久删除'**
  String get eraseConfirm;

  /// 界面文案 erasePending
  ///
  /// In zh, this message translates to:
  /// **'账户已撤销，外部资产清理仍在后台进行'**
  String get erasePending;

  /// 界面文案 eraseDone
  ///
  /// In zh, this message translates to:
  /// **'账户已删除'**
  String get eraseDone;

  /// 界面文案 accountError
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请重试。关联或解绑被拒绝时，请先重新登录；最后一种登录方式不能解绑。'**
  String get accountError;

  /// 界面文案 exportSaved
  ///
  /// In zh, this message translates to:
  /// **'完整资料已保存到应用文档目录，可通过系统分享保存副本'**
  String get exportSaved;

  /// 界面文案 workspaceTitle
  ///
  /// In zh, this message translates to:
  /// **'选择工作区'**
  String get workspaceTitle;

  /// 界面文案 noWorkspaces
  ///
  /// In zh, this message translates to:
  /// **'此账户暂无工作区，可刷新列表或退出后使用其他账户。'**
  String get noWorkspaces;

  /// 界面文案 logoutEverywhere
  ///
  /// In zh, this message translates to:
  /// **'退出此服务器的所有 App 会话'**
  String get logoutEverywhere;

  /// 界面文案 logoutScope
  ///
  /// In zh, this message translates to:
  /// **'包括本账户在此服务器上的 App 会话；API Token 和 MCP 授权保留。'**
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
  /// **'原始内容'**
  String get plainSource;

  /// 界面文案 renderFallback
  ///
  /// In zh, this message translates to:
  /// **'内容较长，已按原文显示'**
  String get renderFallback;

  /// 界面文案 privacyPurpose
  ///
  /// In zh, this message translates to:
  /// **'{kind, select, external_ai{外部 AI 解析（可选）} external_tts{外部语音合成（可选）} diagnostics{诊断数据处理（可选）} research{研究处理（可选）} other{未知用途（仅支持撤回）}}'**
  String privacyPurpose(String kind);

  /// 界面文案 cachedAt
  ///
  /// In zh, this message translates to:
  /// **'缓存采集于 {acquiredAt}'**
  String cachedAt(DateTime acquiredAt);

  /// 界面文案 retainedCards
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{没有保留卡片} other{保留 {count} 张卡片}}'**
  String retainedCards(int count);

  /// 界面文案 hitRate
  ///
  /// In zh, this message translates to:
  /// **'{rate}'**
  String hitRate(double rate);

  /// 界面文案 networkError
  ///
  /// In zh, this message translates to:
  /// **'无法连接服务器，请检查地址与网络'**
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
  /// **'请重新登录，已验证的离线资料会保留'**
  String get reauthentication;

  /// 界面文案 revocationUnconfirmed
  ///
  /// In zh, this message translates to:
  /// **'本机已退出，尚未确认服务器撤销；请重新连接后再试'**
  String get revocationUnconfirmed;

  /// 英文语言选项
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get localeEn;

  /// 密码与邮箱验证页面文案 title
  ///
  /// In zh, this message translates to:
  /// **'密码与邮箱验证'**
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
  /// **'新密码（至少 8 个字符）'**
  String get passwordNext;

  /// 密码与邮箱验证页面文案 code
  ///
  /// In zh, this message translates to:
  /// **'邮件中的一次性验证码'**
  String get passwordCode;

  /// 密码与邮箱验证页面文案 verify
  ///
  /// In zh, this message translates to:
  /// **'发送验证邮件'**
  String get passwordVerify;

  /// 密码与邮箱验证页面文案 resend
  ///
  /// In zh, this message translates to:
  /// **'重新发送验证邮件'**
  String get passwordResend;

  /// 密码与邮箱验证页面文案 confirm
  ///
  /// In zh, this message translates to:
  /// **'验证邮箱'**
  String get passwordConfirm;

  /// 密码与邮箱验证页面文案 requestReset
  ///
  /// In zh, this message translates to:
  /// **'发送密码重置邮件'**
  String get passwordRequestReset;

  /// 密码与邮箱验证页面文案 reset
  ///
  /// In zh, this message translates to:
  /// **'重置密码'**
  String get passwordReset;

  /// 密码与邮箱验证页面文案 change
  ///
  /// In zh, this message translates to:
  /// **'更改密码并退出所有访问'**
  String get passwordChange;

  /// 密码与邮箱验证页面文案 accepted
  ///
  /// In zh, this message translates to:
  /// **'若账户符合条件，邮件将发送至登录邮箱。验证码 30 分钟内有效；重发会替换旧码。未收到时可重试。'**
  String get passwordAccepted;

  /// 密码与邮箱验证页面文案 verified
  ///
  /// In zh, this message translates to:
  /// **'邮箱验证成功，可用于密码恢复。'**
  String get passwordVerified;

  /// 密码与邮箱验证页面文案 resetDone
  ///
  /// In zh, this message translates to:
  /// **'密码已重置，原 App、API 和 OAuth 访问已失效。请返回登录。'**
  String get passwordResetDone;

  /// 密码与邮箱验证页面文案 error
  ///
  /// In zh, this message translates to:
  /// **'操作未完成。请检查密码或验证码是否正确、是否过期。若更改密码时连接中断，请用新密码重新登录；不要自动重发。'**
  String get passwordError;

  /// 密码与邮箱验证页面文案 noPassword
  ///
  /// In zh, this message translates to:
  /// **'此账户未启用本地密码。'**
  String get passwordNoPassword;

  /// 密码与邮箱验证页面文案 noMail
  ///
  /// In zh, this message translates to:
  /// **'此部署尚未启用邮件恢复。你仍可更改现有密码；恢复请联系本机操作员。'**
  String get passwordNoMail;

  /// 密码与邮箱验证页面文案 unverified
  ///
  /// In zh, this message translates to:
  /// **'登录邮箱尚未验证，不能用于恢复。'**
  String get passwordUnverified;

  /// 密码与邮箱验证页面文案 hint
  ///
  /// In zh, this message translates to:
  /// **'旧邮箱不会自动成为恢复凭据。请先用当前密码发送验证邮件，再输入邮件中的验证码。改密或重置后须重新登录，所有 App、API 和 OAuth 访问都会撤销。'**
  String get passwordHint;

  /// 诊断界面文案 diagnosticTitle
  ///
  /// In zh, this message translates to:
  /// **'发送错误诊断（可选）'**
  String get diagnosticTitle;

  /// 诊断界面文案 diagnosticDescription
  ///
  /// In zh, this message translates to:
  /// **'默认关闭，与当前工作区账号关联。仅发送构建版本、平台、错误类别和模块分类，不含异常正文、学习内容或原始调用栈。报告 7 天后失效，清理与备份期限见服务器政策；接收方以当前用途政策为准。'**
  String get diagnosticDescription;

  /// 诊断界面文案 diagnosticUnavailable
  ///
  /// In zh, this message translates to:
  /// **'当前未授权诊断。需先完成本服务器现行告知、条款及成年地区资格记录。'**
  String get diagnosticUnavailable;

  /// 诊断界面文案 diagnosticFailed
  ///
  /// In zh, this message translates to:
  /// **'无法核验服务器诊断授权，采集已关闭'**
  String get diagnosticFailed;

  /// 诊断界面文案 diagnosticPolicy
  ///
  /// In zh, this message translates to:
  /// **'诊断用途版本'**
  String get diagnosticPolicy;

  /// 诊断界面文案 diagnosticNotice
  ///
  /// In zh, this message translates to:
  /// **'查看服务器隐私政策及接收方说明'**
  String get diagnosticNotice;

  /// 诊断界面文案 diagnosticWithdraw
  ///
  /// In zh, this message translates to:
  /// **'撤回此前的诊断授权'**
  String get diagnosticWithdraw;

  /// 诊断界面文案 diagnosticRetry
  ///
  /// In zh, this message translates to:
  /// **'重试授权核验或撤回'**
  String get diagnosticRetry;

  /// 私有内容管理：title
  ///
  /// In zh, this message translates to:
  /// **'我的内容'**
  String get contentTitle;

  /// 私有内容管理：unavailable
  ///
  /// In zh, this message translates to:
  /// **'当前连接不支持编辑内容，请升级服务器。演示内容不能保存到工作区。'**
  String get contentUnavailable;

  /// 私有内容管理：create
  ///
  /// In zh, this message translates to:
  /// **'创建卡组'**
  String get contentCreate;

  /// 私有内容管理：starter
  ///
  /// In zh, this message translates to:
  /// **'选择入门卡组'**
  String get contentStarter;

  /// 私有内容管理：import
  ///
  /// In zh, this message translates to:
  /// **'导入卡组'**
  String get contentImport;

  /// 私有内容管理：agent
  ///
  /// In zh, this message translates to:
  /// **'通过 AI 助手创建'**
  String get contentAgent;

  /// 私有内容管理：addCard
  ///
  /// In zh, this message translates to:
  /// **'添加卡片'**
  String get contentAddCard;

  /// 私有内容管理：deckTitle
  ///
  /// In zh, this message translates to:
  /// **'卡组名称'**
  String get contentDeckTitle;

  /// 私有内容管理：description
  ///
  /// In zh, this message translates to:
  /// **'说明'**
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

  /// 私有内容管理：checkCurrentDeck
  ///
  /// In zh, this message translates to:
  /// **'查看服务器上的卡组'**
  String get contentCheckCurrentDeck;

  /// 私有内容管理：editDeck
  ///
  /// In zh, this message translates to:
  /// **'编辑卡组信息'**
  String get contentEditDeck;

  /// 私有内容管理：empty
  ///
  /// In zh, this message translates to:
  /// **'还没有可学的卡片。选择入门卡组、导入内容，或创建第一张卡。'**
  String get contentEmpty;

  /// 私有内容管理：private
  ///
  /// In zh, this message translates to:
  /// **'内容只在当前工作区内使用。把卡片加入学习后，它才会出现在学习流里。'**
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
  /// **'可选表格导出的 CSV 或文本、Anki 的 .apkg 文件，或 .json 卡组文件。清单最大 4 MiB，.apkg 最大 10 MiB，.json 最大 12 MiB。重试不会重复导入。'**
  String get contentImportHint;

  /// 私有内容管理：importDraft
  ///
  /// In zh, this message translates to:
  /// **'导入为草稿'**
  String get contentImportDraft;

  /// 私有内容管理：importPublish
  ///
  /// In zh, this message translates to:
  /// **'导入并加入学习'**
  String get contentImportPublish;

  /// 私有内容管理：卡组已导入，首次读取导入卡片失败
  ///
  /// In zh, this message translates to:
  /// **'卡组已导入，但卡片加载失败。'**
  String get contentImportedCardsError;

  /// 私有内容管理：agentHint
  ///
  /// In zh, this message translates to:
  /// **'在已连接 {brand} 的 AI 助手（MCP）中按以下步骤操作。这里不会替你连接助手，步骤中也没有任何密码或密钥。'**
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

  /// 私有内容管理：published
  ///
  /// In zh, this message translates to:
  /// **'学习中'**
  String get contentPublished;

  /// 私有内容管理：unknown
  ///
  /// In zh, this message translates to:
  /// **'未知来源'**
  String get contentUnknown;

  /// 私有内容管理：saveDraft
  ///
  /// In zh, this message translates to:
  /// **'保存草稿'**
  String get contentSaveDraft;

  /// 私有内容管理：savePublish
  ///
  /// In zh, this message translates to:
  /// **'保存并加入学习'**
  String get contentSavePublish;

  /// 私有内容管理：withdraw
  ///
  /// In zh, this message translates to:
  /// **'移出学习'**
  String get contentWithdraw;

  /// 私有内容管理：saved
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get contentSaved;

  /// 私有内容管理：conflict
  ///
  /// In zh, this message translates to:
  /// **'这张卡片在别处被改过，你的输入仍然保留。请比较服务器上的版本，然后重新载入，或把你的修改用到新版本上。'**
  String get contentConflict;

  /// 私有内容管理：reload
  ///
  /// In zh, this message translates to:
  /// **'载入服务器版本'**
  String get contentReload;

  /// 私有内容管理：reapply
  ///
  /// In zh, this message translates to:
  /// **'把我的修改用到此版本'**
  String get contentReapply;

  /// 私有内容管理：rich
  ///
  /// In zh, this message translates to:
  /// **'此卡包含复杂内容：这里只编辑标题，原始内容块会完整保留。'**
  String get contentRich;

  /// 私有内容管理：origin
  ///
  /// In zh, this message translates to:
  /// **'来源与署名'**
  String get contentOrigin;

  /// 私有内容管理：claims
  ///
  /// In zh, this message translates to:
  /// **'来源、权利和引用由作者填写，未经核实。AI 生成的内容不代表已获得使用许可。'**
  String get contentClaims;

  /// 私有内容管理：provenance
  ///
  /// In zh, this message translates to:
  /// **'来源链接（HTTPS，每行一个，最多 8 个）'**
  String get contentProvenance;

  /// 私有内容管理：attribution
  ///
  /// In zh, this message translates to:
  /// **'署名'**
  String get contentAttribution;

  /// 私有内容管理：rights
  ///
  /// In zh, this message translates to:
  /// **'使用权利说明'**
  String get contentRights;

  /// 私有内容管理：report
  ///
  /// In zh, this message translates to:
  /// **'报告内容问题'**
  String get contentReport;

  /// 私有内容管理：reportText
  ///
  /// In zh, this message translates to:
  /// **'问题说明（最多 2048 UTF-8 字节）'**
  String get contentReportText;

  /// 私有内容管理：reportSent
  ///
  /// In zh, this message translates to:
  /// **'问题报告已保存，对应你看到的版本。'**
  String get contentReportSent;

  /// 私有内容管理：reports
  ///
  /// In zh, this message translates to:
  /// **'查看问题报告'**
  String get contentReports;

  /// 私有内容管理：history
  ///
  /// In zh, this message translates to:
  /// **'查看修改记录'**
  String get contentHistory;

  /// 私有内容管理：evidenceMissing
  ///
  /// In zh, this message translates to:
  /// **'没有保存这个历史版本的来源信息'**
  String get contentEvidenceMissing;

  /// 私有内容管理：corrected
  ///
  /// In zh, this message translates to:
  /// **'已在此版本修正'**
  String get contentCorrected;

  /// 私有内容管理：correct
  ///
  /// In zh, this message translates to:
  /// **'编辑并纠正此报告'**
  String get contentCorrect;

  /// 私有内容管理：correcting
  ///
  /// In zh, this message translates to:
  /// **'保存后会同时解决此报告'**
  String get contentCorrecting;

  /// 私有内容管理：error
  ///
  /// In zh, this message translates to:
  /// **'操作没有完成。请检查网络、权限或输入后重试，服务器上的内容不会被自动覆盖。'**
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

  /// 访问管理界面 accessTitle
  ///
  /// In zh, this message translates to:
  /// **'访问管理'**
  String get accessTitle;

  /// 访问管理界面 accessHint
  ///
  /// In zh, this message translates to:
  /// **'查看此账户的登录会话、API 令牌与 Agent 授权。撤销只影响所选访问。'**
  String get accessHint;

  /// 访问管理界面 accessSessions
  ///
  /// In zh, this message translates to:
  /// **'登录会话'**
  String get accessSessions;

  /// 访问管理界面 accessTokens
  ///
  /// In zh, this message translates to:
  /// **'API 令牌'**
  String get accessTokens;

  /// 访问管理界面 accessGrants
  ///
  /// In zh, this message translates to:
  /// **'Agent 授权'**
  String get accessGrants;

  /// 访问管理界面 accessActive
  ///
  /// In zh, this message translates to:
  /// **'有效'**
  String get accessActive;

  /// 访问管理界面 accessRevoked
  ///
  /// In zh, this message translates to:
  /// **'已撤销'**
  String get accessRevoked;

  /// 访问管理界面 accessExpired
  ///
  /// In zh, this message translates to:
  /// **'已过期'**
  String get accessExpired;

  /// 访问管理界面 accessInactive
  ///
  /// In zh, this message translates to:
  /// **'已失效'**
  String get accessInactive;

  /// 访问管理界面 accessUnknown
  ///
  /// In zh, this message translates to:
  /// **'未知状态'**
  String get accessUnknown;

  /// 访问管理界面 accessCurrent
  ///
  /// In zh, this message translates to:
  /// **'当前会话'**
  String get accessCurrent;

  /// 访问管理界面 accessEmpty
  ///
  /// In zh, this message translates to:
  /// **'此类别暂无访问记录'**
  String get accessEmpty;

  /// 访问管理界面 accessRevoke
  ///
  /// In zh, this message translates to:
  /// **'撤销访问'**
  String get accessRevoke;

  /// 访问管理界面 accessConfirm
  ///
  /// In zh, this message translates to:
  /// **'撤销所选访问？'**
  String get accessConfirm;

  /// 访问管理界面 accessConfirmHint
  ///
  /// In zh, this message translates to:
  /// **'此访问将无法继续使用或刷新。撤销当前会话会退出登录。'**
  String get accessConfirmHint;

  /// 访问管理界面 accessError
  ///
  /// In zh, this message translates to:
  /// **'加载或撤销失败，请刷新列表确认当前状态。'**
  String get accessError;

  /// 访问管理界面 accessChanged
  ///
  /// In zh, this message translates to:
  /// **'会话已变更，请返回账户页面重新打开。'**
  String get accessChanged;

  /// 访问管理界面 accessNext
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get accessNext;

  /// 访问管理界面 accessRefresh
  ///
  /// In zh, this message translates to:
  /// **'刷新列表'**
  String get accessRefresh;

  /// 访问管理界面 accessExpiry
  ///
  /// In zh, this message translates to:
  /// **'到期：{date}'**
  String accessExpiry(String date);

  /// 访问管理界面 accessAuthTime
  ///
  /// In zh, this message translates to:
  /// **'登录：{date}'**
  String accessAuthTime(String date);

  /// 访问管理界面 accessTenant
  ///
  /// In zh, this message translates to:
  /// **'工作区：{tenant}'**
  String accessTenant(String tenant);

  /// 访问管理界面的角色权限受限提示
  ///
  /// In zh, this message translates to:
  /// **'部分申请的权限已不再由当前角色授予。'**
  String get accessScopesLimited;

  /// 访问管理界面 accessScopes
  ///
  /// In zh, this message translates to:
  /// **'权限：{scopes}'**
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
  /// **'同步记录'**
  String get deliveryHistory;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'搜索标题、标签与正文'**
  String get librarySearch;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'此服务器尚不支持资料库，学习反馈仍可同步。'**
  String get libraryUnsupported;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'无法完成同步。已保存的待办会保留；冲突需要重新核对收藏状态。'**
  String get librarySyncError;

  /// 资料库与耐久待办界面
  ///
  /// In zh, this message translates to:
  /// **'暂无记录'**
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
  /// **'学习安排'**
  String get learningControls;

  /// Learning scheduling control: retentionLabel
  ///
  /// In zh, this message translates to:
  /// **'目标记忆率'**
  String get retentionLabel;

  /// Learning scheduling control: retentionHelp
  ///
  /// In zh, this message translates to:
  /// **'复习时希望还记得的卡片比例。调高会更常复习，调低则间隔更长；只影响之后的安排，不改动已有记录。'**
  String get retentionHelp;

  /// Learning scheduling control: controlsUnavailable
  ///
  /// In zh, this message translates to:
  /// **'暂时无法调整学习安排，修改没有保存。请联网后重试。'**
  String get controlsUnavailable;

  /// Learning scheduling control: controlsUnsaved
  ///
  /// In zh, this message translates to:
  /// **'没有收到保存结果。请重新加载，查看当前设置。'**
  String get controlsUnsaved;

  /// Learning scheduling control: controlsSaved
  ///
  /// In zh, this message translates to:
  /// **'已保存，从接下来的卡片开始生效'**
  String get controlsSaved;

  /// Learning scheduling control: controlsSaving
  ///
  /// In zh, this message translates to:
  /// **'正在保存，请稍候'**
  String get controlsSaving;

  /// Learning scheduling control: controlsReload
  ///
  /// In zh, this message translates to:
  /// **'重新加载'**
  String get controlsReload;

  /// Learning scheduling control: controlsSave
  ///
  /// In zh, this message translates to:
  /// **'保存目标记忆率'**
  String get controlsSave;

  /// Learning scheduling control: controlsDefault
  ///
  /// In zh, this message translates to:
  /// **'使用服务器默认值'**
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
  /// **'一直隐藏，直到我恢复'**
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
  /// **'加载更多隐藏卡片'**
  String get hiddenMore;

  /// Learning scheduling control: hideChoice
  ///
  /// In zh, this message translates to:
  /// **'隐藏这张卡片'**
  String get hideChoice;

  /// Learning scheduling control: controlsCancel
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get controlsCancel;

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
  /// **'主题默认'**
  String get backgroundDefault;

  /// UI1 appearance control backgroundRose
  ///
  /// In zh, this message translates to:
  /// **'玫瑰渐变'**
  String get backgroundRose;

  /// UI1 appearance control backgroundOcean
  ///
  /// In zh, this message translates to:
  /// **'海洋渐变'**
  String get backgroundOcean;

  /// UI1 appearance control backgroundForest
  ///
  /// In zh, this message translates to:
  /// **'森林绿'**
  String get backgroundForest;

  /// UI1 appearance control backgroundImage
  ///
  /// In zh, this message translates to:
  /// **'本机图片'**
  String get backgroundImage;

  /// UI1 appearance control backgroundPick
  ///
  /// In zh, this message translates to:
  /// **'选择图片'**
  String get backgroundPick;

  /// UI1 appearance control backgroundLocalOnly
  ///
  /// In zh, this message translates to:
  /// **'图片仅保存在此设备。重置背景、退出登录或切换身份时会删除。'**
  String get backgroundLocalOnly;

  /// UI1 appearance control backgroundDim
  ///
  /// In zh, this message translates to:
  /// **'额外遮罩'**
  String get backgroundDim;

  /// UI1 appearance control backgroundBlur
  ///
  /// In zh, this message translates to:
  /// **'模糊'**
  String get backgroundBlur;

  /// UI1 appearance control backgroundBlurValue
  ///
  /// In zh, this message translates to:
  /// **'模糊程度 {value}'**
  String backgroundBlurValue(int value);

  /// UI1 appearance control backgroundReset
  ///
  /// In zh, this message translates to:
  /// **'重置背景'**
  String get backgroundReset;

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

  /// 退出当前会话并返回服务器选择页
  ///
  /// In zh, this message translates to:
  /// **'断开连接并更换服务器'**
  String get disconnectToSwitch;

  /// AI 助手 / MCP
  ///
  /// In zh, this message translates to:
  /// **'AI 助手（MCP）'**
  String get mcpHelpTitle;

  /// MCP 服务地址
  ///
  /// In zh, this message translates to:
  /// **'MCP 服务地址'**
  String get mcpEndpoint;

  /// 如果 Claude 云端可以访问此服务器，可在 Claude Desktop 中用此地址添加自定义连接器，或使用下方的 Claude Code 命令。其他客户端选择 Streamable HTTP 和 OAuth。如需客户端 ID，请使用服务管理员预先注册的 ID。
  ///
  /// In zh, this message translates to:
  /// **'如果 Claude 云端可以访问此服务器，可在 Claude Desktop 中用此地址添加自定义连接器，或使用下方的 Claude Code 命令。其他客户端选择 Streamable HTTP 和 OAuth。如需客户端 ID，请使用服务管理员预先注册的 ID。'**
  String get mcpClientHelp;

  /// 工作区 ID
  ///
  /// In zh, this message translates to:
  /// **'当前工作区 ID'**
  String get mcpWorkspaceId;

  /// 在浏览器中用自己的账户密码登录，将下方工作区 ID 粘贴到登录表单。核对工作区和权限后再授权。之后在 App 中切换工作区，不会改变助手的授权范围。
  ///
  /// In zh, this message translates to:
  /// **'在浏览器中用自己的账户密码登录，将下方工作区 ID 粘贴到登录表单。核对工作区和权限后再授权。之后在 App 中切换工作区，不会改变助手的授权范围。'**
  String get mcpConsentHint;

  /// 此服务器未声明支持选择 MCP 工作区。请向管理员确认是否启用了 MCP OAuth。旧版服务器会使用默认工作区，请在授权前核对。
  ///
  /// In zh, this message translates to:
  /// **'此服务器未声明支持选择 MCP 工作区。请向管理员确认是否启用了 MCP OAuth。旧版服务器会使用默认工作区，请在授权前核对。'**
  String get mcpUnconfirmed;

  /// 使用 Claude 账户的远程连接器命令
  ///
  /// In zh, this message translates to:
  /// **'Claude Code（Claude 账户连接器）'**
  String get mcpClaude;

  /// Codex CLI（终端）
  ///
  /// In zh, this message translates to:
  /// **'Codex CLI（终端）'**
  String get mcpCli;

  /// 保存本人用于社区提案的工作区公开笔名
  ///
  /// In zh, this message translates to:
  /// **'保存公开笔名'**
  String get communitySavePseudonym;

  /// 社区提案的授权和本人确认流程
  ///
  /// In zh, this message translates to:
  /// **'如需让助手提议发布社区卡组，请在授权时明确授予 community:publish，并在社区发布页保存笔名。每个提案都须由你在 App 待审列表或浏览器确认链接中预览并批准。'**
  String get mcpCommunityPublishHelp;

  /// 打开「Agent 授权」查看已连接的客户端，可逐项撤销授权。
  ///
  /// In zh, this message translates to:
  /// **'打开「Agent 授权」查看已连接的客户端，可逐项撤销授权。'**
  String get mcpGrantHelp;

  /// 当前会话无法在 App 内管理助手授权。可使用客户端提供的 OAuth 撤销功能，或联系服务管理员。
  ///
  /// In zh, this message translates to:
  /// **'当前会话无法在 App 内管理助手授权。可使用客户端提供的 OAuth 撤销功能，或联系服务管理员。'**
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

  /// 隐藏社区
  ///
  /// In zh, this message translates to:
  /// **'隐藏社区'**
  String get communityOwn;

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
  /// **'举报此版本'**
  String get communityReport;

  /// 举报原因
  ///
  /// In zh, this message translates to:
  /// **'举报原因'**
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
  /// **'连接 MCP Agent'**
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
  /// **'公开发布卡组'**
  String get communityPublish;

  /// 公开笔名
  ///
  /// In zh, this message translates to:
  /// **'公开笔名'**
  String get communityName;

  /// 我有权以 CC BY-SA 4.0 分享此版本，并允许本站存储、展示和分发。
  ///
  /// In zh, this message translates to:
  /// **'我有权以 CC BY-SA 4.0 分享此版本，并允许本站存储、展示和分发。'**
  String get communityRights;

  /// 贡献者与署名
  ///
  /// In zh, this message translates to:
  /// **'贡献者与署名'**
  String get communityCredits;

  /// 来源（每行一项）
  ///
  /// In zh, this message translates to:
  /// **'来源（每行一项）'**
  String get communitySources;

  /// 修改说明
  ///
  /// In zh, this message translates to:
  /// **'修改说明'**
  String get communityChanges;

  /// 预览待发布快照
  ///
  /// In zh, this message translates to:
  /// **'预览将要发布的内容'**
  String get communityStage;

  /// 同意并发布此版本
  ///
  /// In zh, this message translates to:
  /// **'同意并发布此版本'**
  String get communityApprove;

  /// 待我批准
  ///
  /// In zh, this message translates to:
  /// **'待我批准'**
  String get communityPending;

  /// 已从公开版中省略
  ///
  /// In zh, this message translates to:
  /// **'已从公开版中省略'**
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

  /// 本实例公开
  ///
  /// In zh, this message translates to:
  /// **'本实例公开'**
  String get communityAudience;

  /// 选择可写工作区。该工作区的成员可以看到副本。
  ///
  /// In zh, this message translates to:
  /// **'选择可写工作区。该工作区的成员可以看到副本。'**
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
  /// **'不再显示社区卡组和卡片。已加入的卡组仍在学习中。'**
  String get communityOwnHint;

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
  /// **'你还没有关注任何社区卡组。'**
  String get communityFollowingEmpty;

  /// Community feed, settings, and attribution
  ///
  /// In zh, this message translates to:
  /// **'这个卡组已无法在社区查看。'**
  String get communityDeckUnavailable;

  /// 此卡组没有可公开的已发布卡片。
  ///
  /// In zh, this message translates to:
  /// **'此卡组没有正在学习的卡片，暂时不能公开发布。'**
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
  /// **'导航菜单'**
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

  /// navUnavailable
  ///
  /// In zh, this message translates to:
  /// **'当前连接无法浏览社区。'**
  String get navUnavailable;

  /// settingsAccount
  ///
  /// In zh, this message translates to:
  /// **'账户'**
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

  /// settingsLearning
  ///
  /// In zh, this message translates to:
  /// **'学习偏好'**
  String get settingsLearning;

  /// settingsAppearance
  ///
  /// In zh, this message translates to:
  /// **'外观'**
  String get settingsAppearance;

  /// settingsAbout
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsAbout;

  /// closeDeckPicker
  ///
  /// In zh, this message translates to:
  /// **'关闭卡组选择'**
  String get closeDeckPicker;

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

  /// 无命令示例的学习卡片背面标题栏副标题
  ///
  /// In zh, this message translates to:
  /// **'卡片背面'**
  String get cardBackContext;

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

  /// 界面文案 profileLibraryHint
  ///
  /// In zh, this message translates to:
  /// **'复习记录与收藏'**
  String get profileLibraryHint;

  /// 界面文案 profileContentHint
  ///
  /// In zh, this message translates to:
  /// **'创建和编辑卡组'**
  String get profileContentHint;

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
  /// **'已更新 {updated} 张，新增 {added} 张，归档 {archived} 张，保留本地版本 {keptLocal} 张。'**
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

  /// 社区目录及卡组预览 previewStartLearning
  ///
  /// In zh, this message translates to:
  /// **'开始学习'**
  String get previewStartLearning;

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
  /// **'卡片变更'**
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
  /// **'归档 {count} 张'**
  String communityDiffArchivedCount(int count);

  /// 界面文案 communityDiffKeptCount
  ///
  /// In zh, this message translates to:
  /// **'保留本地 {count} 张'**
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
  /// **'归档 · 从学习流移除，保留复习历史'**
  String get communityDiffArchived;

  /// 界面文案 communityDiffKept
  ///
  /// In zh, this message translates to:
  /// **'保留本地 · 保留你的更改和复习历史'**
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
  /// **'听读模式'**
  String get listenMode;

  /// 界面文案 listenModeDescription
  ///
  /// In zh, this message translates to:
  /// **'卡片停稳时朗读正面词句，翻面后朗读第一条例句。'**
  String get listenModeDescription;

  /// 界面文案 pronunciationRate
  ///
  /// In zh, this message translates to:
  /// **'朗读语速'**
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
  /// **'服务端发音会向 ElevenLabs 发送所选词句的文字和语言。'**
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
  /// **'AI 助手'**
  String get byoAiTitle;

  /// AI 助手界面文案 byoAiEnable
  ///
  /// In zh, this message translates to:
  /// **'使用我自己的 AI 服务'**
  String get byoAiEnable;

  /// AI 助手界面文案 byoAiSettingsHint
  ///
  /// In zh, this message translates to:
  /// **'手机直接连接你配置的 OpenAI 兼容服务。更改后请保存。'**
  String get byoAiSettingsHint;

  /// AI 助手界面文案 byoAiBase
  ///
  /// In zh, this message translates to:
  /// **'API 基础网址'**
  String get byoAiBase;

  /// AI 助手界面文案 byoAiKey
  ///
  /// In zh, this message translates to:
  /// **'API 密钥'**
  String get byoAiKey;

  /// AI 助手界面文案 byoAiKeySaved
  ///
  /// In zh, this message translates to:
  /// **'已保存，留空继续使用'**
  String get byoAiKeySaved;

  /// AI 助手界面文案 byoAiModel
  ///
  /// In zh, this message translates to:
  /// **'模型 ID'**
  String get byoAiModel;

  /// AI 助手界面文案 byoAiDailyCap
  ///
  /// In zh, this message translates to:
  /// **'每日请求上限'**
  String get byoAiDailyCap;

  /// AI 助手界面文案 byoAiCapHint
  ///
  /// In zh, this message translates to:
  /// **'1–200 次，按 UTC 日期重置。获取模型和测试也计入。'**
  String get byoAiCapHint;

  /// AI 助手界面文案 byoAiFetchModels
  ///
  /// In zh, this message translates to:
  /// **'获取模型列表'**
  String get byoAiFetchModels;

  /// AI 助手界面文案 byoAiTest
  ///
  /// In zh, this message translates to:
  /// **'测试连接'**
  String get byoAiTest;

  /// AI 助手界面文案 byoAiSave
  ///
  /// In zh, this message translates to:
  /// **'保存设置'**
  String get byoAiSave;

  /// AI 助手界面文案 byoAiWithdraw
  ///
  /// In zh, this message translates to:
  /// **'撤回同意'**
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
  /// **'请检查网址、密钥、模型 ID 和每日上限。网址须使用 HTTPS，本机和受支持的局域网 IP 可使用 HTTP。'**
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
  /// **'连接测试成功。'**
  String get byoAiConnected;

  /// AI 助手界面文案 byoAiSaved
  ///
  /// In zh, this message translates to:
  /// **'AI 设置已保存。'**
  String get byoAiSaved;

  /// AI 助手界面文案 byoAiWithdrawn
  ///
  /// In zh, this message translates to:
  /// **'已撤回同意并关闭自带 AI。'**
  String get byoAiWithdrawn;

  /// AI 助手界面文案 byoAiDeleted
  ///
  /// In zh, this message translates to:
  /// **'已删除密钥、设置和同意记录。'**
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
  /// **'账户'**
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
  /// **'此服务器当前不接受新账户注册。已有账户仍可登录。'**
  String get registerClosed;

  /// 登录或注册时服务器繁忙或暂时不可用的提示
  ///
  /// In zh, this message translates to:
  /// **'服务器繁忙或暂时不可用，请稍后重试。'**
  String get authServiceUnavailable;

  /// Community controls: settings entry for hidden decks and blocked authors
  ///
  /// In zh, this message translates to:
  /// **'已隐藏的卡组和已屏蔽的作者'**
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
  /// **'已屏蔽的作者'**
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
  /// **'放弃'**
  String get communityDiscardProposal;

  /// Publish sheet: proposal discarded notice
  ///
  /// In zh, this message translates to:
  /// **'已放弃此提案。'**
  String get communityProposalDiscarded;

  /// Community: author removes a published deck
  ///
  /// In zh, this message translates to:
  /// **'撤回发布'**
  String get communityUnpublish;

  /// Community: unpublish confirmation
  ///
  /// In zh, this message translates to:
  /// **'要从社区目录撤下此卡组吗？新的学习者将无法找到或加入它。'**
  String get communityUnpublishConfirm;

  /// Community: unpublish done
  ///
  /// In zh, this message translates to:
  /// **'卡组已撤回发布。'**
  String get communityUnpublished;

  /// Community: open card reports on the author’s published decks
  ///
  /// In zh, this message translates to:
  /// **'我发布的卡片收到的报告'**
  String get communityOwnerReports;

  /// Community: no open card reports
  ///
  /// In zh, this message translates to:
  /// **'你发布的卡片暂无待处理报告。'**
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
  /// **'要永久删除这张卡片吗？此操作无法撤销。'**
  String get contentDeleteCardConfirm;

  /// Content editor: card deleted notice
  ///
  /// In zh, this message translates to:
  /// **'卡片已删除。'**
  String get contentCardDeleted;

  /// Settings: plan usage screen title
  ///
  /// In zh, this message translates to:
  /// **'本月用量'**
  String get usageTitle;

  /// Usage: billing period label
  ///
  /// In zh, this message translates to:
  /// **'统计周期：{period}'**
  String usagePeriod(String period);

  /// Usage: TTS characters metric
  ///
  /// In zh, this message translates to:
  /// **'语音合成字符'**
  String get usageTtsChars;

  /// Usage: MCP calls metric
  ///
  /// In zh, this message translates to:
  /// **'智能体（MCP）调用'**
  String get usageMcpCalls;

  /// Usage: card writes metric
  ///
  /// In zh, this message translates to:
  /// **'卡片写入'**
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
  /// **'暂时无法读取用量。'**
  String get usageUnavailable;

  /// Button that opens the system file picker for a deck file to import.
  ///
  /// In zh, this message translates to:
  /// **'选择文件'**
  String get contentChooseFile;

  /// Subtitle under the chosen deck file name.
  ///
  /// In zh, this message translates to:
  /// **'可以导入了，请在下方选择导入为草稿，或直接加入学习。'**
  String get contentFileChosen;

  /// Tooltip of the button that removes the chosen import file.
  ///
  /// In zh, this message translates to:
  /// **'移除文件，改为粘贴'**
  String get contentClearFile;

  /// Shown when the chosen import file exceeds the size limit.
  ///
  /// In zh, this message translates to:
  /// **'文件超过 {megabytes} MiB，无法导入。'**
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
  /// **'导出为文件'**
  String get contentExportFile;

  /// Confirmation after the deck export file was handed to the share sheet.
  ///
  /// In zh, this message translates to:
  /// **'卡组文件已准备好分享'**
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
  /// **'只限制第一次出现的卡片。到期复习不受影响，每天零点按本机时区重新计数。'**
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

  /// Button that saves edited deck details.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get contentSaveDeck;

  /// Button that permanently deletes the open deck.
  ///
  /// In zh, this message translates to:
  /// **'删除卡组'**
  String get contentDeleteDeck;

  /// Confirmation before deleting a deck.
  ///
  /// In zh, this message translates to:
  /// **'要永久删除“{title}”和其中的全部卡片吗？这些卡片的复习进度也会删除，此操作无法撤销。'**
  String contentDeleteDeckConfirm(String title);

  /// Shown after a deck was deleted.
  ///
  /// In zh, this message translates to:
  /// **'卡组已删除。'**
  String get contentDeckDeleted;

  /// Button that opens the plain-text list importer.
  ///
  /// In zh, this message translates to:
  /// **'粘贴词表'**
  String get contentPaste;

  /// Explains the accepted plain-text list formats.
  ///
  /// In zh, this message translates to:
  /// **'每行一张卡片：正面和背面之间用 Tab、“ :: ”、“ — ”或“ - ”隔开。也可以用“Q:”和“A:”分两行写。'**
  String get contentPasteHint;

  /// Label of the plain-text list field.
  ///
  /// In zh, this message translates to:
  /// **'词表'**
  String get contentPasteField;

  /// Number of cards recognised in the pasted list.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{还没有识别到卡片} other{识别到 {count} 张卡片}}'**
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
  /// **'还没有可学的卡片。去社区挑一个喜欢的卡组加入，或创建自己的卡片。'**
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
  /// **'下次复习：{when}'**
  String studyNextDue(String when);

  /// The next cards are due on the next study day.
  ///
  /// In zh, this message translates to:
  /// **'下次复习：明天'**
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

  /// Short count of cards left to study today, next to the deck name.
  ///
  /// In zh, this message translates to:
  /// **'剩 {count} 张'**
  String studyLeft(int count);

  /// Screen reader text for the short count next to the deck name.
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
  /// **'选择多个卡组'**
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
  /// **'留一份备份，或把全部内容搬到另一个服务器'**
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
  /// **'连续天数、每日记录和你分享的卡组留在这个账户里。这个账户不会被更改或删除。'**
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
  /// **'粘贴 JSON 卡组'**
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
  /// **'保存并继续添加'**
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
