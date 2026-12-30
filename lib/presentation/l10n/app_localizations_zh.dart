// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get startupSavedCard => '本机卡片';

  @override
  String get startupPolicyUnavailable => '暂时无法确认当前政策';

  @override
  String get privacyTitle => '隐私';

  @override
  String get privacyPolicy => '隐私政策';

  @override
  String get privacyTerms => '服务条款';

  @override
  String get privacyStartLearning => '开始学习';

  @override
  String get privacyUnavailable => '无法获取当前政策，请联网重试；尚未提交任何隐私选择。';

  @override
  String get privacyLinkFailed => '打不开这个页面，请稍后再试。';

  @override
  String get privacyUnsupported => '这台服务器没有隐私选项。有疑问请联系管理员。';

  @override
  String get privacyNoticeChoice => '我已阅读隐私政策';

  @override
  String get privacyTermsChoice => '我同意服务条款';

  @override
  String get privacyAge => '年龄和地区';

  @override
  String get privacyRegion => '所在地区';

  @override
  String get privacyOtherRegion => '其他或不确定';

  @override
  String get privacyAdult => '我已成年';

  @override
  String get privacyUnderage => '我未成年';

  @override
  String get privacyUnknownAge => '不说明';

  @override
  String get privacyAgeHint => '由你自己填写，只用来判断能否在这里学习。';

  @override
  String get privacyAgeSave => '保存年龄和地区';

  @override
  String get privacyRouteBlocked => '按目前的选择，还不能在这台服务器上学习。你仍可以体验演示，或导出、删除自己的数据。';

  @override
  String get registrationPolicyChanged => '政策已更新。请查看当前版本，重新确认后再注册。';

  @override
  String get privacyRegistrationClosed => '此服务器尚未开放自助注册，请联系运营方。';

  @override
  String get privacyTransfer => '每一项都可以随时关闭，关闭后不再发送新的内容；已经发出的内容无法收回。这些选择只对当前工作区有效。接收方、所在地区和保存时间见隐私政策。';

  @override
  String get privacySaveFailed => '没能读取或保存你的选择。请重试，再看看保存了什么。';

  @override
  String get privacyOldPurpose => '你同意的是旧版政策。关闭后再打开，表示同意新版。';

  @override
  String get privacyRefresh => '重试';

  @override
  String get privacyRights => '管理账号，下载或删除数据';

  @override
  String get privacyHeuristic => '这些要点由内置规则整理，未经教师审核，可能有误。';

  @override
  String get privacyHeuristicExternalFallback => '如果服务器之前尝试使用外部 AI 服务，可能已经向该服务发送了数据。';

  @override
  String get startupUnavailable => '启动失败，请检查应用安装和安全存储后重试';

  @override
  String get oldestHistory => '已到达本次保留历史的起点';

  @override
  String get resumeAudio => '继续播放声音';

  @override
  String get audioInterrupted => '声音已暂停。';

  @override
  String get appName => 'Memoswish';

  @override
  String get brand => 'Memoswish';

  @override
  String get slogan => '刷着刷着就学会';

  @override
  String get serverUrl => '服务器地址';

  @override
  String get serverUrlHint => '例如 learn.example.com';

  @override
  String get connect => '连接';

  @override
  String get email => '邮箱';

  @override
  String get password => '密码';

  @override
  String get login => '登录';

  @override
  String get register => '注册';

  @override
  String get switchToRegister => '注册新账号';

  @override
  String get switchToLogin => '我已有账号';

  @override
  String get displayName => '你的称呼';

  @override
  String get connecting => '正在连接…';

  @override
  String get changeServer => '更换服务器';

  @override
  String get loading => '正在为你准备卡片…';

  @override
  String get retry => '重试';

  @override
  String get flip => '翻转';

  @override
  String get favorite => '收藏';

  @override
  String get mute => '静音';

  @override
  String get replay => '重播';

  @override
  String get settings => '设置';

  @override
  String get surprise => '惊喜';

  @override
  String get due => '复习';

  @override
  String get reinforce => '强化';

  @override
  String get newCard => '新卡';

  @override
  String get buffering => '加载发音中…';

  @override
  String get allDecks => '全部卡组';

  @override
  String get selectDeck => '选择卡组';

  @override
  String get surpriseBanner => '惊喜回顾';

  @override
  String get offlineModeBadge => '离线';

  @override
  String get demoModeBadge => '演示模式';

  @override
  String get selectDemo => '离线预览应用';

  @override
  String get snapshotSaveFailed => '在线内容已加载，离线快照保存失败';

  @override
  String get emptyDecks => '暂无卡组';

  @override
  String get pendingFavorites => '等待同步的收藏';

  @override
  String get statsLoadFailed => '学习统计加载失败';

  @override
  String get starredLoadFailed => '收藏加载失败';

  @override
  String get learningStatsTitle => '学习统计';

  @override
  String get statsTotalCards => '总卡片';

  @override
  String get statsSeenCards => '已学习';

  @override
  String get statsDueCards => '待复习';

  @override
  String get statsStarredCards => '收藏';

  @override
  String get statsRetrievability => '平均记忆率';

  @override
  String get statsExposures => '累计浏览次数';

  @override
  String get starredLibraryTitle => '收藏';

  @override
  String get emptyStarredCards => '双击卡片，或点「收藏」，卡片就会出现在这里';

  @override
  String get deepExplainTitle => 'AI 深度解析';

  @override
  String get explainSummary => '一句话理解';

  @override
  String get explainKeyPoints => '逐点讲解';

  @override
  String get explainAnalogy => '记忆类比';

  @override
  String get explainFollowUps => '点击继续追问';

  @override
  String get explainQuestionHint => '问问这张卡片';

  @override
  String get explainAsk => '提问';

  @override
  String get explainLoading => '正在生成深度解析…';

  @override
  String get debugHud => '显示调试信息';

  @override
  String get server => '服务器';

  @override
  String get singleUser => '个人使用，无需登录';

  @override
  String get multiTenant => '多人使用';

  @override
  String get muteAll => '全部静音';

  @override
  String get bgmVolume => '背景音乐';

  @override
  String get pendingFeedback => '等待上传的作答';

  @override
  String get prefetchHitRate => '卡片提前加载成功';

  @override
  String get languageLabel => '界面语言';

  @override
  String get localeZh => '中文';

  @override
  String get refreshToken => '重新验证登录';

  @override
  String get tokenRefreshed => '登录正常';

  @override
  String get quotaExceededNotice => '配额已达上限，请在设置中查看套餐用量或升级';

  @override
  String get lifecycleDone => '已完成';

  @override
  String get lifecyclePending => '已完成，服务器仍在清理文件';

  @override
  String get leaveWorkspace => '离开工作区';

  @override
  String get deleteWorkspace => '删除工作区';

  @override
  String get closeAccount => '删除账号';

  @override
  String get workspaceExport => '下载工作区的卡片';

  @override
  String get explicitCommand => '你的账号在多个工作区里，请选择离开工作区、删除工作区或删除账号。';

  @override
  String get legacyLifecycle => '这台服务器版本较旧，删除账号时会按旧规则处理。';

  @override
  String get secureUnavailable => '无法访问系统安全存储，请解锁设备后重试。已保存的登录不会回退到明文存储。';

  @override
  String get retryAction => '重试';

  @override
  String get localCleanupFailed => '部分本机副本清理失败，请在系统设置中清除应用数据。';

  @override
  String providerLogin(String name) {
    return '使用 $name 登录';
  }

  @override
  String get cancelAction => '取消';

  @override
  String get socialError => '登录已取消或验证失败，请重新开始';

  @override
  String get accountTitle => '账号';

  @override
  String get identitiesTitle => '其他登录方式';

  @override
  String get linkAction => '连接';

  @override
  String get unlinkAction => '断开';

  @override
  String get recentAuth => '关联和解绑须在交互登录后五分钟内完成。若被拒绝，请退出后重新登录；刷新令牌不能替代重新登录。';

  @override
  String get exportAction => '下载我的数据';

  @override
  String get eraseWarning => '无法恢复。如果你是工作区的所有者，整个工作区和其中的成员会一起删除；否则只删除你的账号和学习记录。';

  @override
  String get erasePending => '账号已删除。服务器还在清理剩下的文件。';

  @override
  String get eraseDone => '账号已删除';

  @override
  String get accountError => '没有成功。请重试；如果还不行，退出并重新登录后再试。';

  @override
  String get exportSaved => '文件已保存。想另存一份，可以用系统分享。';

  @override
  String get workspaceTitle => '选择工作区';

  @override
  String get noWorkspaces => '这个账号已经没有可以学习的工作区。可以删除账号，再用同一个邮箱注册一个新的空账号，也可以退出后换一个账号。';

  @override
  String get logoutEverywhere => '退出所有设备';

  @override
  String get logoutScope => '登录过这个账号的所有设备都要重新登录。已连接的 AI 助手和密钥仍可使用。';

  @override
  String get readFullContent => '阅读完整内容';

  @override
  String get frontFace => '正面';

  @override
  String get backFace => '背面';

  @override
  String get previousCard => '上一张';

  @override
  String get nextCard => '下一张';

  @override
  String get hideCard => '隐藏卡片';

  @override
  String get unfavorite => '取消收藏';

  @override
  String get unmute => '取消静音';

  @override
  String get contentLinkFailed => '无法打开链接，请检查 HTTPS 地址或浏览器后重试';

  @override
  String inlineImage(String alt) {
    return '内嵌图片未加载：$alt';
  }

  @override
  String get mathFallback => '公式无法渲染，显示原文';

  @override
  String get plainSource => '不带格式';

  @override
  String get renderFallback => '内容较长，已按原文显示';

  @override
  String privacyPurpose(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'external_ai': 'AI 讲解',
      'external_tts': '更自然的朗读',
      'diagnostics': '错误报告',
      'research': '研究',
      'other': '其他用途',
    });
    return '$_temp0';
  }

  @override
  String cachedAt(DateTime acquiredAt) {
    final intl.DateFormat acquiredAtDateFormat = intl.DateFormat.yMd(localeName);
    final String acquiredAtString = acquiredAtDateFormat.format(acquiredAt);

    return '保存于 $acquiredAtString';
  }

  @override
  String hitRate(double rate) {
    final intl.NumberFormat rateNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String rateString = rateNumberFormat.format(rate);

    return '$rateString';
  }

  @override
  String get networkError => '无法连接服务器，请检查网络后重试';

  @override
  String get genericError => '出错了，请稍后重试';

  @override
  String get protocolError => '服务器返回的数据格式不正确';

  @override
  String serverError(String message) {
    return '服务器错误：$message';
  }

  @override
  String get sessionExpired => '登录已失效，请重新登录';

  @override
  String get incompatibleServer => '服务器协议版本与 App 不兼容，请升级';

  @override
  String get legacyServer => '此服务器的旧登录兼容期已结束，请升级服务器后继续';

  @override
  String get reauthentication => '请重新登录。保存在这台设备上的卡片和作答都还在。';

  @override
  String get revocationUnconfirmed => '本机已退出，但服务器还没有确认。联网后重新登录并退出一次，就能确认。';

  @override
  String get localeEn => 'English';

  @override
  String get passwordTitle => '密码和邮箱';

  @override
  String get passwordEmail => '登录邮箱';

  @override
  String get passwordCurrent => '当前密码';

  @override
  String get passwordNext => '新密码';

  @override
  String get passwordCode => '邮件里的验证码';

  @override
  String get passwordVerify => '发送验证码';

  @override
  String get passwordResend => '重新发送验证码';

  @override
  String get passwordConfirm => '验证邮箱';

  @override
  String get passwordRequestReset => '发送重设验证码';

  @override
  String get passwordReset => '设置新密码';

  @override
  String get passwordChange => '修改密码';

  @override
  String get passwordAccepted => '如果这个邮箱可以使用，几分钟内会收到验证码。重新发送后，旧的验证码会失效。';

  @override
  String get passwordResetAccepted => '如果这个邮箱以前验证过，几分钟内会收到验证码。重新发送后，旧的验证码会失效。一直没有收到，说明它没有验证过，请联系管理服务器的人重设密码。';

  @override
  String get passwordVerified => '邮箱已验证，可以用来重设密码。';

  @override
  String get passwordResetDone => '密码已更新，请用新密码登录。';

  @override
  String get passwordError => '没有成功。请检查密码或验证码，验证码可能已过期。如果修改密码时断线，请先试试新密码。';

  @override
  String get passwordNoPassword => '这个账号没有设置密码。';

  @override
  String get passwordNoMail => '这台服务器不能发送邮件，忘记密码时请联系管理员。';

  @override
  String get passwordHint => '验证过的邮箱才能用来重设密码。先输入当前密码，再填写邮件里的验证码。';

  @override
  String get diagnosticTitle => '发送错误报告';

  @override
  String get diagnosticDescription => '只发送 App 版本、平台和错误类型，不含卡片内容。报告关联到你的账号，7 天后删除。';

  @override
  String get diagnosticUnavailable => '先在“隐私”里确认政策、年龄和地区，才能打开。';

  @override
  String get diagnosticFailed => '暂时无法确认，已关闭。';

  @override
  String diagnosticPolicy(String version) {
    return '政策版本 $version';
  }

  @override
  String get diagnosticNotice => '隐私政策';

  @override
  String get diagnosticWithdraw => '撤回之前的同意';

  @override
  String get diagnosticRetry => '重试';

  @override
  String get contentTitle => '我的内容';

  @override
  String get contentUnavailable => '需要更新的服务器才能写卡片。演示内容不能保存。';

  @override
  String get contentCreate => '新建卡组';

  @override
  String get contentStarter => '选现成的卡组';

  @override
  String get contentImport => '导入文件';

  @override
  String get contentAgent => '让 AI 助手来做';

  @override
  String get contentAddCard => '添加卡片';

  @override
  String get contentDeckTitle => '名称';

  @override
  String get contentDescription => '说明（可选）';

  @override
  String get contentLanguage => '语言';

  @override
  String get contentCreateAction => '创建';

  @override
  String get contentRetry => '重试';

  @override
  String get contentMore => '加载更多';

  @override
  String get contentEditDeck => '修改卡组信息';

  @override
  String get contentEmpty => '还没有卡组。写几张卡片、导入一份词表，或选一个现成的卡组。';

  @override
  String get contentPrivate => '公开之前，别人看不到。';

  @override
  String get contentStudy => '开始学习';

  @override
  String get contentInstall => '加入并学习';

  @override
  String get contentImportHint => '表格导出的 CSV 或文本、Anki 的 .apkg，或 .json 卡组文件。最大 4 MB（表格和文本）、10 MB（Anki）或 12 MB（.json）。';

  @override
  String get contentImportDraft => '存为草稿';

  @override
  String get contentImportPublish => '加入学习';

  @override
  String get contentImportedCardsError => '卡组已经导入，但卡片没有加载出来。';

  @override
  String contentAgentHint(String brand) {
    return '先把助手连接到 $brand，再告诉它想要什么卡组。';
  }

  @override
  String get contentFront => '正面';

  @override
  String get contentFrontBody => '正面补充（可选）';

  @override
  String get contentBack => '背面';

  @override
  String get contentBackBody => '背面补充（可选）';

  @override
  String get contentDraft => '草稿';

  @override
  String get contentSaved => '已保存';

  @override
  String get contentConflict => '别处也改过，你的内容还在。看看服务器上的版本，再决定用哪一份。';

  @override
  String get contentReload => '用那个版本';

  @override
  String get contentReapply => '保留我的';

  @override
  String get contentRich => '这张卡片包含图片、代码等内容，这里只能改标题，其余保持原样。';

  @override
  String get contentOrigin => '来源与署名';

  @override
  String get contentClaims => '这些信息由作者填写，未经核实。';

  @override
  String get contentProvenance => '来源链接';

  @override
  String get contentAttribution => '作者或出处';

  @override
  String get contentRights => '使用许可';

  @override
  String get contentReport => '报告问题';

  @override
  String get contentReportText => '哪里不对？';

  @override
  String get contentReportSent => '已经记下这个问题。';

  @override
  String get contentReports => '报告过的问题';

  @override
  String get contentHistory => '以前的版本';

  @override
  String get contentEvidenceMissing => '那个版本没有保存下来';

  @override
  String get contentCorrected => '已在此版本改好：';

  @override
  String get contentCorrect => '去修改';

  @override
  String get contentCorrecting => '保存后，这个问题会标记为已解决。';

  @override
  String get contentError => '没有成功。检查一下填写的内容，再试一次。';

  @override
  String get contentAgentRecipe =>
      '1. deck_create {\"title\":\"My topic\",\"language\":\"zh-CN\"}\n2. card_upsert {\"content_lifecycle\":true,\"auto_tts\":false,\"cards\":[{\"deck_id\":\"<deck_id>\",\"front\":{\"title\":\"Question\"},\"back\":{\"title\":\"Answer\"}}]}\n3. card_get {\"card_id\":\"<card_id>\"}\n4. card_publish {\"card_id\":\"<card_id>\",\"expected_revision\":1,\"publish\":true}';

  @override
  String contentServerGeneration(String value) {
    return '服务端生成记录：$value';
  }

  @override
  String contentImportedGeneration(String value) {
    return '导入来源的生成声明：$value';
  }

  @override
  String get accessHint => '不认识的设备，请退出它，再修改密码。';

  @override
  String get accessTokens => 'API 密钥';

  @override
  String get accessGrants => 'AI 助手';

  @override
  String get accessActive => '可以使用';

  @override
  String get accessRevoked => '已移除';

  @override
  String get accessExpired => '已过期';

  @override
  String get accessInactive => '未使用';

  @override
  String get accessUnknown => '状态未知';

  @override
  String get accessCurrent => '这台设备';

  @override
  String get accessEmpty => '这里还没有内容';

  @override
  String get accessRevoke => '移除';

  @override
  String get accessConfirm => '移除这项访问？';

  @override
  String get accessConfirmHint => '它将不能再操作你的卡片。以后需要时可以重新连接。';

  @override
  String get accessError => '没能读取或更新，请重试。';

  @override
  String get accessChanged => '登录状态有变化，请返回后重新打开这一页。';

  @override
  String get accessNext => '下一页';

  @override
  String get accessRefresh => '刷新';

  @override
  String accessExpiry(String date) {
    return '有效期至 $date';
  }

  @override
  String accessAuthTime(String date) {
    return '登录时间 $date';
  }

  @override
  String get accessScopesLimited => '其中部分权限已不适用于你现在的角色';

  @override
  String accessScopes(String scopes) {
    return '可以：$scopes';
  }

  @override
  String get libraryTitle => '资料库';

  @override
  String get reviewHistory => '复习历史';

  @override
  String get deliveryHistory => '上传记录';

  @override
  String get librarySearch => '搜索卡片';

  @override
  String get libraryUnsupported => '这台服务器还不支持资料库，学习不受影响。';

  @override
  String get librarySyncError => '没有加载出来。检查网络后再试一次。';

  @override
  String get libraryEmpty => '还没有卡片。写几张，或从社区加入一个卡组。';

  @override
  String get libraryNext => '加载更多';

  @override
  String get archivedCard => '已归档卡片';

  @override
  String reviewDisposition(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'scheduled': '已计入复习',
      'late_not_scheduled': '送达太晚，未计入',
      'future_not_scheduled': '设备时间超前，未计入',
      'not_rated': '只浏览，未计入',
      'legacy_unknown': '旧记录',
      'other': '结果未知',
    });
    return '$_temp0';
  }

  @override
  String deliveryState(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'pending': '等待同步',
      'delivered': '已同步',
      'rejected': '服务器未接受',
      'failed': '同步失败',
      'conflict': '收藏已在别处修改',
      'other': '状态未知',
    });
    return '$_temp0';
  }

  @override
  String get learningControls => '学习计划';

  @override
  String get retentionLabel => '想记住多少';

  @override
  String get retentionHelp => '越高，复习越频繁，记得越牢；越低，每天的复习越少。只影响之后的安排。';

  @override
  String get controlsUnavailable => '连上服务器后才能修改学习计划。';

  @override
  String get controlsUnsaved => '没能确认是否已保存，重新读取后再改。';

  @override
  String get controlsSaved => '已保存';

  @override
  String get controlsSaving => '正在保存，请稍候';

  @override
  String get controlsReload => '重新读取';

  @override
  String get controlsDefault => '恢复推荐设置';

  @override
  String get hiddenCards => '已隐藏的卡片';

  @override
  String get hiddenEmpty => '没有隐藏的卡片';

  @override
  String get suspendCard => '一直隐藏';

  @override
  String get buryCard => '隐藏 24 小时';

  @override
  String get resumeCard => '恢复学习';

  @override
  String get hiddenSuspended => '已隐藏，需手动恢复';

  @override
  String get hiddenBuried => '24 小时后自动恢复';

  @override
  String get hiddenMore => '显示更多';

  @override
  String get hideChoice => '隐藏这张卡片';

  @override
  String hudAudio(String lifecycle, double duck, double bgm) {
    final intl.NumberFormat duckNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String duckString = duckNumberFormat.format(duck);
    final intl.NumberFormat bgmNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String bgmString = bgmNumberFormat.format(bgm);

    return '状态 $lifecycle · 语音闪避 $duckString · 背景音量 $bgmString';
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

    return '预加载窗口 −$beforeString/+$afterString · 驻留 $residentString · 命中 $rateString';
  }

  @override
  String hudFeedback(int pending, int emitted) {
    final intl.NumberFormat pendingNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String pendingString = pendingNumberFormat.format(pending);
    final intl.NumberFormat emittedNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String emittedString = emittedNumberFormat.format(emitted);

    return '待上报 $pendingString · 已产生 $emittedString';
  }

  @override
  String serverProtocol(String version) {
    return '协议 $version';
  }

  @override
  String accountRole(String role) {
    String _temp0 = intl.Intl.selectLogic(role, {'owner': '所有者', 'member': '成员', 'learner': '学习者', 'other': '$role'});
    return '$_temp0';
  }

  @override
  String get localLearningEmpty => '暂无可离线阅读的卡片。';

  @override
  String get themeMode => '主题';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get customBackground => '背景';

  @override
  String get backgroundDefault => '天空';

  @override
  String get backgroundRose => '玫瑰';

  @override
  String get backgroundOcean => '海洋';

  @override
  String get backgroundForest => '森林';

  @override
  String get backgroundImage => '我的照片';

  @override
  String get backgroundPick => '用自己的照片';

  @override
  String get backgroundLocalOnly => '照片只保存在这台设备上。换成其他背景、退出登录或切换账号后会删除。';

  @override
  String get backgroundDim => '调暗';

  @override
  String get backgroundBlur => '模糊';

  @override
  String get appearanceError => '无法更新外观，请重试。';

  @override
  String get remoteHttpsRequired => '连接远程服务器时，请使用 HTTPS 传输凭据。';

  @override
  String usePublicServer(String name) {
    return '使用 $name 公共服务器';
  }

  @override
  String get useOwnServer => '使用自己的服务器';

  @override
  String publicServer(String name) {
    return '$name 公共服务器';
  }

  @override
  String get mcpHelpTitle => '连接 AI 助手（MCP）';

  @override
  String get mcpEndpoint => '服务器地址';

  @override
  String get mcpClientHelp =>
      '在 Claude 里添加为自定义连接器，或运行上面的命令。其他应用选择“Streamable HTTP”和“OAuth”。如果要求填写客户端 ID，请向管理员索取。服务器需要能从互联网访问。';

  @override
  String get mcpWorkspaceId => '工作区 ID';

  @override
  String get mcpConsentHint => '用你的账号密码登录，把工作区 ID 粘贴到登录页，核对权限后再同意。以后在 App 里切换工作区，不影响助手。';

  @override
  String get mcpUnconfirmed => '这台服务器没有说明是否支持选择工作区。同意前请核对页面上显示的工作区，或询问管理员。';

  @override
  String get mcpClaude => 'Claude Code（Claude 账号连接器）';

  @override
  String get mcpCli => 'Codex CLI（终端）';

  @override
  String get mcpCommunityPublishHelp => '助手要准备公开卡组时，需要你单独同意，并先在“公开的卡组”里设置公开名字。准备好的卡组在“公开的卡组”里等你确认后才公开。';

  @override
  String get mcpGrantHelp => '查看已连接的助手';

  @override
  String get mcpNoInventory => '请在助手的应用里断开连接，或联系管理员。';

  @override
  String mcpCopy(String label) {
    return '复制$label';
  }

  @override
  String get mcpCopied => '已复制';

  @override
  String get communityTitle => '社区';

  @override
  String get communitySignIn => '登录或注册';

  @override
  String get communityAdded => '已加入我的学习';

  @override
  String get communityFollow => '关注卡组';

  @override
  String get communityUnfollow => '取消关注';

  @override
  String get communityFollowing => '已关注';

  @override
  String get communityNew => '有新版本';

  @override
  String get communityHide => '隐藏卡组';

  @override
  String get communityBlock => '屏蔽作者';

  @override
  String get cardReportAction => '报告此卡问题';

  @override
  String get cardReportIncorrect => '内容错误';

  @override
  String get cardReportUnclear => '表述不清';

  @override
  String get cardReportLicence => '许可或署名有问题';

  @override
  String get cardReportCopyright => '版权';

  @override
  String get cardReportPrivacy => '隐私';

  @override
  String get cardReportAbuse => '辱骂或骚扰';

  @override
  String get cardReportSpam => '垃圾内容';

  @override
  String get cardReportUnsafe => '不安全内容';

  @override
  String get cardReportOther => '其他';

  @override
  String get cardReportNote => '补充说明（选填）';

  @override
  String get cardReportNotePrivacy => '只有社区管理员能看到你的补充说明。';

  @override
  String get cardReportInvalidNote => '请使用单行文字，最多 500 字。';

  @override
  String get cardReportSend => '提交报告';

  @override
  String get cardReportSent => '报告已提交。';

  @override
  String get cardReportUnavailable => '此服务器不支持逐卡报告。';

  @override
  String get cardReportSignIn => '请登录后报告这张卡的问题。';

  @override
  String get communityReport => '举报卡组';

  @override
  String get communityReason => '有什么问题？';

  @override
  String get communityDone => '已保存';

  @override
  String get communityUnavailable => '此服务器暂未提供该功能。';

  @override
  String get communityEmpty => '这里暂时没有公开卡片。';

  @override
  String get communityAgent => '连接 AI 助手';

  @override
  String get communityCopy => '复制链接';

  @override
  String get communityLinkCopied => '链接已复制';

  @override
  String get communityPublish => '公开一个卡组';

  @override
  String get communityName => '公开名字';

  @override
  String get communityRights => '我有权以 CC BY-SA 4.0 许可公开这些卡片，并同意本服务器保存、展示和分发它们。';

  @override
  String get communityCredits => '贡献者与署名';

  @override
  String get communitySources => '来源（每行一个）';

  @override
  String get communityChanges => '修改说明';

  @override
  String get communityApprove => '公开';

  @override
  String get communityPending => '等你确认';

  @override
  String get communityOmitted => '有些卡片带有图片、声音或附加信息，这些内容不会公开。';

  @override
  String get communityLanguage => '语言';

  @override
  String get communityMore => '加载更多';

  @override
  String get communityPreview => '预览卡组';

  @override
  String get communityDestination => '加入到哪个工作区？';

  @override
  String get communityNoWorkspace => '没有可写的工作区。';

  @override
  String communityAddedCount(int count) {
    return '已有 $count 位学习者加入';
  }

  @override
  String communityVersion(int version) {
    return '版本 $version';
  }

  @override
  String get communityAttribution => '社区作品署名';

  @override
  String get communityCreditButton => '署名';

  @override
  String get communitySourceList => '来源';

  @override
  String get communityRightsStatement => '权利声明';

  @override
  String get communityOpenShare => '打开分享页';

  @override
  String get communityShareOpenFailed => '无法打开分享页。';

  @override
  String get communityAttributionUnavailable => '暂时无法查看完整署名。';

  @override
  String get communityFollowingEmpty => '关注的卡组会列在这里，有新版本时会提示你。';

  @override
  String get communityDeckUnavailable => '这个卡组已无法在社区查看。';

  @override
  String get communityNoSource => '这个卡组里的卡片都还是草稿。先把卡片加入学习，再来公开。';

  @override
  String get cardMoreActions => '更多操作';

  @override
  String get showStudyTopBar => '显示顶部栏';

  @override
  String get hideStudyTopBar => '隐藏顶部栏';

  @override
  String get cardCopied => '已复制';

  @override
  String get cardExamples => '用法示例';

  @override
  String get cardBackExamples => '背面 · 用法示例';

  @override
  String get cardTags => '标签';

  @override
  String get cardUserAttributes => '卡片属性';

  @override
  String get cardCreditSection => '署名';

  @override
  String get cardFormula => '公式';

  @override
  String get cardCloze => '填空';

  @override
  String cardMoreTags(int count) {
    return '+$count';
  }

  @override
  String get searchDecks => '搜索卡组';

  @override
  String get navigationMenu => '更多';

  @override
  String get navStudy => '学习';

  @override
  String get navProfile => '我的';

  @override
  String get navUnavailable => '这台服务器没有开放社区。';

  @override
  String get settingsAccount => '账号与数据';

  @override
  String get cardTextSize => '学习卡片字号';

  @override
  String get cardTextSmaller => '较小';

  @override
  String get cardTextStandard => '标准';

  @override
  String get cardTextLarger => '较大';

  @override
  String get settingsAppearance => '外观';

  @override
  String get catalogAllLanguages => '全部语言';

  @override
  String get catalogOtherLanguage => '其他语言';

  @override
  String catalogCommandEvidence(String name) {
    return '命令 $name';
  }

  @override
  String catalogMatchingCards(int count, String query) {
    return '$count 张卡练习 $query';
  }

  @override
  String catalogMetadataMatch(String query) {
    return '卡组信息匹配 $query';
  }

  @override
  String get catalogSearchHint => '输入要查找的概念或命令。';

  @override
  String get catalogSearchInvalid => '请输入不超过 120 个字符，且不含控制字符。';

  @override
  String get catalogSearchRateLimited => '搜索过于频繁，请稍后重试。';

  @override
  String get catalogSearchUnavailable => '此服务器暂不支持概念搜索。';

  @override
  String get catalogClearSearch => '清除搜索';

  @override
  String get catalogDifficulty => '难度';

  @override
  String get catalogAllDifficulties => '全部难度';

  @override
  String get catalogIntroductory => '入门';

  @override
  String get catalogIntermediate => '进阶';

  @override
  String get catalogAdvanced => '高级';

  @override
  String get catalogGuestPreviewSignIn => '登录后可试练此卡组。';

  @override
  String get catalogSearch => '搜索社区卡组';

  @override
  String get catalogNoSearchResults => '没有找到匹配的卡组。';

  @override
  String get catalogJoin => '加入学习';

  @override
  String deckCardCount(int count) {
    return '$count 张卡片';
  }

  @override
  String catalogLearners(int count) {
    return '$count 人在学';
  }

  @override
  String cardBackContextProgress(int current, int total) {
    return '用法示例 · 示例 $current / $total';
  }

  @override
  String get cardBackEnd => '已到底';

  @override
  String get cardBackEndNext => '已到底 · 上滑下一张';

  @override
  String cardCopyExact(String command) {
    return '复制：$command';
  }

  @override
  String profileMetric(String metric, int count) {
    return '$metric $count';
  }

  @override
  String get studyPreviewJoinShort => '加入';

  @override
  String get studyPreviewContinue => '继续';

  @override
  String get catalogContinue => '已加入 · 继续学习';

  @override
  String get catalogUpdate => '有新版本 · 更新';

  @override
  String catalogUpdateTo(String title, int version) {
    return '$title 有新版本 · 更新到 v$version';
  }

  @override
  String get catalogAddVersion => '加入新版';

  @override
  String get catalogUpdateCopyHint => '新版会加入为单独的卡组。旧卡组及其复习记录会保留。';

  @override
  String get catalogUpdateHint => '会更新现有卡组并保留复习记录。你修改过的卡片会保留原样。作者移除的卡片会离开学习流。';

  @override
  String catalogUpdateSummary(int updated, int added, int archived, int keptLocal) {
    return '已更新 $updated 张，新增 $added 张，移除 $archived 张，保留你改过的 $keptLocal 张。';
  }

  @override
  String get studyDockSave => '收藏';

  @override
  String get studyDockSaved => '已收藏';

  @override
  String get cardMore => '更多';

  @override
  String get communityUpdateAction => '更新';

  @override
  String get communityDismissUpdate => '关闭版本提醒';

  @override
  String catalogDeckAction(String action, String deck) {
    return '$action：$deck';
  }

  @override
  String get feedEnd => '暂时刷完了。';

  @override
  String get offlineEnd => '手机上保存的卡片已经学完。你的答案已存好，联网后会自动上传。';

  @override
  String get communityJoin => '加入学习';

  @override
  String get catalogDiscover => '发现';

  @override
  String previewTryCards(int count) {
    return '试学 $count 张';
  }

  @override
  String previewSamplePosition(int number, int count) {
    return '第 $number 张，共 $count 张';
  }

  @override
  String get previewPracticeOnly => '试学不计入学习进度。';

  @override
  String get previewPrompt => '题目';

  @override
  String get previewAnswer => '答案';

  @override
  String get previewExplanation => '解析';

  @override
  String get previewRevealAnswer => '查看答案';

  @override
  String get previewShowPrompt => '返回题目';

  @override
  String previewViewAll(int count) {
    return '查看全部 $count 张';
  }

  @override
  String get previewSourceLicence => '来源与许可';

  @override
  String get previewDeckDescription => '卡组简介';

  @override
  String get previewOutcomeFallback => '先试一张，看看能学到什么。';

  @override
  String get previewMore => '更多';

  @override
  String get previewRetryFollowing => '重新加载关注状态';

  @override
  String get communityDiffTitle => '更新了什么';

  @override
  String communityDiffVersions(int from, int to) {
    return '第 $from 版 → 第 $to 版';
  }

  @override
  String communityDiffAddedCount(int count) {
    return '新增 $count 张';
  }

  @override
  String communityDiffEditedCount(int count) {
    return '修改 $count 张';
  }

  @override
  String communityDiffArchivedCount(int count) {
    return '移除 $count 张';
  }

  @override
  String communityDiffKeptCount(int count) {
    return '保留你改过的 $count 张';
  }

  @override
  String communityDiffUnchangedCount(int count) {
    return '未变更 $count 张';
  }

  @override
  String get communityDiffAdded => '新增';

  @override
  String get communityDiffEdited => '修改 · 保留复习历史';

  @override
  String get communityDiffArchived => '移除 · 不再出现在学习里，复习记录保留';

  @override
  String get communityDiffKept => '保留你改过的内容和复习记录';

  @override
  String get communityDiffLegacy => '原副本的卡片会保留，此版本的卡片会加入卡组。';

  @override
  String get communityDiffFront => '正面';

  @override
  String get communityDiffBack => '背面';

  @override
  String get communityDiffLanguage => '语言';

  @override
  String get communityDiffTags => '标签';

  @override
  String get communityDiffBefore => '更新前';

  @override
  String get communityDiffAfter => '更新后';

  @override
  String get communityDiffEmptyField => '空白';

  @override
  String get communityDiffLoading => '正在加载卡片变更…';

  @override
  String get communityDiffMore => '加载更多变更';

  @override
  String get communityDiffRefresh => '重新加载变更';

  @override
  String get communityDiffStale => '卡组已有变化，请重新加载以查看当前变更。';

  @override
  String get communityOverlapTitle => '你可能已有这些卡片';

  @override
  String communityOverlapCount(int count, int total) {
    return '共 $total 张卡片，其中 $count 张重叠';
  }

  @override
  String communityOverlapPartial(int count, int total) {
    return '共 $total 张卡片，至少 $count 张重叠';
  }

  @override
  String get communityOverlapLineage => '来自同一个社区卡组';

  @override
  String communityOverlapOpen(String title) {
    return '打开 $title';
  }

  @override
  String get communityOverlapMore => '还有其他卡组存在重叠。';

  @override
  String get communityOverlapJoin => '仍然加入';

  @override
  String get settingsAdvanced => '高级';

  @override
  String get keyPointsTitle => '要点整理';

  @override
  String serverInfoLastRefreshed(String date) {
    return '已保存的服务器信息 · 上次更新于 $date';
  }

  @override
  String get serverInfoRefreshUnknown => '已保存的服务器信息 · 更新时间未知';

  @override
  String get listenMode => '自动朗读';

  @override
  String get listenModeDescription => '打开卡片时读正面，翻面时读第一个例句';

  @override
  String get pronunciationRate => '朗读速度';

  @override
  String pronunciationSpeak(String text) {
    return '朗读：$text';
  }

  @override
  String pronunciationMissingVoice(String language) {
    return '请在 Android 文字转语音设置中安装 $language 的离线语音。';
  }

  @override
  String get pronunciationNoService => '这部手机没有安装文字转语音服务。';

  @override
  String get pronunciationEnableServer => '启用服务端发音';

  @override
  String get pronunciationRecipient => '语音服务是 ElevenLabs。';

  @override
  String get pronunciationSettings => '文字转语音设置';

  @override
  String get pronunciationUnavailable => '暂时无法朗读。';

  @override
  String get byoAiTitle => '使用自己的 AI';

  @override
  String get byoAiEnable => '使用自己的 AI 服务';

  @override
  String get byoAiSettingsHint => '讲解和例句由你选择的 AI 服务生成，手机直接连接它，费用由它向你收取。支持 OpenAI 格式的服务都可以用。';

  @override
  String get byoAiBase => '服务地址';

  @override
  String get byoAiKey => '密钥';

  @override
  String get byoAiKeySaved => '已保存，留空则不变';

  @override
  String get byoAiModel => '模型';

  @override
  String get byoAiDailyCap => '每天最多使用次数';

  @override
  String get byoAiCapHint => '1 到 200 次，防止费用超出预期。选模型和测试连接也计入。';

  @override
  String get byoAiFetchModels => '从列表里选模型';

  @override
  String get byoAiTest => '测试连接';

  @override
  String get byoAiSave => '保存';

  @override
  String get byoAiWithdraw => '停止使用';

  @override
  String get byoAiDelete => '删除密钥和设置';

  @override
  String get byoAiConsentTitle => '允许使用此 AI 服务？';

  @override
  String get byoAiConsentText => '解释和生成例句时，手机会把卡片文字和你输入的问题直接发给此服务。检查句子时，还会发送你写的句子。服务可能存储这些文字并对请求收费。你可以在此撤回同意。';

  @override
  String get byoAiCleartextWarning => '此地址使用未加密的 HTTP。局域网中的其他人可能读到密钥和文字。仅在信任此网络时继续。';

  @override
  String get byoAiAgree => '同意并继续';

  @override
  String get byoAiInvalid => '请检查地址、密钥、模型和每天的次数。地址要用 https，本机和局域网地址可以用 http。';

  @override
  String get byoAiLimitReached => '今天的 AI 请求已达上限。';

  @override
  String get byoAiUnavailable => '暂时无法从自带 AI 服务获取结果。';

  @override
  String get byoAiModelsUnavailable => '无法获取模型列表。可以手动输入模型 ID，再测试连接。';

  @override
  String get byoAiConnected => '连接正常';

  @override
  String get byoAiSaved => '已保存';

  @override
  String get byoAiWithdrawn => '已停止使用';

  @override
  String get byoAiDeleted => '已删除';

  @override
  String get byoAiExplain => '解释这张卡';

  @override
  String get byoAiExamples => '更多例句';

  @override
  String get byoAiCheck => '检查我的句子';

  @override
  String get byoAiSentence => '用卡片中的词或句型写一句话';

  @override
  String get byoAiDisclosure => 'AI 生成，可能有误';

  @override
  String get byoAiPrivateCopy => '保存副本到私有卡组';

  @override
  String get byoAiSaveNotice => '选择卡组后，例句会发送到当前学习服务器，并作为草稿卡片保存在该卡组中。';

  @override
  String get byoAiCopySaved => '例句已保存为草稿卡片。';

  @override
  String get byoAiNoDeck => '请先在「我的」中创建私有卡组。';

  @override
  String get byoAiPhoneSource => '手机直连 · AI 生成，可能有误';

  @override
  String get byoAiServerSource => '学习服务器 · AI 生成，可能有误';

  @override
  String get forgotPassword => '忘记密码？';

  @override
  String get registrationConsentTitle => '注册前请确认';

  @override
  String get registrationConsentPending => '勾选以上两项并选择所在地区后即可注册。';

  @override
  String get registrationPolicyChoice => '我已阅读隐私告知，并接受服务条款';

  @override
  String registrationAdultIn(String region) {
    return '我自述居住在“$region”，并已达到当地的成年年龄';
  }

  @override
  String get registrationConsentPendingShort => '勾选以上两项后即可注册。';

  @override
  String get registrationAgeHint => '这些信息仅用于确认你能否使用此服务器。未成年人及不支持地区的用户无法在此注册。';

  @override
  String policyVersions(String notice, String terms) {
    return '版本：$notice · $terms';
  }

  @override
  String get regionLabel => '地区';

  @override
  String get showPassword => '显示密码';

  @override
  String get hidePassword => '隐藏密码';

  @override
  String get workspaceIntro => '选择要进入学习的工作区。';

  @override
  String get workspaceAccountSection => '账号';

  @override
  String get appVersionTitle => '应用版本';

  @override
  String get guestStudyTitle => '你的学习流';

  @override
  String get guestStudyBody => '登录后会保存学习进度。从社区加入的卡组会出现在这里，到了该复习的时候卡片会再次出现。';

  @override
  String get guestBrowseCommunity => '浏览社区卡组';

  @override
  String get guestProfileTitle => '尚未登录';

  @override
  String get guestProfileBody => '浏览社区无需登录。登录后可以学习、保存进度并发布自己的卡组。';

  @override
  String get connectIntentAdd => '登录或免费注册后即可把这个卡组加入你的学习流，完成后会回到这里继续。';

  @override
  String get connectIntentFollow => '登录或免费注册后即可关注这个卡组并收到更新。';

  @override
  String get connectIntentPublish => '登录或免费注册后即可发布自己的卡组。';

  @override
  String get connectIntentGeneric => '登录或免费注册后即可继续。';

  @override
  String get emailInvalid => '请输入有效的邮箱地址。';

  @override
  String get passwordRequired => '请输入密码。';

  @override
  String get passwordTooShort => '密码至少需要 8 个字符。';

  @override
  String get passwordRule => '至少 8 个字符';

  @override
  String get displayNameRequired => '请输入其他学习者看到的名称。';

  @override
  String get loginWrongCredentials => '邮箱或密码不正确。请检查后重试，或注册新账号。';

  @override
  String get registerEmailTaken => '该邮箱已注册，请直接登录。';

  @override
  String get registerCheckFields => '服务器未接受这些信息。请检查邮箱、密码和显示名称后重试。';

  @override
  String get authTooManyAttempts => '尝试过于频繁，请稍后重试。';

  @override
  String get registerClosed => '此服务器当前不接受新账号注册。已有账号仍可登录。';

  @override
  String get authServiceUnavailable => '服务器繁忙或暂时不可用，请稍后重试。';

  @override
  String get communityHiddenBlocked => '隐藏的卡组和作者';

  @override
  String get communityHiddenDecks => '已隐藏的卡组';

  @override
  String get communityHiddenDecksEmpty => '你还没有隐藏社区卡组。';

  @override
  String get communityUnhide => '重新显示';

  @override
  String get communityBlockedAuthors => '屏蔽的作者';

  @override
  String get communityBlockedAuthorsEmpty => '你还没有屏蔽作者。';

  @override
  String get communityUnblock => '取消屏蔽';

  @override
  String get communityLoadMore => '加载更多';

  @override
  String get communityDiscardProposal => '不公开';

  @override
  String get communityProposalDiscarded => '没有公开。';

  @override
  String get communityUnpublish => '停止公开';

  @override
  String get communityUnpublishConfirm => '别人将无法再找到或加入这个卡组。已经加入的人会保留自己的那一份。';

  @override
  String get communityUnpublished => '已停止公开。';

  @override
  String get communityOwnerReports => '别人反馈的问题';

  @override
  String get communityOwnerReportsEmpty => '没有人反馈问题。';

  @override
  String communityReportedCard(int position, int version) {
    return '第 $position 张卡 · 版本 $version';
  }

  @override
  String get contentDeleteCard => '删除卡片';

  @override
  String get contentDeleteCardConfirm => '这张卡片和它的复习进度会永久删除，无法恢复。';

  @override
  String get contentCardDeleted => '卡片已删除';

  @override
  String get usageTitle => '本月用量';

  @override
  String usagePeriod(String period) {
    return '$period';
  }

  @override
  String get usageTtsChars => '生成语音的字数';

  @override
  String get usageMcpCalls => 'AI 助手操作次数';

  @override
  String get usageCardWrites => '新增和修改的卡片';

  @override
  String usageOf(String used, String limit) {
    return '已用 $used / $limit';
  }

  @override
  String usageNoLimit(String used) {
    return '已用 $used · 不限额';
  }

  @override
  String usageHeld(String held) {
    return '$held 为进行中的任务预留';
  }

  @override
  String get usageUnavailable => '暂时读不到用量。';

  @override
  String get contentChooseFile => '选择文件';

  @override
  String get contentClearFile => '移除文件';

  @override
  String contentFileTooLarge(int megabytes) {
    return '文件超过 $megabytes MB，无法导入。';
  }

  @override
  String get contentFileUnsupported => '请选择 .csv、.tsv、.txt、.apkg 或 .json 文件。';

  @override
  String get contentFileUnreadable => '无法读取该文件，请重新选择。';

  @override
  String get contentExportFile => '存成文件';

  @override
  String get contentExported => '卡组文件已经准备好';

  @override
  String get explainStillPreparing => '完整解释仍在生成，先显示要点整理。';

  @override
  String get explainCheckAgain => '再次查看';

  @override
  String get recallFailedShort => '没记住';

  @override
  String get recallFailedAction => '没记住，尽快再复习';

  @override
  String get recallFailedUndo => '撤销“没记住”';

  @override
  String get activityTitle => '学习节奏';

  @override
  String activityStreak(int days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: '连续学习 $days 天', zero: '复习一张卡片，开始连续学习');
    return '$_temp0';
  }

  @override
  String get activityReviews => '最近 14 天的复习';

  @override
  String get activityUpcoming => '未来 7 天要复习的卡片';

  @override
  String activityDay(String day, int count) {
    return '$day：$count';
  }

  @override
  String get activityUnavailable => '暂时无法加载学习节奏';

  @override
  String get dailyNewTitle => '每天的新卡';

  @override
  String get dailyNewHelp => '只限制没学过的卡片。每天凌晨 4 点重新计算。';

  @override
  String get dailyNewNoLimit => '不限';

  @override
  String dailyNewToday(int count) {
    return '今天已学 $count 张新卡';
  }

  @override
  String get feedEmptyDailyLimit => '今天的新卡已经学完，暂时没有到期的复习。';

  @override
  String get feedEmptyAdjustLimit => '调整每天的新卡';

  @override
  String get contentDeleteDeck => '删除卡组';

  @override
  String contentDeleteDeckConfirm(String title) {
    return '“$title”和其中全部卡片、复习进度会永久删除，无法恢复。';
  }

  @override
  String get contentDeckDeleted => '卡组已删除';

  @override
  String get contentPaste => '粘贴词表';

  @override
  String get contentPasteHint =>
      '每行一张卡片，先正面后背面。中间用短横线、冒号或制表符隔开；两种文字之间只空一格也可以，例如「apple - 苹果」或「apple 苹果」。也可以用 Q: 和 A: 分行书写。';

  @override
  String get contentPasteField => '词表';

  @override
  String contentPasteFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '识别到 $count 张卡片。', zero: '还没有识别到卡片。');
    return '$_temp0';
  }

  @override
  String contentPasteSkipped(int count) {
    return '$count 行没有背面，将被跳过。';
  }

  @override
  String contentPasteTooMany(int count) {
    return '每次最多导入 $count 张卡片。';
  }

  @override
  String get explainCard => '解释这张卡片';

  @override
  String get aiTaskUnavailable => '此服务器的 AI 暂时无法完成这项任务。请稍后重试，或在“设置 › AI 助手”中使用自己的 AI 服务。';

  @override
  String get communityBrowse => '浏览社区卡片';

  @override
  String get communityBrowseEmpty => '社区卡片都看过了，过些时候再来看看。';

  @override
  String get communityBrowseBack => '回到我的卡片';

  @override
  String get studyListEmpty => '还没有可学的卡片。先选一个现成的卡组，去社区找一个，或自己写几张。';

  @override
  String studyListCounts(int due, int fresh) {
    return '到期 $due · 新卡 $fresh';
  }

  @override
  String get studyListLeaveOut => '移出全部卡组';

  @override
  String get studyListInclude => '加回全部卡组';

  @override
  String get studyListExcluded => '不在全部卡组中';

  @override
  String get studyDone => '现在都学完了';

  @override
  String studyNextDue(String when) {
    return '下次学习：$when';
  }

  @override
  String get studyNextDueTomorrow => '下次学习：明天';

  @override
  String get studyPractice => '继续练习';

  @override
  String get studyPracticeHint => '练习的是还没到期的卡片，作答仍会计入复习。';

  @override
  String get practiceDone => '每张卡片都练过了';

  @override
  String get practiceBack => '回到学习';

  @override
  String studyTodayReviews(int count) {
    return '今天复习了 $count 次';
  }

  @override
  String studyLeftLabel(int count) {
    return '还有 $count 张要学';
  }

  @override
  String get swipeReleaseNext => '松手看下一张';

  @override
  String get swipeReleasePrevious => '松手回到上一张';

  @override
  String get undoAnswer => '撤销刚才的作答';

  @override
  String get studyCreateOrImport => '创建或导入卡片';

  @override
  String get catalogAdded => '已加入';

  @override
  String get catalogSelect => '选几个一起加入';

  @override
  String get catalogPick => '选择';

  @override
  String catalogSelected(int count) {
    return '已选 $count 个';
  }

  @override
  String catalogAddSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '加入 $count 个卡组', zero: '加入卡组');
    return '$_temp0';
  }

  @override
  String get catalogAdding => '正在加入…';

  @override
  String catalogSelectLimit(int count) {
    return '一次最多加入 $count 个卡组。';
  }

  @override
  String catalogBatchAdded(int count) {
    return '已加入 $count 个卡组';
  }

  @override
  String catalogBatchPartial(int added, int total) {
    return '已加入 $added 个，共选 $total 个。其余的仍在选择中。';
  }

  @override
  String get catalogBatchNone => '没有加入任何卡组，仍保留选择。';

  @override
  String get catalogBatchOverlap => '和你已有的卡片重复，请单独加入再决定。';

  @override
  String get backupTitle => '备份或搬家';

  @override
  String get backupHint => '存一份副本，或搬到另一台服务器';

  @override
  String get backupIntro => '备份是一个文件，包含你的全部卡组、图片、声音，以及每张卡片记得有多牢。可以妥善保存，也可以在另一个服务器上恢复，例如你自己运行的服务器。';

  @override
  String get backupNoProgress => '这个服务器版本较旧，备份只包含卡片，不包含学习进度。';

  @override
  String get backupSave => '保存备份';

  @override
  String get backupRestore => '恢复备份';

  @override
  String get backupStays => '连续天数、每日记录和你分享的卡组留在这个账号里。这个账号不会被更改或删除。';

  @override
  String backupStep(int done, int total, String deck) {
    return '第 $done 个，共 $total 个：$deck';
  }

  @override
  String backupSaved(int decks, int cards) {
    return '已保存 $decks 个卡组，其中 $cards 张卡片带有学习进度。';
  }

  @override
  String backupRestored(int decks, int cards) {
    return '新增 $decks 个卡组，$cards 张卡片恢复了学习进度。';
  }

  @override
  String backupAlreadyHere(int decks) {
    return '有 $decks 个卡组这里已经有了，没有重复添加。';
  }

  @override
  String backupWithoutMedia(String decks) {
    return '图片和声音太大，以下卡组只保存了文字：$decks';
  }

  @override
  String backupFailed(String decks) {
    return '没有包含：$decks';
  }

  @override
  String get backupInterrupted => '中途停下了。请检查网络后重试。再次恢复同一个文件会接着完成。';

  @override
  String get backupUnreadable => '这不是 Memoswish 的备份，或者文件已损坏。';

  @override
  String get backupNewer => '这个备份来自更新版本的 Memoswish。请先更新 App 再试。';

  @override
  String get reminderTitle => '每日提醒';

  @override
  String get reminderHint => '只在当天还没学习时提醒';

  @override
  String get reminderBlocked => '手机设置中关闭了 Memoswish 的通知，请先打开。';

  @override
  String get reminderTime => '提醒时间';

  @override
  String get reminderNotification => '今天的卡片准备好了。';

  @override
  String updateTitle(String version) {
    return 'Memoswish $version 已发布';
  }

  @override
  String get updateHint => '从网站下载新版本，卡片和学习进度保持不变。';

  @override
  String get communityShare => '分享卡组';

  @override
  String get catalogSort => '排列方式';

  @override
  String get catalogSortPopular => '最多人学';

  @override
  String get catalogSortNewest => '最新';

  @override
  String get contentFileEncoding => '无法读取这个文件里的文字。请在表格软件中另存为“CSV UTF-8”，再重新选择。';

  @override
  String get contentImportJson => '改为粘贴 JSON';

  @override
  String get contentLanguageCode => '语言代码，例如 en-US';

  @override
  String get contentTwoWay => '双向学习';

  @override
  String get contentTwoWayHint => '再加一张先显示背面的卡片。';

  @override
  String get contentSaveAnother => '保存，写下一张';

  @override
  String get contentSavedNext => '已保存，继续写下一张。';

  @override
  String contentPasteSplit(int decks, int count) {
    return '会分成 $decks 个卡组，每个最多 $count 张。';
  }

  @override
  String get sharedDecksTitle => '公开的卡组';

  @override
  String get sharedDecksPublic => '所有人都能找到';

  @override
  String get sharedDecksEmpty => '还没有公开过卡组。公开后，别人可以找到它并一起学习。';

  @override
  String get publishIntro => '公开后，社区里的人都能找到、学习和复制这个卡组。你的学习进度不会公开。';

  @override
  String get publishDeck => '卡组';

  @override
  String get publishDeckMissing => '先选一个卡组。';

  @override
  String get publishNoDecks => '还没有可以公开的卡组。先在“我的内容”里新建一个，或加几张卡片。';

  @override
  String get publishAlreadyPublic => '已公开';

  @override
  String publishTooMany(int limit, int count) {
    return '公开的卡组最多 $limit 张卡片。这里有 $count 张，会公开前 $limit 张。';
  }

  @override
  String publishDraftsStay(int count) {
    return '$count 张草稿不会公开。';
  }

  @override
  String get publishUpdateTitle => '更新公开的卡组';

  @override
  String publishUpdateHint(int version) {
    return '这个卡组已经公开（版本 $version）。这次会更新它，不会多出一份。';
  }

  @override
  String get publishUpdateAction => '更新';

  @override
  String get publishNameHint => '会显示在卡组旁边。别人看不到你的账号名和邮箱。';

  @override
  String get publishNameMissing => '填一个公开名字。';

  @override
  String get publishOrigin => '这些卡片是哪来的？';

  @override
  String get publishOriginMine => '是我自己写的';

  @override
  String get publishOriginOthers => '用了别人的内容';

  @override
  String get publishOriginOthersHint => '比如课本、网站或别人的卡组';

  @override
  String get publishOriginMissing => '选一项，别人才知道内容从哪来。';

  @override
  String get publishSourcesHint => '书名、网址或作者';

  @override
  String get publishSourcesMissing => '至少写一个来源。';

  @override
  String publishOwnSource(String name) {
    return '$name 自己编写';
  }

  @override
  String get publishContinue => '预览';

  @override
  String get publishReviewTitle => '公开前看一遍';

  @override
  String publishBy(String name) {
    return '作者 $name';
  }

  @override
  String get publishChangesLabel => '改动';

  @override
  String get publishLicence => '别人可以复制和修改，但要写明来自你，并用同样的方式分享。';

  @override
  String get publishRightsMissing => '勾选后才能公开。';

  @override
  String publishPreparedBy(String client) {
    return '由 $client 准备';
  }

  @override
  String get publishDiscardTitle => '不公开这个卡组？';

  @override
  String get publishDiscardMessage => '这份待公开的内容会被删除，你自己的卡组不受影响。';

  @override
  String get publishDoneTitle => '卡组已公开';

  @override
  String get publishUpdatedTitle => '公开的卡组已更新';

  @override
  String publishDoneHint(String title) {
    return '现在大家都能在社区里找到“$title”。';
  }

  @override
  String get publishOpen => '在社区里查看';

  @override
  String get publishRefused => '服务器没有接受这个卡组。检查来源和名字里有没有私人链接或编号，再试一次。';

  @override
  String get publishChanged => '卡组刚刚有变化。返回后再预览一次。';

  @override
  String get doneAction => '完成';

  @override
  String get unsavedTitle => '放弃没保存的内容？';

  @override
  String get unsavedMessage => '现在离开，刚才填的内容就没有了。';

  @override
  String get unsavedDiscard => '放弃';

  @override
  String get unsavedKeep => '继续编辑';

  @override
  String get publishCredits => '要感谢的人（可不填）';

  @override
  String get publishChanges => '改了什么（可不填）';

  @override
  String get settingsStudy => '学习';

  @override
  String get settingsSound => '声音';

  @override
  String get settingsCommunity => '社区';

  @override
  String get settingsMore => '其他';

  @override
  String get settingsLicences => '开放源代码许可';

  @override
  String get settingsAdvancedHint => 'AI 密钥、已连接的应用、服务器和故障排查';

  @override
  String get settingOn => '已开启';

  @override
  String get settingOff => '未开启';

  @override
  String get learningControlsHint => '新卡、复习和隐藏的卡片';

  @override
  String studyPlanLimit(int count) {
    return '每天 $count 张新卡';
  }

  @override
  String get studyPlanNoLimit => '新卡不限';

  @override
  String get muteAllHint => '音乐和朗读都不出声';

  @override
  String get communityShow => '显示社区';

  @override
  String get communityShowHint => '关闭后只看自己的内容，已加入的卡组不受影响';

  @override
  String get backgroundChange => '换一张照片';

  @override
  String get accountHint => '登录方式、设备和你的数据';

  @override
  String get accountSignIn => '登录';

  @override
  String get accountData => '你的数据';

  @override
  String get backupSaveHint => '把全部卡组和进度存成一个文件';

  @override
  String get backupRestoreHint => '从备份文件里取回卡组和进度';

  @override
  String get privacyHint => '哪些内容会被共享，由你决定';

  @override
  String get signOut => '退出登录';

  @override
  String signOutTitle(String action) {
    return '$action？';
  }

  @override
  String get signOutMessage => '卡片和进度都保存在服务器上。下次用邮箱和密码登录就能继续。';

  @override
  String get leaveDemo => '退出演示';

  @override
  String get disconnectServer => '断开连接';

  @override
  String get disconnectMessage => '卡片和进度都保存在服务器上。下次输入服务器地址就能继续。';

  @override
  String get changeServerTitle => '换一台服务器？';

  @override
  String get changeServerAction => '换一台服务器';

  @override
  String get changeServerHint => '会先退出登录，再输入新的服务器地址';

  @override
  String get advancedAi => 'AI';

  @override
  String get advancedTroubleshooting => '故障排查';

  @override
  String get byoAiHint => '用自己的密钥生成讲解和例句';

  @override
  String get mcpHint => '让 Claude 或 Codex 替你做卡片';

  @override
  String serverVersion(String version) {
    return '版本 $version';
  }

  @override
  String get usageHint => '服务器可能为每个账号设有上限，每月重新计算。';

  @override
  String get retentionTitle => '复习的频率';

  @override
  String get hiddenHint => '学习时可以在“更多”里隐藏卡片，隐藏后会出现在这里。';

  @override
  String resumeCardNamed(String title) {
    return '恢复学习：$title';
  }

  @override
  String get notLinked => '未连接';

  @override
  String get exportHint => '账号信息、学习记录和设置';

  @override
  String get workspaceExportHint => '包含这个工作区的全部卡组和素材';

  @override
  String get workspaceSection => '工作区';

  @override
  String get workspaceHint => '工作区是和别人共用卡片的地方。只有自己用时，不用理会这些选项。';

  @override
  String get workspaceSwitch => '切换工作区';

  @override
  String get leaveWorkspaceTitle => '离开这个工作区？';

  @override
  String get leaveWorkspaceWarning => '你在这个工作区的学习进度会删除，且无法恢复。共用的卡片会留给其他成员。';

  @override
  String get deleteWorkspaceTitle => '删除这个工作区？';

  @override
  String get deleteWorkspaceWarning => '工作区里的全部卡片和素材会从所有成员那里删除，且无法恢复。';

  @override
  String get closeAccountTitle => '删除你的账号？';

  @override
  String get closeAccountWarning =>
      '你的账号会从这台服务器删除，所有工作区里的学习进度和只有你在用的卡片也一起删除，且无法恢复。用同一个邮箱重新注册，得到的是新的空账号。\n\n想保留卡片和进度，请先备份。';

  @override
  String closeAccountWorkspaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '只有你在用的 $count 个工作区也会一起删除。');
    return '$_temp0';
  }

  @override
  String get logoutEverywhereTitle => '退出所有设备？';

  @override
  String get accessDevicesTitle => '登录过的设备';

  @override
  String get accessAppsTitle => '已连接的应用和密钥';

  @override
  String get accessAppsHint => '查看或移除能操作你卡片的应用';

  @override
  String get accessAppsIntro => '这些应用和密钥可以操作你的卡片。不认识或不再使用的，可以移除。';

  @override
  String get accessDevice => '设备';

  @override
  String get accessApp => '应用';

  @override
  String get accessSignOut => '退出';

  @override
  String get accessSignOutTitle => '让这台设备退出登录？';

  @override
  String get accessSignOutHint => '那台设备需要重新登录才能继续使用。';

  @override
  String get accessCurrentHint => '这是你正在使用的设备，你需要重新登录。';

  @override
  String accessScope(String scope) {
    String _temp0 = intl.Intl.selectLogic(scope, {
      'content_read': '查看卡片',
      'content_write': '新增和修改卡片',
      'feed_read': '查看学习内容',
      'feedback_write': '记录作答',
      'media_read': '查看图片和声音',
      'media_write': '添加图片和声音',
      'tts_generate': '生成语音',
      'community_publish': '提交公开卡组',
      'other': '其他操作',
    });
    return '$_temp0';
  }

  @override
  String get listSeparator => '、';

  @override
  String get passwordResetTitle => '忘记密码';

  @override
  String get passwordChangeTitle => '修改密码';

  @override
  String get passwordChangeHint => '修改后，所有设备、AI 助手和密钥都要重新登录或连接。';

  @override
  String get passwordForgotTitle => '用邮件重设密码';

  @override
  String get passwordForgotHint => '只有以前验证过的邮箱才会收到验证码，30 分钟内有效。重设后，所有设备、AI 助手和密钥都要重新登录或连接。';

  @override
  String get passwordVerifyTitle => '验证邮箱';

  @override
  String get privacyAgreements => '政策与条款';

  @override
  String privacyVersion(String version) {
    return '版本 $version';
  }

  @override
  String get privacyAgeQuestion => '是否成年';

  @override
  String get privacyPurposes => '可以共享给其他服务的内容';

  @override
  String privacyPurposeHint(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'external_ai': '把卡片内容、你的提问和语言发送给外部 AI 服务',
      'external_tts': '把要朗读的文字发送给外部语音服务',
      'diagnostics': '发送出错时的技术信息，不含卡片内容',
      'research': '用途见隐私政策',
      'other': '只能关闭，不能再打开',
    });
    return '$_temp0';
  }

  @override
  String get privacyGateHint => '开始学习前，请先确认下面几项。';

  @override
  String get mcpIntro => '连接后，AI 助手可以按你的要求新建、整理和修改卡片。';

  @override
  String get mcpStepConnect => '1. 添加这个地址';

  @override
  String get mcpStepSignIn => '2. 用浏览器登录';

  @override
  String get mcpStepManage => '3. 随时查看或移除';

  @override
  String get byoAiProvider => 'AI 服务';

  @override
  String get byoAiBaseHint => '在服务的说明里通常叫 Base URL';

  @override
  String get byoAiKeyHint => '在服务的网站上创建，只保存在这台设备上';

  @override
  String get byoAiWithdrawHint => '不再向它发送内容，密钥仍会保留';

  @override
  String get byoAiDeleteTitle => '删除密钥和设置？';

  @override
  String get byoAiDeleteMessage => '想再使用时，需要重新填写。';

  @override
  String get privacyNoPolicy => '这台服务器没有设置隐私政策，外部 AI 和语音服务因此保持关闭。有疑问请联系管理员。';

  @override
  String get saveAction => '保存';

  @override
  String get publicNameUnset => '还没有设置';

  @override
  String get contentAdd => '添加卡组';

  @override
  String get contentCreateHint => '自己写卡片';

  @override
  String get contentPasteShort => '一行一张卡片';

  @override
  String get contentImportShort => '表格、Anki 或 Memoswish 卡组';

  @override
  String get contentStarterHint => '加入后马上可以学';

  @override
  String get contentAgentShort => '用你自己的 Claude 或 Codex';

  @override
  String get contentAgentSteps => '助手会用到的步骤';

  @override
  String get contentCards => '卡片';

  @override
  String get contentDeckEmpty => '这个卡组还没有卡片。';

  @override
  String get contentCardsError => '卡片没有加载出来。';

  @override
  String get contentPublishDeck => '公开到社区';

  @override
  String get contentDeckTitleMissing => '给卡组起个名字。';

  @override
  String get contentEditCard => '修改卡片';

  @override
  String get contentCard => '卡片';

  @override
  String get contentFrontMissing => '先写正面。';

  @override
  String get contentStudyCard => '学习这张卡片';

  @override
  String get contentStudyCardOff => '先存成草稿，学习时不会出现';

  @override
  String get contentImportJsonField => '卡组 JSON';

  @override
  String get contentPastePreview => '会变成这样的卡片';

  @override
  String get contentServerVersion => '服务器上的版本';

  @override
  String get contentFormatError => '这不是能识别的卡组。检查一下文件或文字。';

  @override
  String get contentOriginHint => '用了别人的材料时填写';

  @override
  String get contentProvenanceHint => '每行一个，以 https:// 开头，最多 8 个';

  @override
  String get contentReportSend => '发送';

  @override
  String get contentReportsEmpty => '没有人报告过问题。';

  @override
  String get contentHistoryEmpty => '还没有以前的版本。';

  @override
  String get mcpHelpEntryHint => '地址和步骤';

  @override
  String get deliveryEmpty => '还没有上传记录。';

  @override
  String get libraryAll => '全部卡片';

  @override
  String get librarySaveError => '收藏还没有同步，联网后会再试。';

  @override
  String get libraryNoMatch => '没有符合的卡片。';

  @override
  String get librarySavedEmpty => '学习时点“收藏”，卡片就会出现在这里。';

  @override
  String get libraryHistoryEmpty => '复习过的卡片会出现在这里。';

  @override
  String get catalogOwn => '你的卡组 · 学习';

  @override
  String get communityFindDecks => '去发现卡组';

  @override
  String get communityHideHint => '不再出现在你的社区里。';

  @override
  String get communityBlockHint => '不再看到这位作者的任何卡组。';

  @override
  String get communityHidden => '已隐藏。可以在「设置」的「隐藏的卡组和作者」里恢复。';

  @override
  String get communityReported => '已举报，会有人查看。';

  @override
  String get suspendCardHint => '可以在「设置」的「已隐藏的卡片」里恢复';

  @override
  String get buryCardHint => '之后会自动回来';

  @override
  String get studyListHint => '关掉开关，这个卡组就不会出现在「全部卡组」里。';

  @override
  String get communityDeck => '卡组';

  @override
  String get communitySwipe => '一张张浏览卡片';

  @override
  String get emailExample => 'name@example.com';

  @override
  String get contentPasteExample => 'apple - 苹果\nbread - 面包';

  @override
  String get contentDeckTitleExample => '例如：厨房单词';

  @override
  String get serverUrlHelp => '不知道地址，可以问管理服务器的人';

  @override
  String get serverUrlInvalid => '地址写得不对，应该像 learn.example.com 这样';

  @override
  String get communityNeedsServer => '登录服务器后，就能看到大家分享的卡组。';

  @override
  String get guestAfterSignIn => '登录后可用';

  @override
  String get communityTurnedOff => '你在设置里关闭了社区。';

  @override
  String get emptyAccountWarning => '你的登录信息会从这台服务器删除。之后可以用同一个邮箱重新注册，得到的是新的空账号。';

  @override
  String get unlinkError => '没有成功。请重试；如果还不行，重新登录后再试。最后一种登录方式不能断开。';

  @override
  String get closeSharedError => '还有其他人在用这个工作区。请先删除工作区，再删除账号。';

  @override
  String get leaveOwnerError => '工作区需要有所有者，所以你不能退出这个工作区，但可以删除它。';

  @override
  String get contentGone => '它已经被删除，可能是在另一台设备上删的。先复制还需要的内容，再返回。';

  @override
  String get studyGuideTitle => '怎么学';

  @override
  String get studyGuideBody => '点一下卡片看答案，再点「记住了」或「没记住」；直接向上滑也算记住。Memoswish 会安排它哪天再出现。';

  @override
  String get studyGuideDone => '知道了';

  @override
  String reviewPaceTitle(int count) {
    return '有 $count 张卡片等着复习';
  }

  @override
  String get reviewPaceBody => '每天学一些就好，从记得比较牢的开始；赶上进度之前先不加新卡。';

  @override
  String get reviewPaceQuestion => '每天复习多少张？';

  @override
  String get reviewPaceAll => '现在全部复习';

  @override
  String get reviewPaceAllHint => '每天不设上限';

  @override
  String newPaceTitle(int count) {
    return '有 $count 张新卡可以学';
  }

  @override
  String get newPaceBody => '每张新卡接下来几天都要复习，每天学一些更容易坚持。';

  @override
  String get newPaceQuestion => '每天学多少张新卡？';

  @override
  String get paceChoose => '选择节奏';

  @override
  String paceADay(int count) {
    return '每天 $count 张';
  }

  @override
  String paceDays(int days) {
    return '大约 $days 天赶上进度';
  }

  @override
  String get studyPortionDone => '今天的复习完成了';

  @override
  String studyPortionLater(int count, int days) {
    return '还有 $count 张等着复习，照这个节奏大约 $days 天';
  }

  @override
  String studyPortionMore(int count) {
    return '再学 $count 张';
  }

  @override
  String get dailyReviewTitle => '每天的复习';

  @override
  String get dailyReviewHelp => '等着复习的卡片更多时，先出现记得比较牢的，赶上进度之前不加新卡。只在这台设备上生效。';

  @override
  String ankiImported(int count) {
    return '导入了 $count 张卡片。';
  }

  @override
  String ankiImportedParts(int count, int decks) {
    return '导入了 $count 张卡片，分成 $decks 个卡组，每个最多 500 张。';
  }

  @override
  String ankiProgressKept(int count) {
    return '其中 $count 张接着 Anki 的进度学。';
  }

  @override
  String ankiSkipped(int count) {
    return '有 $count 张在这里无法显示，没有导入。';
  }

  @override
  String get ankiNoSound => '没有导入录音。';

  @override
  String ankiImportPart(int part, int parts) {
    return '正在导入第 $part 部分，共 $parts 部分…';
  }

  @override
  String get ankiNeedsOlderFormat => '服务器还读不了这个 Anki 文件。请在 Anki 里勾选兼容旧版的选项（Support older Anki versions）重新导出，或者更新服务器。';

  @override
  String get ankiTooMany => '这个 Anki 文件里的卡片太多。请在 Anki 里一次只导出一个卡组。';

  @override
  String get ankiTooNew => '这个文件来自更新版本的 Anki。请在 Anki 里勾选兼容旧版的选项（Support older Anki versions）重新导出。';

  @override
  String get ankiNoCards => '这个 Anki 文件里没有能在这里显示的卡片。';

  @override
  String get contentListTarget => '加到';

  @override
  String get contentAddList => '添加一份清单';

  @override
  String contentListAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '添加了 $count 张卡片。', zero: '没有新的卡片。');
    return '$_temp0';
  }

  @override
  String contentListSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '有 $count 张卡组里已经有了。');
    return '$_temp0';
  }

  @override
  String get contentListOnly => '请选择 .csv、.tsv 或 .txt 文件。Anki 和 .json 文件会导入成新卡组。';

  @override
  String get contentListFileHint => 'CSV、TSV 或文本，最大 4 MB';

  @override
  String get contentDeckSearch => '在这个卡组里查找';

  @override
  String get contentMove => '移到另一个卡组';

  @override
  String contentMoved(String deck) {
    return '已移到「$deck」';
  }

  @override
  String get contentMoveNone => '还没有别的卡组。';

  @override
  String get contentExportSheet => '存成表格';

  @override
  String get contentExportSheetHint => 'CSV 文件，可以用 Excel 打开';

  @override
  String get contentRestore => '用这个版本';

  @override
  String get contentRestored => '已填入以前的内容，保存后生效。';

  @override
  String get contentOpenDeck => '打开所在的卡组';

  @override
  String get closeAccountEach => '每份备份只包含当前打开的工作区，请逐个备份。';

  @override
  String get closeAccountBackup => '先去备份';

  @override
  String get contentExportTooBig => '这个卡组太大，存不进一个卡组文件（最多 500 张卡片、8 MB 图片和声音）。可以存成表格，或在设置的「备份或搬家」里备份。';

  @override
  String get recallRemembered => '记住了';

  @override
  String get recallRememberedAction => '我记住了';

  @override
  String get flipToFront => '翻回正面';

  @override
  String cardOftenForgotten(int count) {
    return '这张卡片你忘过 $count 次。把问题改短一点，或写一个自己的例子，会好记得多。';
  }

  @override
  String get contentStarterOther => '其他语言';

  @override
  String get demoEnd => '演示到这里就结束了';

  @override
  String get demoEndBody => '登录或连接服务器，就能学现成的卡组和自己的卡片，Memoswish 会在合适的日子让每张卡片再出现。';

  @override
  String get demoRestart => '再看一遍';

  @override
  String get communityFollowed => '已关注，有新版本时会显示在「已关注」里。';

  @override
  String get communityUnfollowed => '已取消关注。';

  @override
  String get practiceOpen => '听写和跟读';

  @override
  String get practiceTitle => '听写和跟读';

  @override
  String practiceWords(int count) {
    return '$count 个词';
  }

  @override
  String get practiceDictation => '听写';

  @override
  String get practiceDictationHint => '听一个词，用手写下来';

  @override
  String get practiceSpeaking => '跟读';

  @override
  String get practiceSpeakingHint => '读一个词，看看哪个音不对';

  @override
  String get practiceLanguage => '词的语言';

  @override
  String get practiceLanguageAuto => '按卡片上写的';

  @override
  String get practiceEmptyTitle => '这里没有可以练的词';

  @override
  String get practiceEmpty => '听写和跟读用的是一面写着外语词的卡片。这个卡组如果有这样的卡片，在下面选一下词的语言。';

  @override
  String get practiceNote => '字迹和录音只在这部手机上核对，不保存，也不上传。练习不影响卡片什么时候再出现。';

  @override
  String practiceProgress(int index, int total) {
    return '第 $index 个，共 $total 个';
  }

  @override
  String get practiceNext => '下一个';

  @override
  String get practiceFinish => '看结果';

  @override
  String get practiceCompare => '自己对照一下';

  @override
  String get practiceSkip => '跳过';

  @override
  String get practiceNotYet => '还不对';

  @override
  String get practiceSelfRight => '对了';

  @override
  String practiceSomeRight(int right, int total) {
    return '$total 个词对了 $right 个';
  }

  @override
  String practiceAllRight(int total) {
    return '$total 个词全对';
  }

  @override
  String practiceRepeat(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '把错的 $count 个再练一遍', one: '把错的这个再练一遍');
    return '$_temp0';
  }

  @override
  String practiceMore(int count) {
    return '再来 $count 个词';
  }

  @override
  String get practiceClose => '完成';

  @override
  String get practiceSoundOff => 'App 已静音，听不到词。';

  @override
  String get practiceSoundOn => '打开声音';

  @override
  String practiceNoVoice(String language) {
    return '这部手机不能朗读$language。';
  }

  @override
  String get practiceWriteWord => '手写这个词';

  @override
  String get practiceSayWord => '跟读这个词';

  @override
  String get dictationListen => '听一听，写下来';

  @override
  String get dictationFromMeaning => '看意思，写出这个词';

  @override
  String get dictationCopy => '看清楚，动笔后就盖住';

  @override
  String get dictationReplay => '再听一遍';

  @override
  String get dictationSlow => '慢一点';

  @override
  String get dictationBoard => '白板';

  @override
  String get dictationBoardHint => '写在这里';

  @override
  String get dictationUndo => '撤回上一笔';

  @override
  String get dictationClear => '擦掉重写';

  @override
  String get dictationCheck => '核对';

  @override
  String get dictationReveal => '看答案';

  @override
  String get dictationType => '改用键盘';

  @override
  String get dictationHand => '改用手写';

  @override
  String get dictationTypeLabel => '你写的词';

  @override
  String get dictationRight => '写对了';

  @override
  String get dictationWrong => '再看一眼';

  @override
  String get dictationAnswer => '答案';

  @override
  String dictationRead(String text) {
    return '认出来是「$text」';
  }

  @override
  String get dictationUnread => '没有认出写的是什么。';

  @override
  String get dictationMine => '我写对了';

  @override
  String get dictationAgain => '再写一遍';

  @override
  String get speakingStart => '点一下，开始读';

  @override
  String get speakingStop => '读完了';

  @override
  String get speakingListening => '正在听';

  @override
  String get speakingChecking => '正在核对';

  @override
  String get speakingExample => '示范';

  @override
  String get speakingMine => '我的声音';

  @override
  String get speakingAgain => '再读一遍';

  @override
  String get speakingGood => '每个音都对了';

  @override
  String get speakingClose => '差一点，看标红的地方';

  @override
  String get speakingDifferent => '听起来不像这个词';

  @override
  String get speakingUnheard => '没有听清，靠近一点再读一遍。';

  @override
  String speakingHeard(String sound) {
    return '像 $sound';
  }

  @override
  String get speakingMissing => '没听到';

  @override
  String speakingTone(String expected, String heard) {
    String _temp0 = intl.Intl.selectLogic(expected, {'0': '轻声', 'other': '第 $expected 声'});
    String _temp1 = intl.Intl.selectLogic(heard, {'0': '轻声', 'other': '第 $heard 声'});
    return '要读$_temp0，听起来像$_temp1';
  }

  @override
  String get speakingScope => '只核对读的是哪个音，不评价口音。';

  @override
  String get speakingByEar => '这个词手机还核对不了。听听示范和自己的声音，比一比。';

  @override
  String get speakingByEarAlone => '这个词手机还核对不了，也没有示范。听听自己读的，对照卡片上的读音。';

  @override
  String get speakingDenied => '没有麦克风权限，听不到你读的。';

  @override
  String get speakingAllow => '去设置里打开';

  @override
  String get speakingNoMic => '麦克风现在用不了，可能正被别的应用占用。';
}
