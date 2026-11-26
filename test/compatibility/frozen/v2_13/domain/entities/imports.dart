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

/// 媒体内容保持为规范编码字符串，由服务器在导入边界校验。
class PortableMedia {
  const PortableMedia({
    required this.id,
    required this.mime,
    required this.bytes,
    required this.sha256,
    required this.dataBase64,
  });
  factory PortableMedia.fromJson(JsonMap json) => PortableMedia(
    id: json.reqString('id'),
    mime: json.reqString('mime'),
    bytes: json.reqInt('bytes'),
    sha256: json.reqString('sha256'),
    dataBase64: json.reqString('data_base64'),
  );
  final String id;
  final String mime;
  final int bytes;
  final String sha256;
  final String dataBase64;
  JsonMap toJson() => {'id': id, 'mime': mime, 'bytes': bytes, 'sha256': sha256, 'data_base64': dataBase64};
}

class PortableDeckPack {
  const PortableDeckPack({required this.version, required this.content, required this.media});
  factory PortableDeckPack.fromJson(JsonMap json) => PortableDeckPack(
    version: json.reqString('version'),
    content: json.reqObject('content', DeckPack.fromJson),
    media: json.objectList('media', PortableMedia.fromJson),
  );
  final String version;
  final DeckPack content;
  final List<PortableMedia> media;
  JsonMap toJson() => {'version': version, 'content': content.toJson(), 'media': media.map((m) => m.toJson()).toList()};
}

class PortableImportRequest {
  const PortableImportRequest({required this.pack, this.requestId});
  factory PortableImportRequest.fromJson(JsonMap json) => PortableImportRequest(
    pack: json.reqObject('pack', PortableDeckPack.fromJson),
    requestId: json.optString('request_id'),
  );
  final PortableDeckPack pack;
  final String? requestId;
  JsonMap toJson() {
    final map = <String, dynamic>{'pack': pack.toJson()};
    putIfNotNull(map, 'request_id', requestId);
    return map;
  }
}
