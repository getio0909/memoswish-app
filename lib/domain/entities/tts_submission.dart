/// S17 最小持久回执；不从当前卡片推导原始操作结果。
library;

import '../../core/json.dart';

enum TtsDisposition {
  attached('attached'),
  conflict('conflict'),
  notFound('not_found'),
  requesterRevoked('requester_revoked'),
  failed('failed'),
  unknown('unknown');

  const TtsDisposition(this.wire);
  final String wire;
  static TtsDisposition fromWire(String wire) => values.firstWhere((v) => v.wire == wire, orElse: () => unknown);
}

enum TtsReceiptErrorCode {
  storageQuotaExceeded('storage_quota_exceeded'),
  unknown('unknown');

  const TtsReceiptErrorCode(this.wire);
  final String wire;
  static TtsReceiptErrorCode fromWire(String wire) => values.firstWhere((v) => v.wire == wire, orElse: () => unknown);
}

class TtsAttachmentReceipt {
  const TtsAttachmentReceipt({
    required this.itemId,
    required this.cardId,
    required this.expectedRevision,
    required this.disposition,
    this.resultingRevision,
    this.assetId,
    this.errorCode,
  });
  final String itemId;
  final String cardId;
  final int expectedRevision;
  final TtsDisposition disposition;
  final int? resultingRevision;
  final String? assetId;
  final TtsReceiptErrorCode? errorCode;
  factory TtsAttachmentReceipt.fromJson(JsonMap j) => TtsAttachmentReceipt(
    itemId: j.reqString('item_id'),
    cardId: j.reqString('card_id'),
    expectedRevision: j.reqInt('expected_revision'),
    disposition: TtsDisposition.fromWire(j.reqString('disposition')),
    resultingRevision: j['resulting_revision'] == null ? null : j.reqInt('resulting_revision'),
    assetId: j.optString('asset_id'),
    errorCode: j['error_code'] == null ? null : TtsReceiptErrorCode.fromWire(j.reqString('error_code')),
  );
  JsonMap toJson() {
    final json = <String, dynamic>{
      'item_id': itemId,
      'card_id': cardId,
      'expected_revision': expectedRevision,
      'disposition': disposition.wire,
    };
    putIfNotNull(json, 'resulting_revision', resultingRevision);
    putIfNotNull(json, 'asset_id', assetId);
    putIfNotNull(json, 'error_code', errorCode?.wire);
    return json;
  }
}

class TtsSubmissionItem {
  const TtsSubmissionItem({required this.itemId, required this.cardId, required this.expectedRevision, this.receipt});
  final String itemId;
  final String cardId;
  final int expectedRevision;
  final TtsAttachmentReceipt? receipt;
  factory TtsSubmissionItem.fromJson(JsonMap j) => TtsSubmissionItem(
    itemId: j.reqString('item_id'),
    cardId: j.reqString('card_id'),
    expectedRevision: j.reqInt('expected_revision'),
    receipt: j.optObject('receipt', TtsAttachmentReceipt.fromJson),
  );
  JsonMap toJson() {
    final json = <String, dynamic>{'item_id': itemId, 'card_id': cardId, 'expected_revision': expectedRevision};
    putIfNotNull(json, 'receipt', receipt?.toJson());
    return json;
  }
}

class TtsSubmission {
  const TtsSubmission({required this.requestId, required this.complete, required this.items});
  final String requestId;
  final bool complete;
  final List<TtsSubmissionItem> items;
  factory TtsSubmission.fromJson(JsonMap j) => TtsSubmission(
    requestId: j.reqString('request_id'),
    complete: j.reqBool('complete'),
    items: asJsonList(
      j['items'],
      'items',
    ).map((value) => TtsSubmissionItem.fromJson(asJsonMap(value, 'items'))).toList(growable: false),
  );
  JsonMap toJson() => {'request_id': requestId, 'complete': complete, 'items': items.map((i) => i.toJson()).toList()};
}
