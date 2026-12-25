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
  String get privacyTitle => '隐私与数据用途';

  @override
  String get privacyPolicy => '隐私政策';

  @override
  String get privacyTerms => '服务条款';

  @override
  String get privacyStartLearning => '开始学习';

  @override
  String get privacyUnavailable => '无法获取当前政策，请联网重试；尚未提交任何隐私选择。';

  @override
  String get privacyLinkFailed => '无法打开政策链接，请检查运营方地址或浏览器后重试。';

  @override
  String get privacyUnsupported => '此服务器未提供隐私设置，请联系运营方查看政策。';

  @override
  String get privacyNoticeChoice => '我已阅读当前隐私告知';

  @override
  String get privacyTermsChoice => '我接受当前服务条款';

  @override
  String get privacyAge => '年龄与地区';

  @override
  String get privacyRegion => '请选择所在地区';

  @override
  String get privacyOtherRegion => '其他或未知地区';

  @override
  String get privacyAdult => '我自述已达到所选地区的成年门槛';

  @override
  String get privacyUnderage => '我未成年';

  @override
  String get privacyUnknownAge => '年龄未知或暂不提供';

  @override
  String get privacyAgeHint => '年龄自述仅用于路由，不代表已完成年龄核验。未知、未成年或不支持的地区不能进入托管学习或外部传输。';

  @override
  String get privacyAgeSave => '保存年龄与地区选择';

  @override
  String get privacyRouteBlocked => '当前选择不能进入托管学习；可使用离线演示，已有账户仍可登录管理隐私、导出或删除数据。';

  @override
  String get registrationPolicyChanged => '政策已更新。请查看当前版本，重新确认后再注册。';

  @override
  String get privacyRegistrationClosed => '此服务器尚未开放自助注册，请联系运营方。';

  @override
  String get privacyTransfer =>
      '外部 AI 可能传输卡片正文、问题和语言；外部语音可能传输待朗读文本。请先查看运营方政策中的接收方、地区及保留说明，再分别选择。用途授权仅适用于本人当前工作区；通知、条款和年龄记录属于账户。';

  @override
  String get privacyWithdrawal =>
      '关闭开关即可撤回。服务器确认后阻止后续准入，已准入的传输可能已开始，无法召回；失效结果不再发布，费用和清理证据可能保留。历史内容与备份按运营方保留和恢复政策处理，不承诺立即清除全部副本。';

  @override
  String get privacySaveFailed => '无法确认当前隐私状态或保存结果。请重新获取服务器状态再选择；冲突或离线不会被视为已授权。';

  @override
  String get privacyOldPurpose => '旧政策授权：请撤回后按当前政策重新选择';

  @override
  String get privacyRefresh => '重新获取政策与状态';

  @override
  String get privacyRights => '管理账户、导出或删除数据';

  @override
  String get privacyDisconnect => '断开连接';

  @override
  String get privacyHeuristic => '这些要点由内置规则整理，未经教师审核，可能有误。';

  @override
  String get privacyHeuristicExternalFallback => '如果服务器之前尝试使用外部 AI 服务，可能已经向该服务发送了数据。';

  @override
  String get startupUnavailable => '启动失败，请检查应用安装和安全存储后重试';

  @override
  String get oldestHistory => '已到达本次保留历史的起点';

  @override
  String get resumeAudio => '继续播放';

  @override
  String get audioInterrupted => '音频已暂停，请点击继续播放';

  @override
  String get appName => 'Memoswish';

  @override
  String get brand => 'Memoswish';

  @override
  String get slogan => '刷着刷着就学会';

  @override
  String get serverUrl => '服务器地址';

  @override
  String get serverUrlHint => '例如 learn.example.com（HTTPS）或 127.0.0.1:8787（HTTP）';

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
  String get switchToRegister => '没有账号？注册新账号';

  @override
  String get switchToLogin => '已有账号？返回登录';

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
  String get pendingFavorites => '本机待同步收藏';

  @override
  String get statsLoadFailed => '学习统计加载失败';

  @override
  String get starredLoadFailed => '收藏加载失败';

  @override
  String get learningStatsTitle => '学习统计与收藏';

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
  String get emptyStarredCards => '双击卡片即可收藏';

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
  String get explainQuestionHint => '输入你的追问（例如：怎么造句？有什么易错点？）';

  @override
  String get explainAsk => '提问';

  @override
  String get explainLoading => '正在生成深度解析…';

  @override
  String get debugHud => '实时调试 HUD';

  @override
  String get server => '服务器';

  @override
  String get deploymentMode => '服务器类型';

  @override
  String get singleUser => '个人服务器（免登录）';

  @override
  String get multiTenant => '多用户服务器';

  @override
  String get account => '账号';

  @override
  String get muteAll => '静音（BGM 与发音）';

  @override
  String get bgmVolume => '背景音乐音量';

  @override
  String get logout => '断开连接 / 退出登录';

  @override
  String get pendingFeedback => '待上报学习行为';

  @override
  String get prefetchHitRate => '预加载命中率';

  @override
  String get languageLabel => '界面语言';

  @override
  String get localeZh => '中文';

  @override
  String get refreshToken => '续期登录';

  @override
  String get tokenRefreshed => '登录已续期';

  @override
  String get quotaExceededNotice => '配额已达上限，请在设置中查看套餐用量或升级';

  @override
  String get lifecycleDone => '已完成';

  @override
  String get lifecyclePending => '已完成，服务器仍在清理文件';

  @override
  String get leaveWorkspace => '离开当前工作区';

  @override
  String get deleteWorkspace => '删除当前工作区';

  @override
  String get closeAccount => '关闭账户';

  @override
  String get workspaceExport => '导出当前工作区材料';

  @override
  String get lifecycleWarning =>
      '离开会移除你在此工作区的学习数据，保留共享材料。删除工作区会删除所有成员共享的材料。关闭账户会删除此服务器全部工作区中的个人数据，并删除下列已确认的独占工作区。本机只清理能够确认归属的数据。';

  @override
  String get explicitCommand => '账户有多个工作区，请分别选择离开工作区、删除工作区或关闭账户。';

  @override
  String get legacyLifecycle => '此服务器使用旧版账户删除规则。请升级服务器后使用独立的工作区和账户操作。';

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
  String get accountTitle => '账户管理';

  @override
  String get identitiesTitle => '已关联身份';

  @override
  String get noIdentities => '尚未关联第三方身份';

  @override
  String linkAction(String name) {
    return '关联 $name';
  }

  @override
  String get unlinkAction => '解除关联';

  @override
  String get recentAuth => '关联和解绑须在交互登录后五分钟内完成。若被拒绝，请退出后重新登录；刷新令牌不能替代重新登录。';

  @override
  String get exportAction => '保存并分享完整账户资料';

  @override
  String get eraseAction => '永久删除账户';

  @override
  String get eraseWarning => '此操作无法撤销。所有者会删除整个工作区及全部成员；其他成员只删除本人账户与学习资料。服务器会撤销凭据，并可能在后台继续清理资产。本机缓存也将清除。';

  @override
  String get eraseConfirm => '我确认永久删除';

  @override
  String get erasePending => '账户已撤销，外部资产清理仍在后台进行';

  @override
  String get eraseDone => '账户已删除';

  @override
  String get accountError => '操作失败，请重试。关联或解绑被拒绝时，请先重新登录；最后一种登录方式不能解绑。';

  @override
  String get exportSaved => '完整资料已保存到应用文档目录，可通过系统分享保存副本';

  @override
  String get workspaceTitle => '选择工作区';

  @override
  String get noWorkspaces => '此账户暂无工作区，可刷新列表或退出后使用其他账户。';

  @override
  String get logoutEverywhere => '退出此服务器的所有 App 会话';

  @override
  String get logoutScope => '包括本账户在此服务器上的 App 会话；API Token 和 MCP 授权保留。';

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
  String get plainSource => '原始内容';

  @override
  String get renderFallback => '内容较长，已按原文显示';

  @override
  String privacyPurpose(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'external_ai': '外部 AI 解析（可选）',
      'external_tts': '外部语音合成（可选）',
      'diagnostics': '诊断数据处理（可选）',
      'research': '研究处理（可选）',
      'other': '未知用途（仅支持撤回）',
    });
    return '$_temp0';
  }

  @override
  String cachedAt(DateTime acquiredAt) {
    final intl.DateFormat acquiredAtDateFormat = intl.DateFormat.yMd(localeName);
    final String acquiredAtString = acquiredAtDateFormat.format(acquiredAt);

    return '缓存采集于 $acquiredAtString';
  }

  @override
  String retainedCards(int count) {
    final intl.NumberFormat countNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '保留 $countString 张卡片', zero: '没有保留卡片');
    return '$_temp0';
  }

  @override
  String hitRate(double rate) {
    final intl.NumberFormat rateNumberFormat = intl.NumberFormat.percentPattern(localeName);
    final String rateString = rateNumberFormat.format(rate);

    return '$rateString';
  }

  @override
  String get networkError => '无法连接服务器，请检查地址与网络';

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
  String get reauthentication => '请重新登录，已验证的离线资料会保留';

  @override
  String get revocationUnconfirmed => '本机已退出，尚未确认服务器撤销；请重新连接后再试';

  @override
  String get localeEn => 'English';

  @override
  String get passwordTitle => '密码与邮箱验证';

  @override
  String get passwordEmail => '登录邮箱';

  @override
  String get passwordCurrent => '当前密码';

  @override
  String get passwordNext => '新密码（至少 8 个字符）';

  @override
  String get passwordCode => '邮件中的一次性验证码';

  @override
  String get passwordVerify => '发送验证邮件';

  @override
  String get passwordResend => '重新发送验证邮件';

  @override
  String get passwordConfirm => '验证邮箱';

  @override
  String get passwordRequestReset => '发送密码重置邮件';

  @override
  String get passwordReset => '重置密码';

  @override
  String get passwordChange => '更改密码并退出所有访问';

  @override
  String get passwordAccepted => '若账户符合条件，邮件将发送至登录邮箱。验证码 30 分钟内有效；重发会替换旧码。未收到时可重试。';

  @override
  String get passwordVerified => '邮箱验证成功，可用于密码恢复。';

  @override
  String get passwordResetDone => '密码已重置，原 App、API 和 OAuth 访问已失效。请返回登录。';

  @override
  String get passwordError => '操作未完成。请检查密码或验证码是否正确、是否过期。若更改密码时连接中断，请用新密码重新登录；不要自动重发。';

  @override
  String get passwordNoPassword => '此账户未启用本地密码。';

  @override
  String get passwordNoMail => '此部署尚未启用邮件恢复。你仍可更改现有密码；恢复请联系本机操作员。';

  @override
  String get passwordUnverified => '登录邮箱尚未验证，不能用于恢复。';

  @override
  String get passwordHint => '旧邮箱不会自动成为恢复凭据。请先用当前密码发送验证邮件，再输入邮件中的验证码。改密或重置后须重新登录，所有 App、API 和 OAuth 访问都会撤销。';

  @override
  String get diagnosticTitle => '发送错误诊断（可选）';

  @override
  String get diagnosticDescription =>
      '默认关闭，与当前工作区账号关联。仅发送构建版本、平台、错误类别和模块分类，不含异常正文、学习内容或原始调用栈。报告 7 天后失效，清理与备份期限见服务器政策；接收方以当前用途政策为准。';

  @override
  String get diagnosticUnavailable => '当前未授权诊断。需先完成本服务器现行告知、条款及成年地区资格记录。';

  @override
  String get diagnosticFailed => '无法核验服务器诊断授权，采集已关闭';

  @override
  String get diagnosticPolicy => '诊断用途版本';

  @override
  String get diagnosticNotice => '查看服务器隐私政策及接收方说明';

  @override
  String get diagnosticWithdraw => '撤回此前的诊断授权';

  @override
  String get diagnosticRetry => '重试授权核验或撤回';

  @override
  String get contentTitle => '我的内容';

  @override
  String get contentUnavailable => '当前连接不支持编辑内容，请升级服务器。演示内容不能保存到工作区。';

  @override
  String get contentCreate => '创建卡组';

  @override
  String get contentStarter => '选择入门卡组';

  @override
  String get contentImport => '导入卡组';

  @override
  String get contentAgent => '通过 AI 助手创建';

  @override
  String get contentAddCard => '添加卡片';

  @override
  String get contentDeckTitle => '卡组名称';

  @override
  String get contentDescription => '说明';

  @override
  String get contentLanguage => '语言';

  @override
  String get contentCreateAction => '创建';

  @override
  String get contentRetry => '重试';

  @override
  String get contentMore => '加载更多';

  @override
  String get contentCheckCurrentDeck => '查看服务器上的卡组';

  @override
  String get contentEditDeck => '编辑卡组信息';

  @override
  String get contentEmpty => '还没有可学的卡片。选择入门卡组、导入内容，或创建第一张卡。';

  @override
  String get contentPrivate => '内容只在当前工作区内使用。把卡片加入学习后，它才会出现在学习流里。';

  @override
  String get contentStudy => '开始学习';

  @override
  String get contentInstall => '加入并学习';

  @override
  String get contentImportHint =>
      '可选表格导出的 CSV 或文本、Anki 的 .apkg 文件，或 .json 卡组文件。清单最大 4 MiB，.apkg 最大 10 MiB，.json 最大 12 MiB。重试不会重复导入。';

  @override
  String get contentImportDraft => '导入为草稿';

  @override
  String get contentImportPublish => '导入并加入学习';

  @override
  String get contentImportedCardsError => '卡组已导入，但卡片加载失败。';

  @override
  String contentAgentHint(String brand) {
    return '在已连接 $brand 的 AI 助手（MCP）中按以下步骤操作。这里不会替你连接助手，步骤中也没有任何密码或密钥。';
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
  String get contentPublished => '学习中';

  @override
  String get contentUnknown => '未知来源';

  @override
  String get contentSaveDraft => '保存草稿';

  @override
  String get contentSavePublish => '保存并加入学习';

  @override
  String get contentWithdraw => '移出学习';

  @override
  String get contentSaved => '已保存';

  @override
  String get contentConflict => '这张卡片在别处被改过，你的输入仍然保留。请比较服务器上的版本，然后重新载入，或把你的修改用到新版本上。';

  @override
  String get contentReload => '载入服务器版本';

  @override
  String get contentReapply => '把我的修改用到此版本';

  @override
  String get contentRich => '此卡包含复杂内容：这里只编辑标题，原始内容块会完整保留。';

  @override
  String get contentOrigin => '来源与署名';

  @override
  String get contentClaims => '来源、权利和引用由作者填写，未经核实。AI 生成的内容不代表已获得使用许可。';

  @override
  String get contentProvenance => '来源链接（HTTPS，每行一个，最多 8 个）';

  @override
  String get contentAttribution => '署名';

  @override
  String get contentRights => '使用权利说明';

  @override
  String get contentReport => '报告内容问题';

  @override
  String get contentReportText => '问题说明（最多 2048 UTF-8 字节）';

  @override
  String get contentReportSent => '问题报告已保存，对应你看到的版本。';

  @override
  String get contentReports => '查看问题报告';

  @override
  String get contentHistory => '查看修改记录';

  @override
  String get contentEvidenceMissing => '没有保存这个历史版本的来源信息';

  @override
  String get contentCorrected => '已在此版本修正';

  @override
  String get contentCorrect => '编辑并纠正此报告';

  @override
  String get contentCorrecting => '保存后会同时解决此报告';

  @override
  String get contentError => '操作没有完成。请检查网络、权限或输入后重试，服务器上的内容不会被自动覆盖。';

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
  String get accessTitle => '访问管理';

  @override
  String get accessHint => '查看此账户的登录会话、API 令牌与 Agent 授权。撤销只影响所选访问。';

  @override
  String get accessSessions => '登录会话';

  @override
  String get accessTokens => 'API 令牌';

  @override
  String get accessGrants => 'Agent 授权';

  @override
  String get accessActive => '有效';

  @override
  String get accessRevoked => '已撤销';

  @override
  String get accessExpired => '已过期';

  @override
  String get accessInactive => '已失效';

  @override
  String get accessUnknown => '未知状态';

  @override
  String get accessCurrent => '当前会话';

  @override
  String get accessEmpty => '此类别暂无访问记录';

  @override
  String get accessRevoke => '撤销访问';

  @override
  String get accessConfirm => '撤销所选访问？';

  @override
  String get accessConfirmHint => '此访问将无法继续使用或刷新。撤销当前会话会退出登录。';

  @override
  String get accessError => '加载或撤销失败，请刷新列表确认当前状态。';

  @override
  String get accessChanged => '会话已变更，请返回账户页面重新打开。';

  @override
  String get accessNext => '下一页';

  @override
  String get accessRefresh => '刷新列表';

  @override
  String accessExpiry(String date) {
    return '到期：$date';
  }

  @override
  String accessAuthTime(String date) {
    return '登录：$date';
  }

  @override
  String accessTenant(String tenant) {
    return '工作区：$tenant';
  }

  @override
  String get accessScopesLimited => '部分申请的权限已不再由当前角色授予。';

  @override
  String accessScopes(String scopes) {
    return '权限：$scopes';
  }

  @override
  String get libraryTitle => '资料库';

  @override
  String get reviewHistory => '复习历史';

  @override
  String get deliveryHistory => '同步记录';

  @override
  String get librarySearch => '搜索标题、标签与正文';

  @override
  String get libraryUnsupported => '此服务器尚不支持资料库，学习反馈仍可同步。';

  @override
  String get librarySyncError => '无法完成同步。已保存的待办会保留；冲突需要重新核对收藏状态。';

  @override
  String get libraryEmpty => '暂无记录';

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
  String get learningControls => '学习安排';

  @override
  String get retentionLabel => '目标记忆率';

  @override
  String get retentionHelp => '复习时希望还记得的卡片比例。调高会更常复习，调低则间隔更长；只影响之后的安排，不改动已有记录。';

  @override
  String get controlsUnavailable => '暂时无法调整学习安排，修改没有保存。请联网后重试。';

  @override
  String get controlsUnsaved => '没有收到保存结果。请重新加载，查看当前设置。';

  @override
  String get controlsSaved => '已保存，从接下来的卡片开始生效';

  @override
  String get controlsSaving => '正在保存，请稍候';

  @override
  String get controlsReload => '重新加载';

  @override
  String get controlsSave => '保存目标记忆率';

  @override
  String get controlsDefault => '使用服务器默认值';

  @override
  String get hiddenCards => '已隐藏的卡片';

  @override
  String get hiddenEmpty => '没有隐藏的卡片';

  @override
  String get suspendCard => '一直隐藏，直到我恢复';

  @override
  String get buryCard => '隐藏 24 小时';

  @override
  String get resumeCard => '恢复学习';

  @override
  String get hiddenSuspended => '已隐藏，需手动恢复';

  @override
  String get hiddenBuried => '24 小时后自动恢复';

  @override
  String get hiddenMore => '加载更多隐藏卡片';

  @override
  String get hideChoice => '隐藏这张卡片';

  @override
  String get controlsCancel => '取消';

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
  String get backgroundDefault => '主题默认';

  @override
  String get backgroundRose => '玫瑰渐变';

  @override
  String get backgroundOcean => '海洋渐变';

  @override
  String get backgroundForest => '森林绿';

  @override
  String get backgroundImage => '本机图片';

  @override
  String get backgroundPick => '选择图片';

  @override
  String get backgroundLocalOnly => '图片仅保存在此设备。重置背景、退出登录或切换身份时会删除。';

  @override
  String get backgroundDim => '额外遮罩';

  @override
  String get backgroundBlur => '模糊';

  @override
  String backgroundBlurValue(int value) {
    return '模糊程度 $value';
  }

  @override
  String get backgroundReset => '重置背景';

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
  String get disconnectToSwitch => '断开连接并更换服务器';

  @override
  String get mcpHelpTitle => 'AI 助手（MCP）';

  @override
  String get mcpEndpoint => 'MCP 服务地址';

  @override
  String get mcpClientHelp =>
      '如果 Claude 云端可以访问此服务器，可在 Claude Desktop 中用此地址添加自定义连接器，或使用下方的 Claude Code 命令。其他客户端选择 Streamable HTTP 和 OAuth。如需客户端 ID，请使用服务管理员预先注册的 ID。';

  @override
  String get mcpWorkspaceId => '当前工作区 ID';

  @override
  String get mcpConsentHint => '在浏览器中用自己的账户密码登录，将下方工作区 ID 粘贴到登录表单。核对工作区和权限后再授权。之后在 App 中切换工作区，不会改变助手的授权范围。';

  @override
  String get mcpUnconfirmed => '此服务器未声明支持选择 MCP 工作区。请向管理员确认是否启用了 MCP OAuth。旧版服务器会使用默认工作区，请在授权前核对。';

  @override
  String get mcpClaude => 'Claude Code（Claude 账户连接器）';

  @override
  String get mcpCli => 'Codex CLI（终端）';

  @override
  String get communitySavePseudonym => '保存公开笔名';

  @override
  String get mcpCommunityPublishHelp =>
      '如需让助手提议发布社区卡组，请在授权时明确授予 community:publish，并在社区发布页保存笔名。每个提案都须由你在 App 待审列表或浏览器确认链接中预览并批准。';

  @override
  String get mcpGrantHelp => '打开「Agent 授权」查看已连接的客户端，可逐项撤销授权。';

  @override
  String get mcpNoInventory => '当前会话无法在 App 内管理助手授权。可使用客户端提供的 OAuth 撤销功能，或联系服务管理员。';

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
  String get communityOwn => '隐藏社区';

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
  String get communityReport => '举报此版本';

  @override
  String get communityReason => '举报原因';

  @override
  String get communityDone => '已保存';

  @override
  String get communityUnavailable => '此服务器暂未提供该功能。';

  @override
  String get communityEmpty => '这里暂时没有公开卡片。';

  @override
  String get communityAgent => '连接 MCP Agent';

  @override
  String get communityCopy => '复制链接';

  @override
  String get communityLinkCopied => '链接已复制';

  @override
  String get communityPublish => '公开发布卡组';

  @override
  String get communityName => '公开笔名';

  @override
  String get communityRights => '我有权以 CC BY-SA 4.0 分享此版本，并允许本站存储、展示和分发。';

  @override
  String get communityCredits => '贡献者与署名';

  @override
  String get communitySources => '来源（每行一项）';

  @override
  String get communityChanges => '修改说明';

  @override
  String get communityStage => '预览将要发布的内容';

  @override
  String get communityApprove => '同意并发布此版本';

  @override
  String get communityPending => '待我批准';

  @override
  String get communityOmitted => '已从公开版中省略';

  @override
  String get communityLanguage => '语言';

  @override
  String get communityMore => '加载更多';

  @override
  String get communityPreview => '预览卡组';

  @override
  String get communityAudience => '本实例公开';

  @override
  String get communityDestination => '选择可写工作区。该工作区的成员可以看到副本。';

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
  String get communityOwnHint => '不再显示社区卡组和卡片。已加入的卡组仍在学习中。';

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
  String get communityFollowingEmpty => '你还没有关注任何社区卡组。';

  @override
  String get communityDeckUnavailable => '这个卡组已无法在社区查看。';

  @override
  String get communityNoSource => '此卡组没有正在学习的卡片，暂时不能公开发布。';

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
  String get navigationMenu => '导航菜单';

  @override
  String get navStudy => '学习';

  @override
  String get navProfile => '我的';

  @override
  String get navUnavailable => '当前连接无法浏览社区。';

  @override
  String get settingsAccount => '账户';

  @override
  String get cardTextSize => '学习卡片字号';

  @override
  String get cardTextSmaller => '较小';

  @override
  String get cardTextStandard => '标准';

  @override
  String get cardTextLarger => '较大';

  @override
  String get settingsLearning => '学习偏好';

  @override
  String get settingsAppearance => '外观';

  @override
  String get settingsAbout => '关于';

  @override
  String get closeDeckPicker => '关闭卡组选择';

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
  String get cardBackContext => '卡片背面';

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
  String get profileLibraryHint => '复习记录与收藏';

  @override
  String get profileContentHint => '创建和编辑卡组';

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
    return '已更新 $updated 张，新增 $added 张，归档 $archived 张，保留本地版本 $keptLocal 张。';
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
  String get previewStartLearning => '开始学习';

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
  String get communityDiffTitle => '卡片变更';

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
    return '归档 $count 张';
  }

  @override
  String communityDiffKeptCount(int count) {
    return '保留本地 $count 张';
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
  String get communityDiffArchived => '归档 · 从学习流移除，保留复习历史';

  @override
  String get communityDiffKept => '保留本地 · 保留你的更改和复习历史';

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
  String get listenMode => '听读模式';

  @override
  String get listenModeDescription => '卡片停稳时朗读正面词句，翻面后朗读第一条例句。';

  @override
  String get pronunciationRate => '朗读语速';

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
  String get pronunciationRecipient => '服务端发音会向 ElevenLabs 发送所选词句的文字和语言。';

  @override
  String get pronunciationSettings => '文字转语音设置';

  @override
  String get pronunciationUnavailable => '暂时无法朗读。';

  @override
  String get byoAiTitle => 'AI 助手';

  @override
  String get byoAiEnable => '使用我自己的 AI 服务';

  @override
  String get byoAiSettingsHint => '手机直接连接你配置的 OpenAI 兼容服务。更改后请保存。';

  @override
  String get byoAiBase => 'API 基础网址';

  @override
  String get byoAiKey => 'API 密钥';

  @override
  String get byoAiKeySaved => '已保存，留空继续使用';

  @override
  String get byoAiModel => '模型 ID';

  @override
  String get byoAiDailyCap => '每日请求上限';

  @override
  String get byoAiCapHint => '1–200 次，按 UTC 日期重置。获取模型和测试也计入。';

  @override
  String get byoAiFetchModels => '获取模型列表';

  @override
  String get byoAiTest => '测试连接';

  @override
  String get byoAiSave => '保存设置';

  @override
  String get byoAiWithdraw => '撤回同意';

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
  String get byoAiInvalid => '请检查网址、密钥、模型 ID 和每日上限。网址须使用 HTTPS，本机和受支持的局域网 IP 可使用 HTTP。';

  @override
  String get byoAiLimitReached => '今天的 AI 请求已达上限。';

  @override
  String get byoAiUnavailable => '暂时无法从自带 AI 服务获取结果。';

  @override
  String get byoAiModelsUnavailable => '无法获取模型列表。可以手动输入模型 ID，再测试连接。';

  @override
  String get byoAiConnected => '连接测试成功。';

  @override
  String get byoAiSaved => 'AI 设置已保存。';

  @override
  String get byoAiWithdrawn => '已撤回同意并关闭自带 AI。';

  @override
  String get byoAiDeleted => '已删除密钥、设置和同意记录。';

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
  String get workspaceAccountSection => '账户';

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
  String get registerClosed => '此服务器当前不接受新账户注册。已有账户仍可登录。';

  @override
  String get authServiceUnavailable => '服务器繁忙或暂时不可用，请稍后重试。';

  @override
  String get communityHiddenBlocked => '已隐藏的卡组和已屏蔽的作者';

  @override
  String get communityHiddenDecks => '已隐藏的卡组';

  @override
  String get communityHiddenDecksEmpty => '你还没有隐藏社区卡组。';

  @override
  String get communityUnhide => '重新显示';

  @override
  String get communityBlockedAuthors => '已屏蔽的作者';

  @override
  String get communityBlockedAuthorsEmpty => '你还没有屏蔽作者。';

  @override
  String get communityUnblock => '取消屏蔽';

  @override
  String get communityLoadMore => '加载更多';

  @override
  String get communityDiscardProposal => '放弃';

  @override
  String get communityProposalDiscarded => '已放弃此提案。';

  @override
  String get communityUnpublish => '撤回发布';

  @override
  String get communityUnpublishConfirm => '要从社区目录撤下此卡组吗？新的学习者将无法找到或加入它。';

  @override
  String get communityUnpublished => '卡组已撤回发布。';

  @override
  String get communityOwnerReports => '我发布的卡片收到的报告';

  @override
  String get communityOwnerReportsEmpty => '你发布的卡片暂无待处理报告。';

  @override
  String communityReportedCard(int position, int version) {
    return '第 $position 张卡 · 版本 $version';
  }

  @override
  String get contentDeleteCard => '删除卡片';

  @override
  String get contentDeleteCardConfirm => '要永久删除这张卡片吗？此操作无法撤销。';

  @override
  String get contentCardDeleted => '卡片已删除。';

  @override
  String get usageTitle => '本月用量';

  @override
  String usagePeriod(String period) {
    return '统计周期：$period';
  }

  @override
  String get usageTtsChars => '语音合成字符';

  @override
  String get usageMcpCalls => '智能体（MCP）调用';

  @override
  String get usageCardWrites => '卡片写入';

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
  String get usageUnavailable => '暂时无法读取用量。';

  @override
  String get contentChooseFile => '选择文件';

  @override
  String get contentFileChosen => '可以导入了，请在下方选择导入为草稿，或直接加入学习。';

  @override
  String get contentClearFile => '移除文件，改为粘贴';

  @override
  String contentFileTooLarge(int megabytes) {
    return '文件超过 $megabytes MiB，无法导入。';
  }

  @override
  String get contentFileUnsupported => '请选择 .csv、.tsv、.txt、.apkg 或 .json 文件。';

  @override
  String get contentFileUnreadable => '无法读取该文件，请重新选择。';

  @override
  String get contentExportFile => '导出为文件';

  @override
  String get contentExported => '卡组文件已准备好分享';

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
  String get dailyNewHelp => '只限制第一次出现的卡片。到期复习不受影响，每天零点按本机时区重新计数。';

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
  String get contentSaveDeck => '保存';

  @override
  String get contentDeleteDeck => '删除卡组';

  @override
  String contentDeleteDeckConfirm(String title) {
    return '要永久删除“$title”和其中的全部卡片吗？这些卡片的复习进度也会删除，此操作无法撤销。';
  }

  @override
  String get contentDeckDeleted => '卡组已删除。';

  @override
  String get contentPaste => '粘贴词表';

  @override
  String get contentPasteHint => '每行一张卡片：正面和背面之间用 Tab、“ :: ”、“ — ”或“ - ”隔开。也可以用“Q:”和“A:”分两行写。';

  @override
  String get contentPasteField => '词表';

  @override
  String contentPasteFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '识别到 $count 张卡片', zero: '还没有识别到卡片');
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
  String get studyListEmpty => '还没有可学的卡片。去社区挑一个喜欢的卡组加入，或创建自己的卡片。';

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
    return '下次复习：$when';
  }

  @override
  String get studyNextDueTomorrow => '下次复习：明天';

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
  String studyLeft(int count) {
    return '剩 $count 张';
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
  String get catalogSelect => '选择多个卡组';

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
  String get backupHint => '留一份备份，或把全部内容搬到另一个服务器';

  @override
  String get backupIntro => '备份是一个文件，包含你的全部卡组、图片、声音，以及每张卡片记得有多牢。可以妥善保存，也可以在另一个服务器上恢复，例如你自己运行的服务器。';

  @override
  String get backupNoProgress => '这个服务器版本较旧，备份只包含卡片，不包含学习进度。';

  @override
  String get backupSave => '保存备份';

  @override
  String get backupRestore => '恢复备份';

  @override
  String get backupStays => '连续天数、每日记录和你分享的卡组留在这个账户里。这个账户不会被更改或删除。';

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
  String get contentImportJson => '粘贴 JSON 卡组';

  @override
  String get contentLanguageCode => '语言代码，例如 en-US';

  @override
  String get contentTwoWay => '双向学习';

  @override
  String get contentTwoWayHint => '再加一张先显示背面的卡片。';

  @override
  String get contentSaveAnother => '保存并继续添加';

  @override
  String get contentSavedNext => '已保存，继续写下一张。';

  @override
  String contentPasteSplit(int decks, int count) {
    return '会分成 $decks 个卡组，每个最多 $count 张。';
  }
}
