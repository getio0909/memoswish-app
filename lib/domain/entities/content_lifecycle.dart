/// 私有内容生命周期协议镜像；未知发布状态按不可学习处理。
library;

import '../../core/json.dart';
import 'card.dart';
import 'imports.dart';

class ContentProvenance {
  const ContentProvenance({
    this.method = '',
    this.sources = const [],
    this.attribution = '',
    this.rights = '',
    this.sourceId,
    this.sourceIdIsDigest = false,
    this.sourceRevision,
    this.providerClaim,
    this.sourceGenerationClaim,
    this.sourcePublicationClaim,
  });
  factory ContentProvenance.fromJson(JsonMap j) => ContentProvenance(
    method: j.optString('method') ?? '',
    sources: j.stringList('sources'),
    attribution: j.optString('attribution') ?? '',
    rights: j.optString('rights') ?? '',
    sourceId: j.optString('source_id'),
    sourceIdIsDigest: j['source_id_is_digest'] as bool? ?? false,
    sourceRevision: j['source_revision'] as int?,
    providerClaim: j.optString('provider_claim'),
    sourceGenerationClaim: j.optString('source_generation_claim'),
    sourcePublicationClaim: j.optString('source_publication_claim'),
  );
  final String method, attribution, rights;
  final List<String> sources;
  final String? sourceId, providerClaim, sourceGenerationClaim, sourcePublicationClaim;
  final int? sourceRevision;
  final bool sourceIdIsDigest;
  JsonMap toJson() {
    final m = <String, dynamic>{'method': method, 'sources': sources, 'attribution': attribution, 'rights': rights};
    putIfNotNull(m, 'source_id', sourceId);
    if (sourceIdIsDigest) m['source_id_is_digest'] = true;
    putIfNotNull(m, 'source_revision', sourceRevision);
    putIfNotNull(m, 'provider_claim', providerClaim);
    putIfNotNull(m, 'source_generation_claim', sourceGenerationClaim);
    putIfNotNull(m, 'source_publication_claim', sourcePublicationClaim);
    return m;
  }
}

class ContentMetadata {
  const ContentMetadata({
    required this.publication,
    this.provenance = const ContentProvenance(),
    this.observedGeneration,
  });
  factory ContentMetadata.fromJson(JsonMap j) => ContentMetadata(
    publication: j.reqString('publication'),
    observedGeneration: j.optString('observed_generation'),
    provenance: j.optObject('provenance', ContentProvenance.fromJson) ?? const ContentProvenance(),
  );
  final String publication;
  final String? observedGeneration;
  final ContentProvenance provenance;
  JsonMap toJson() {
    final m = <String, dynamic>{'publication': publication, 'provenance': provenance.toJson()};
    putIfNotNull(m, 'observed_generation', observedGeneration);
    return m;
  }
}

class CardSave {
  const CardSave({required this.card, this.publish = false, this.provenance, this.reportId});
  factory CardSave.fromJson(JsonMap j) => CardSave(
    card: j.reqObject('card', CardDraft.fromJson),
    publish: j.boolOr('publish', false),
    provenance: j.optObject('provenance', ContentProvenance.fromJson),
    reportId: j.optString('report_id'),
  );
  final CardDraft card;
  final bool publish;
  final ContentProvenance? provenance;
  final String? reportId;
  JsonMap toJson() {
    final m = <String, dynamic>{'card': card.toJson(), 'publish': publish};
    putIfNotNull(m, 'provenance', provenance?.toJson());
    putIfNotNull(m, 'report_id', reportId);
    return m;
  }
}

class PublicationCommand {
  const PublicationCommand({required this.expectedRevision, required this.publish});
  factory PublicationCommand.fromJson(JsonMap j) =>
      PublicationCommand(expectedRevision: j.reqInt('expected_revision'), publish: j.reqBool('publish'));
  final int expectedRevision;
  final bool publish;
  JsonMap toJson() => {'expected_revision': expectedRevision, 'publish': publish};
}

class DeckEdit {
  const DeckEdit({
    required this.expectedRevision,
    required this.title,
    required this.description,
    required this.language,
  });
  factory DeckEdit.fromJson(JsonMap j) => DeckEdit(
    expectedRevision: j.reqInt('expected_revision'),
    title: j.reqString('title'),
    description: j.reqString('description'),
    language: j.reqString('language'),
  );
  final int expectedRevision;
  final String title, description, language;
  JsonMap toJson() => {
    'expected_revision': expectedRevision,
    'title': title,
    'description': description,
    'language': language,
  };
}

class ReportCreate {
  const ReportCreate({required this.observedRevision, required this.text, this.sources = const []});
  factory ReportCreate.fromJson(JsonMap j) => ReportCreate(
    observedRevision: j.reqInt('observed_revision'),
    text: j.reqString('text'),
    sources: j.stringList('sources'),
  );
  final int observedRevision;
  final String text;
  final List<String> sources;
  JsonMap toJson() => {'observed_revision': observedRevision, 'text': text, 'sources': sources};
}

