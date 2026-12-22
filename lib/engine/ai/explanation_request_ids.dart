/// 服务端解释按 tenant/user/request_id 绑定一次自动尝试，匹配重放不再计费。
library;

import 'package:uuid/uuid.dart';

import 'study_ai.dart';

/// 新提问使用新 ID；对同一卡片版本、语言、动作和问题的重试复用上一次 ID，
/// 让超时或断连后的重试取回原结果，而不是发起第二次付费请求。
class ExplanationRequestIds {
  ExplanationRequestIds({String Function()? generate}) : _generate = generate ?? const Uuid().v4;

  final String Function() _generate;
  ({Object key, String id})? _last;

  String next(StudyAiRequest request, {required bool retry}) {
    final key = (request.card.id, request.card.revision, request.locale, request.action, request.input);
    final last = _last;
    if (retry && last != null && last.key == key) return last.id;
    final id = _generate();
    _last = (key: key, id: id);
    return id;
  }
}
