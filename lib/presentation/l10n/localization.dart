import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/edition.dart';
import '../../core/errors.dart';
import 'app_localizations.dart';

/// 已保存语言只接受语言标签；不支持或损坏的值稳定回退到中文。
Locale resolveAppLocale(String saved) {
  if (!RegExp(r'^[a-zA-Z]{2,3}(?:[-_][a-zA-Z0-9]{2,8})*$').hasMatch(saved)) return const Locale('zh');
  return Locale(saved.split(RegExp('[-_]')).first.toLowerCase() == 'en' ? 'en' : 'zh');
}

/// 独立组件宿主沿用中文默认值；正式应用始终安装完整委托。
AppLocalizations stringsOf(BuildContext context) =>
    Localizations.of<AppLocalizations>(context, AppLocalizations) ?? lookupAppLocalizations(const Locale('zh'));

/// 弹窗和提示条在显示期间订阅语言，异步命令只保留结果而不缓存翻译。
class LocalizedText extends StatelessWidget {
  const LocalizedText(this.message, {super.key});
  final String Function(AppLocalizations) message;

  @override
  Widget build(BuildContext context) => Text(message(stringsOf(context)));
}

/// 错误保留机器类型，展示时才按当前界面语言映射。
String localizedError(AppLocalizations s, Object error) => switch (error) {
  CredentialTransportException() => s.remoteHttpsRequired,
  LegacyServerException() => s.legacyServer,
  SessionStorageException() => s.secureUnavailable,
  ReauthenticationException() => s.reauthentication,
  SessionRevocationException() => s.revocationUnconfirmed,
  NetworkException() => s.networkError,
  IncompatibleServerException() => s.incompatibleServer,
  ApiException(isUnauthorized: true) => s.sessionExpired,
  ApiException(isQuotaExceeded: true) => s.quotaExceededNotice,
  ApiException(:final message) => s.serverError(message),
  ProtocolException() => s.protocolError,
  _ => s.genericError,
};

/// 日期和数字只在展示层格式化，标识符与原始内容保持原样。
String localizedNumber(BuildContext context, num value) =>
    NumberFormat.decimalPattern(stringsOf(context).localeName).format(value);
String localizedDateTime(BuildContext context, DateTime value) =>
    DateFormat.yMd(stringsOf(context).localeName).add_Hm().format(value.toLocal());

// 原生和 Flutter 均由同一 ARB 基础名派生商业名称。
extension EditionAppName on AppLocalizations {
  String applicationName(EditionConfiguration edition) => edition.officialCloud ? commercialAppName(appName) : appName;
}