class ContentReport {
  const ContentReport({
    required this.id,
    required this.cardId,
    required this.userId,
    required this.observedRevision,
    required this.evidenceAvailable,
    required this.text,
    required this.sources,
    required this.createdAt,
    this.correctedRevision,
  });
  factory ContentReport.fromJson(JsonMap j) => ContentReport(
    id: j.reqString('id'),
    cardId: j.reqString('card_id'),
    userId: j.reqString('user_id'),
    observedRevision: j.reqInt('observed_revision'),
    evidenceAvailable: j.reqBool('evidence_available'),
    text: j.reqString('text'),
    sources: j.stringList('sources'),
    createdAt: j.reqDateTime('created_at'),
    correctedRevision: j['corrected_revision'] as int?,
  );
  final String id, cardId, userId, text;
  final int observedRevision;
  final bool evidenceAvailable;
  final List<String> sources;
  final DateTime createdAt;
  final int? correctedRevision;
  JsonMap toJson() {
    final m = <String, dynamic>{
      'id': id,
      'card_id': cardId,
      'user_id': userId,
      'observed_revision': observedRevision,
      'evidence_available': evidenceAvailable,
      'text': text,
      'sources': sources,
      'created_at': formatRfc3339(createdAt),
    };
    putIfNotNull(m, 'corrected_revision', correctedRevision);
    return m;
  }
}

class CardRevision {
  const CardRevision({required this.revision, required this.card});
  factory CardRevision.fromJson(JsonMap j) =>
      CardRevision(revision: j.reqInt('revision'), card: j.reqObject('card', LearnCard.fromJson));
  final int revision;
  final LearnCard card;
  JsonMap toJson() => {'revision': revision, 'card': card.toJson()};
}

class StarterDeck {
  const StarterDeck({
    required this.id,
    required this.title,
    required this.description,
    required this.attribution,
    required this.rights,
    this.explainedIn,
    this.cardCount,
  });
  factory StarterDeck.fromJson(JsonMap j) => StarterDeck(
    id: j.reqString('id'),
    title: j.reqString('title'),
    description: j.reqString('description'),
    attribution: j.reqString('attribution'),
    rights: j.reqString('rights'),
    explainedIn: j.optString('explained_in'),
    cardCount: j['card_count'] == null ? null : j.reqInt('card_count'),
  );
  final String id, title, description, attribution, rights;

  /// 释义所用的语言；旧服务端不提供。
  final String? explainedIn;
  final int? cardCount;
  JsonMap toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'attribution': attribution,
    'rights': rights,
    'explained_in': ?explainedIn,
    'card_count': ?cardCount,
  };
}

/// 要添加的一张新卡片，语言跟随卡组。
class NewCard {
  const NewCard({required this.front, required this.back, this.tags = const []});
  factory NewCard.fromJson(JsonMap j) => NewCard(
    front: j.reqObject('front', CardFace.fromJson),
    back: j.reqObject('back', CardFace.fromJson),
    tags: j.stringList('tags'),
  );
  final CardFace front, back;
  final List<String> tags;
  JsonMap toJson() => {'front': front.toJson(), 'back': back.toJson(), if (tags.isNotEmpty) 'tags': tags};
}

/// 往已有卡组里一次添加一批；组内已有的跳过，原样重试不会重复。
class DeckCardsAdd {
  const DeckCardsAdd({required this.cards, this.publish = false});
  factory DeckCardsAdd.fromJson(JsonMap j) =>
      DeckCardsAdd(cards: j.objectList('cards', NewCard.fromJson), publish: j.boolOr('publish', false));

  /// 服务端单次请求的上限。
  static const limit = 200;
  final List<NewCard> cards;
  final bool publish;
  JsonMap toJson() => {
    'cards': [for (final card in cards) card.toJson()],
    'publish': publish,
  };
}

class DeckCardsAdded {
  const DeckCardsAdded({required this.added, required this.skipped, required this.deck});
  factory DeckCardsAdded.fromJson(JsonMap j) =>
      DeckCardsAdded(added: j.reqInt('added'), skipped: j.reqInt('skipped'), deck: j.reqObject('deck', Deck.fromJson));
  final int added, skipped;
  final Deck deck;
  JsonMap toJson() => {'added': added, 'skipped': skipped, 'deck': deck.toJson()};
}

class StarterInstall {
  const StarterInstall({required this.idempotencyKey});
  factory StarterInstall.fromJson(JsonMap j) => StarterInstall(idempotencyKey: j.reqString('idempotency_key'));
  final String idempotencyKey;
  JsonMap toJson() => {'idempotency_key': idempotencyKey};
}

class ContentImport {
  const ContentImport({required this.pack, required this.idempotencyKey, this.publish = false});
  factory ContentImport.fromJson(JsonMap j) => ContentImport(
    pack: j.reqObject('pack', PortableDeckPack.fromJson),
    idempotencyKey: j.reqString('idempotency_key'),
    publish: j.boolOr('publish', false),
  );
  final PortableDeckPack pack;
  final String idempotencyKey;
  final bool publish;
  JsonMap toJson() => {'pack': pack.toJson(), 'idempotency_key': idempotencyKey, 'publish': publish};
}

class ContentApkgImport {
  const ContentApkgImport({required this.apkg, this.publish = false});
  factory ContentApkgImport.fromJson(JsonMap j) =>
      ContentApkgImport(apkg: j.reqObject('apkg', ApkgImportRequest.fromJson), publish: j.boolOr('publish', false));
  final ApkgImportRequest apkg;
  final bool publish;
  JsonMap toJson() => {'apkg': apkg.toJson(), 'publish': publish};
}
