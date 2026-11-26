/// 导入请求镜像；App 与服务端通过 JSON 耦合。
library;

import '../../core/json.dart';
import 'card.dart';

class DeckImportRequest {
  const DeckImportRequest({required this.pack, this.autoTts, this.requestId});
  factory DeckImportRequest.fromJson(JsonMap json) => DeckImportRequest(
    pack: json.reqObject('pack', DeckPack.fromJson),
    autoTts: json['auto_tts'] as bool?,
    requestId: json.optString('request_id'),
  );
  final DeckPack pack;
  final bool? autoTts;
  final String? requestId;
  JsonMap toJson() {
    final map = <String, dynamic>{'pack': pack.toJson()};
    putIfNotNull(map, 'auto_tts', autoTts);
    putIfNotNull(map, 'request_id', requestId);
    return map;
  }
}

class ApkgImportRequest {
  const ApkgImportRequest({required this.apkgBase64, this.title, this.language, this.requestId});
  factory ApkgImportRequest.fromJson(JsonMap json) => ApkgImportRequest(
    apkgBase64: json.reqString('apkg_base64'),
    title: json.optString('title'),
    language: json.optString('language'),
    requestId: json.optString('request_id'),
  );
  final String apkgBase64;
  final String? title;
  final String? language;
  final String? requestId;
  JsonMap toJson() {
    final map = <String, dynamic>{'apkg_base64': apkgBase64};
    putIfNotNull(map, 'title', title);
    putIfNotNull(map, 'language', language);
    putIfNotNull(map, 'request_id', requestId);
    return map;
  }
}
