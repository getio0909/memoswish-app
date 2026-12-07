/// 实例公开投影、逐版发布请求与具备社区能力的分页模型。
library;

import '../../core/errors.dart';
import '../../core/json.dart';
import 'card.dart';
import 'feed.dart';

void _checkKeys(JsonMap json, Set<String> allowed) {
  for (final key in json.keys) {
    if (!allowed.contains(key)) throw ProtocolException('unexpected community field: $key');
  }
}

int _unsigned(JsonMap json, String key, {int? max}) {
  final value = json.reqInt(key);
  if (value < 0 || (max != null && value > max)) throw ProtocolException('invalid unsigned integer: $key');
  return value;
}

List<T> _list<T>(JsonMap json, String key, T Function(JsonMap) parse) =>
    asJsonList(json[key], key).map((value) => parse(asJsonMap(value, key))).toList(growable: false);

List<String> _strings(JsonMap json, String key) {
  asJsonList(json[key], key);
  return json.stringList(key);
}

enum CommunityLicense {
  ccBySa40('CC-BY-SA-4.0');

  const CommunityLicense(this.wire);
  final String wire;
  static CommunityLicense fromWire(String value) => values.firstWhere(
    (v) => v.wire == value,
    orElse: () => throw const ProtocolException('unsupported community license'),
  );
}

enum CommunityBgmPreset {
  calmPad('bgm_calm_pad'),
  focusPad('bgm_focus_pad'),
  upbeatPulse('bgm_upbeat_pulse'),
  epicDrone('bgm_epic_drone');

  const CommunityBgmPreset(this.wire);
  final String wire;
  static CommunityBgmPreset? tryFromWire(String? value) => values.where((preset) => preset.wire == value).firstOrNull;
  static CommunityBgmPreset fromWire(String value) =>
      tryFromWire(value) ?? (throw const ProtocolException('unsupported community BGM preset'));
}

final class SnapshotDigest {
  SnapshotDigest(this.value) {
    if (value.length != 64 || !RegExp(r'^[0-9a-f]+$').hasMatch(value)) {
      throw const ProtocolException('invalid snapshot digest');
    }
  }
  final String value;
}

final class PublicBlock {
  const PublicBlock._(this.content);
  final ContentBlock content;

  factory PublicBlock.fromJson(JsonMap json) {
    final type = json.reqString('type');
    if (!const {'text', 'code', 'math', 'quote', 'list', 'table'}.contains(type)) {
      throw ProtocolException('unsupported public block: $type');
    }
    if (type == 'list') {
      _strings(json, 'items');
      if (json.containsKey('ordered')) json.reqBool('ordered');
    }
    if (type == 'math' && json.containsKey('display')) json.reqBool('display');
    if (type == 'table' && json.containsKey('header')) _strings(json, 'header');
    if (type == 'table') {
      for (final row in asJsonList(json['rows'], 'rows')) {
        if (asJsonList(row, 'row').any((cell) => cell is! String)) throw const ProtocolException('expected table text');
      }
    }
    if (type == 'code' && json.containsKey('highlight_lines')) {
      if (asJsonList(json['highlight_lines']).any((n) => n is! int || n < 0 || n > 0xffffffff)) {
        throw const ProtocolException('invalid highlight line');
      }
    }
    return PublicBlock._(ContentBlock.fromJson(json));
  }

  JsonMap toJson() => {...content.toJson(), if (content case TableBlock(:final header)) 'header': header};
}

sealed class PublicationTarget {
  const PublicationTarget();
  factory PublicationTarget.fromJson(JsonMap json) {
    final target = PublicationTarget.fromPreview(json);
    _checkKeys(json, target.toJson().keys.toSet());
    return target;
  }
  factory PublicationTarget.fromPreview(JsonMap json) {
    switch (json.reqString('action')) {
      case 'publish':
        return const PublishTarget();
      case 'update':
        return UpdateTarget(json.reqString('public_deck_id'), _unsigned(json, 'expected_version', max: 0xffffffff));
      default:
        throw const ProtocolException('unknown publication action');
    }
  }
  JsonMap toJson();
}

final class PublishTarget extends PublicationTarget {
  const PublishTarget();
  @override
  JsonMap toJson() => {'action': 'publish'};
}

final class UpdateTarget extends PublicationTarget {
  const UpdateTarget(this.publicDeckId, this.expectedVersion);
  final String publicDeckId;
  final int expectedVersion;
  @override
  JsonMap toJson() => {'action': 'update', 'public_deck_id': publicDeckId, 'expected_version': expectedVersion};
}

sealed class MixedFeedItem {
  const MixedFeedItem();
  factory MixedFeedItem.fromJson(JsonMap json) {
    switch (json.reqString('item_kind')) {
      case 'learning':
        return MixedLearningItem(FeedItem.fromJson(json));
      case 'community_preview':
        return MixedCommunityPreview(CommunityPreview.fromJson(json));
      default:
        throw const ProtocolException('unknown mixed feed item kind');
    }
  }
  JsonMap toJson();
}

final class MixedLearningItem extends MixedFeedItem {
  const MixedLearningItem(this.learning);
  final FeedItem learning;
  @override
  JsonMap toJson() => {'item_kind': 'learning', ...learning.toJson()};
}

final class MixedCommunityPreview extends MixedFeedItem {
  const MixedCommunityPreview(this.preview);
  final CommunityPreview preview;
  @override
  JsonMap toJson() => {'item_kind': 'community_preview', ...preview.toJson()};
}

final class PublicAuthor {
  const PublicAuthor({required this.publicAuthorId, required this.pseudonym});
  final String publicAuthorId;
  final String pseudonym;

  factory PublicAuthor.fromJson(JsonMap json) {
    return PublicAuthor(publicAuthorId: json.reqString('public_author_id'), pseudonym: json.reqString('pseudonym'));
  }
  JsonMap toJson() => {'public_author_id': publicAuthorId, 'pseudonym': pseudonym};
}

final class PublicAttribution {
  const PublicAttribution({
    required this.author,
    required this.license,
    required this.credits,
    required this.sources,
    required this.rightsStatement,
    required this.modificationNote,
    this.sourceUrl,
  });
  final PublicAuthor author;
  final CommunityLicense license;
  final String credits;
  final List<String> sources;
  final String rightsStatement;
  final String modificationNote;
  final String? sourceUrl;

  factory PublicAttribution.fromJson(JsonMap json) {
    return PublicAttribution(
      author: json.reqObject('author', PublicAuthor.fromJson),
      license: CommunityLicense.fromWire(json.reqString('license')),
      credits: json.reqString('credits'),
      sources: _strings(json, 'sources'),
      rightsStatement: json.reqString('rights_statement'),
      modificationNote: json.reqString('modification_note'),
      sourceUrl: json.optString('source_url'),
    );
  }
  // 摘要使用 Rust PublicAttribution 的字段顺序和紧凑 JSON。
  JsonMap toJson() => {
    'author': author.toJson(),
    'license': license.wire,
    'credits': credits,
    'sources': sources,
    'rights_statement': rightsStatement,
    'modification_note': modificationNote,
    if (sourceUrl != null) 'source_url': sourceUrl,
  };
}

final class PublicCardSnapshot {
  const PublicCardSnapshot({required this.front, required this.back});
  final List<PublicBlock> front;
  final List<PublicBlock> back;

  factory PublicCardSnapshot.fromJson(JsonMap json) {
    return PublicCardSnapshot(
      front: _list(json, 'front', PublicBlock.fromJson),
      back: _list(json, 'back', PublicBlock.fromJson),
    );
  }
  JsonMap toJson() => {
    'front': front.map((value) => value.toJson()).toList(),
    'back': back.map((value) => value.toJson()).toList(),
  };
}

final class PublicDeckSnapshot {
  const PublicDeckSnapshot({
    required this.title,
    required this.description,
    required this.tags,
    required this.language,
    this.difficulty,
    this.bgmPresetId,
    required this.cards,
    required this.attribution,
  });
  final String title;
  final String description;
  final List<String> tags;
  final String language;
  final String? difficulty;
  final CommunityBgmPreset? bgmPresetId;
  final List<PublicCardSnapshot> cards;
  final PublicAttribution attribution;

  factory PublicDeckSnapshot.fromJson(JsonMap json) {
    return PublicDeckSnapshot(
      title: json.reqString('title'),
      description: json.reqString('description'),
      tags: _strings(json, 'tags'),
      language: json.reqString('language'),
      difficulty: json['difficulty'] == null ? null : json.reqString('difficulty'),
      bgmPresetId: CommunityBgmPreset.tryFromWire(json.optString('bgm_preset_id')),
      cards: _list(json, 'cards', PublicCardSnapshot.fromJson),
      attribution: json.reqObject('attribution', PublicAttribution.fromJson),
    );
  }
  JsonMap toJson() => {
    'title': title,
    'description': description,
    'tags': tags,
    'language': language,
    if (difficulty != null) 'difficulty': difficulty,
    if (bgmPresetId != null) 'bgm_preset_id': bgmPresetId!.wire,
    'cards': cards.map((value) => value.toJson()).toList(),
    'attribution': attribution.toJson(),
  };
}

final class PublicDeckSummary {
  const PublicDeckSummary({
    required this.publicDeckId,
    required this.publicVersion,
    required this.title,
    required this.description,
    required this.tags,
    required this.language,
    this.difficulty,
    required this.author,
    required this.cardCount,
    required this.addedByCount,
  });
  final String publicDeckId;
  final int publicVersion;
  final String title;
  final String description;
  final List<String> tags;
  final String language;
  final String? difficulty;
  final PublicAuthor author;
  final int cardCount;
  final int addedByCount;

  factory PublicDeckSummary.fromJson(JsonMap json) {
    return PublicDeckSummary(
      publicDeckId: json.reqString('public_deck_id'),
      publicVersion: _unsigned(json, 'public_version', max: 0xffffffff),
      title: json.reqString('title'),
      description: json.reqString('description'),
      tags: _strings(json, 'tags'),
      language: json.reqString('language'),
      difficulty: json['difficulty'] == null ? null : json.reqString('difficulty'),
      author: json.reqObject('author', PublicAuthor.fromJson),
      cardCount: _unsigned(json, 'card_count', max: 0xffffffff),
      addedByCount: _unsigned(json, 'added_by_count'),
    );
  }
  JsonMap toJson() => {
    'public_deck_id': publicDeckId,
    'public_version': publicVersion,
    'title': title,
    'description': description,
    'tags': tags,
    'language': language,
    if (difficulty != null) 'difficulty': difficulty,
    'author': author.toJson(),
    'card_count': cardCount,
    'added_by_count': addedByCount,
  };
}

final class PublicDeckDetail {
  const PublicDeckDetail({
    required this.publicDeckId,
    required this.publicVersion,
    required this.addedByCount,
    required this.snapshot,
  });
  final String publicDeckId;
  final int publicVersion;
  final int addedByCount;
  final PublicDeckSnapshot snapshot;

  factory PublicDeckDetail.fromJson(JsonMap json) {
    return PublicDeckDetail(
      publicDeckId: json.reqString('public_deck_id'),
      publicVersion: _unsigned(json, 'public_version', max: 0xffffffff),
      addedByCount: _unsigned(json, 'added_by_count'),
      snapshot: json.reqObject('snapshot', PublicDeckSnapshot.fromJson),
    );
  }
  JsonMap toJson() => {
    'public_deck_id': publicDeckId,
    'public_version': publicVersion,
    'added_by_count': addedByCount,
    'snapshot': snapshot.toJson(),
  };
}

final class PublicCatalogQuery {
  const PublicCatalogQuery({this.language, this.tag, this.difficulty, this.cursor, this.limit});
  final String? language;
  final String? tag;
  final String? difficulty;
  final String? cursor;
  final int? limit;

  factory PublicCatalogQuery.fromJson(JsonMap json) {
    _checkKeys(json, {'language', 'tag', 'difficulty', 'cursor', 'limit'});
    return PublicCatalogQuery(
      language: json['language'] == null ? null : json.reqString('language'),
      tag: json['tag'] == null ? null : json.reqString('tag'),
      difficulty: json['difficulty'] == null ? null : json.reqString('difficulty'),
      cursor: json['cursor'] == null ? null : json.reqString('cursor'),
      limit: json['limit'] == null ? null : _unsigned(json, 'limit', max: 0xffffffff),
    );
  }
  JsonMap toJson() => {
    if (language != null) 'language': language,
    if (tag != null) 'tag': tag,
    if (difficulty != null) 'difficulty': difficulty,
    if (cursor != null) 'cursor': cursor,
    if (limit != null) 'limit': limit,
  };
}

final class PublicCatalogPage {
  const PublicCatalogPage({required this.items, this.nextCursor});
  final List<PublicDeckSummary> items;
  final String? nextCursor;

  factory PublicCatalogPage.fromJson(JsonMap json) {
    return PublicCatalogPage(
      items: _list(json, 'items', PublicDeckSummary.fromJson),
      nextCursor: json['next_cursor'] == null ? null : json.reqString('next_cursor'),
    );
  }
  JsonMap toJson() => {
    'items': items.map((value) => value.toJson()).toList(),
    if (nextCursor != null) 'next_cursor': nextCursor,
  };
}

final class CommunitySourceCard {
  const CommunitySourceCard({required this.cardId, required this.revision});
  final String cardId;
  final int revision;

  factory CommunitySourceCard.fromJson(JsonMap json) {
    _checkKeys(json, {'card_id', 'revision'});
    return CommunitySourceCard(
      cardId: json.reqString('card_id'),
      revision: _unsigned(json, 'revision', max: 0xffffffff),
    );
  }
  JsonMap toJson() => {'card_id': cardId, 'revision': revision};
}

final class CommunityProposalRequest {
  const CommunityProposalRequest({
    required this.target,
    required this.sourceDeckId,
    required this.sourceDeckRevision,
    required this.cards,
    required this.title,
    required this.description,
    required this.tags,
    required this.language,
    this.difficulty,
    this.bgmPresetId,
    required this.pseudonym,
    required this.credits,
    required this.sources,
    required this.rightsStatement,
    required this.modificationNote,
  });
  final PublicationTarget target;
  final String sourceDeckId;
  final int sourceDeckRevision;
  final List<CommunitySourceCard> cards;
  final String title;
  final String description;
  final List<String> tags;
  final String language;
  final String? difficulty;
  final CommunityBgmPreset? bgmPresetId;
  final String pseudonym;
  final String credits;
  final List<String> sources;
  final String rightsStatement;
  final String modificationNote;

  factory CommunityProposalRequest.fromJson(JsonMap json) {
    _checkKeys(json, {
      'target',
      'source_deck_id',
      'source_deck_revision',
      'cards',
      'title',
      'description',
      'tags',
      'language',
      'difficulty',
      'bgm_preset_id',
      'pseudonym',
      'credits',
      'sources',
      'rights_statement',
      'modification_note',
    });
    return CommunityProposalRequest(
      target: json.reqObject('target', PublicationTarget.fromJson),
      sourceDeckId: json.reqString('source_deck_id'),
      sourceDeckRevision: _unsigned(json, 'source_deck_revision', max: 0xffffffff),
      cards: _list(json, 'cards', CommunitySourceCard.fromJson),
      title: json.reqString('title'),
      description: json.reqString('description'),
      tags: _strings(json, 'tags'),
      language: json.reqString('language'),
      difficulty: json['difficulty'] == null ? null : json.reqString('difficulty'),
      bgmPresetId: json['bgm_preset_id'] == null ? null : CommunityBgmPreset.fromWire(json.reqString('bgm_preset_id')),
      pseudonym: json.reqString('pseudonym'),
      credits: json.reqString('credits'),
      sources: _strings(json, 'sources'),
      rightsStatement: json.reqString('rights_statement'),
      modificationNote: json.reqString('modification_note'),
    );
  }
  JsonMap toJson() => {
    'target': target.toJson(),
    'source_deck_id': sourceDeckId,
    'source_deck_revision': sourceDeckRevision,
    'cards': cards.map((value) => value.toJson()).toList(),
    'title': title,
    'description': description,
    'tags': tags,
    'language': language,
    if (difficulty != null) 'difficulty': difficulty,
    if (bgmPresetId != null) 'bgm_preset_id': bgmPresetId!.wire,
    'pseudonym': pseudonym,
    'credits': credits,
    'sources': sources,
    'rights_statement': rightsStatement,
    'modification_note': modificationNote,
  };
}

final class CommunityProposalReceipt {
  const CommunityProposalReceipt({
    required this.proposalId,
    required this.snapshotDigest,
    required this.confirmationUrl,
    required this.expiresAt,
  });
  final String proposalId;
  final SnapshotDigest snapshotDigest;
  final String confirmationUrl;
  final DateTime expiresAt;

  factory CommunityProposalReceipt.fromJson(JsonMap json) {
    return CommunityProposalReceipt(
      proposalId: json.reqString('proposal_id'),
      snapshotDigest: SnapshotDigest(json.reqString('snapshot_digest')),
      confirmationUrl: json.reqString('confirmation_url'),
      expiresAt: json.reqDateTime('expires_at'),
    );
  }
  JsonMap toJson() => {
    'proposal_id': proposalId,
    'snapshot_digest': snapshotDigest.value,
    'confirmation_url': confirmationUrl,
    'expires_at': formatRfc3339(expiresAt),
  };
}

final class CommunityProposalPreview {
  const CommunityProposalPreview({
    required this.receipt,
    required this.target,
    required this.snapshot,
    required this.omittedItems,
    this.clientLabel,
  });
  final CommunityProposalReceipt receipt;
  final PublicationTarget target;
  final PublicDeckSnapshot snapshot;
  final List<String> omittedItems;
  final String? clientLabel;

  factory CommunityProposalPreview.fromJson(JsonMap json) {
    return CommunityProposalPreview(
      receipt: json.reqObject('receipt', CommunityProposalReceipt.fromJson),
      target: json.reqObject('target', PublicationTarget.fromPreview),
      snapshot: json.reqObject('snapshot', PublicDeckSnapshot.fromJson),
      omittedItems: _strings(json, 'omitted_items'),
      clientLabel: json['client_label'] == null ? null : json.reqString('client_label'),
    );
  }
  JsonMap toJson() => {
    'receipt': receipt.toJson(),
    'target': target.toJson(),
    'snapshot': snapshot.toJson(),
    'omitted_items': omittedItems,
    if (clientLabel != null) 'client_label': clientLabel,
  };
}

final class CommunityApproval {
  const CommunityApproval({required this.proposalId, required this.snapshotDigest, required this.license});
  final String proposalId;
  final SnapshotDigest snapshotDigest;
  final CommunityLicense license;

  factory CommunityApproval.fromJson(JsonMap json) {
    _checkKeys(json, {'proposal_id', 'snapshot_digest', 'license'});
    return CommunityApproval(
      proposalId: json.reqString('proposal_id'),
      snapshotDigest: SnapshotDigest(json.reqString('snapshot_digest')),
      license: CommunityLicense.fromWire(json.reqString('license')),
    );
  }
  JsonMap toJson() => {'proposal_id': proposalId, 'snapshot_digest': snapshotDigest.value, 'license': license.wire};
}

final class CommunityUnpublish {
  const CommunityUnpublish({required this.publicDeckId, required this.expectedVersion});
  final String publicDeckId;
  final int expectedVersion;

  factory CommunityUnpublish.fromJson(JsonMap json) {
    _checkKeys(json, {'public_deck_id', 'expected_version'});
    return CommunityUnpublish(
      publicDeckId: json.reqString('public_deck_id'),
      expectedVersion: _unsigned(json, 'expected_version', max: 0xffffffff),
    );
  }
  JsonMap toJson() => {'public_deck_id': publicDeckId, 'expected_version': expectedVersion};
}

final class CommunityFork {
  const CommunityFork({required this.publicDeckId, required this.publicVersion});
  final String publicDeckId;
  final int publicVersion;

  factory CommunityFork.fromJson(JsonMap json) {
    _checkKeys(json, {'public_deck_id', 'public_version'});
    return CommunityFork(
      publicDeckId: json.reqString('public_deck_id'),
      publicVersion: _unsigned(json, 'public_version', max: 0xffffffff),
    );
  }
  JsonMap toJson() => {'public_deck_id': publicDeckId, 'public_version': publicVersion};
}

final class CommunityDeckNotice {
  const CommunityDeckNotice({required this.origin, required this.attribution});
  final CommunityFork origin;
  final PublicAttribution attribution;
  factory CommunityDeckNotice.fromJson(JsonMap json) => CommunityDeckNotice(
    origin: json.reqObject('origin', CommunityFork.fromJson),
    attribution: json.reqObject('attribution', PublicAttribution.fromJson),
  );
  JsonMap toJson() => {'origin': origin.toJson(), 'attribution': attribution.toJson()};
}

final class CommunityAttributionNotice {
  const CommunityAttributionNotice({required this.origins, required this.attribution});

  factory CommunityAttributionNotice.fromJson(JsonMap json) => CommunityAttributionNotice(
    origins: json.objectList('origins', CommunityFork.fromJson),
    attribution: json.reqObject('attribution', PublicAttribution.fromJson),
  );

  final List<CommunityFork> origins;
  final PublicAttribution attribution;

  JsonMap toJson() => {
    'origins': origins.map((origin) => origin.toJson()).toList(),
    'attribution': attribution.toJson(),
  };
}

final class CommunityForkReceipt {
  const CommunityForkReceipt({required this.publicDeckId, required this.publicVersion, required this.deckId});
  final String publicDeckId;
  final int publicVersion;
  final String deckId;

  factory CommunityForkReceipt.fromJson(JsonMap json) {
    return CommunityForkReceipt(
      publicDeckId: json.reqString('public_deck_id'),
      publicVersion: _unsigned(json, 'public_version', max: 0xffffffff),
      deckId: json.reqString('deck_id'),
    );
  }
  JsonMap toJson() => {'public_deck_id': publicDeckId, 'public_version': publicVersion, 'deck_id': deckId};
}

final class CommunityForkUpdate {
  const CommunityForkUpdate({required this.deckId, required this.publicDeckId, required this.publicVersion});
  final String deckId;
  final String publicDeckId;
  final int publicVersion;

  factory CommunityForkUpdate.fromJson(JsonMap json) {
    _checkKeys(json, {'deck_id', 'public_deck_id', 'public_version'});
    return CommunityForkUpdate(
      deckId: json.reqString('deck_id'),
      publicDeckId: json.reqString('public_deck_id'),
      publicVersion: _unsigned(json, 'public_version', max: 0xffffffff),
    );
  }
  JsonMap toJson() => {'deck_id': deckId, 'public_deck_id': publicDeckId, 'public_version': publicVersion};
}

final class CommunityForkUpdateReceipt {
  const CommunityForkUpdateReceipt({
    required this.copy,
    required this.updated,
    required this.added,
    required this.archived,
    required this.keptLocal,
  });
  final CommunityForkReceipt copy;
  final int updated, added, archived, keptLocal;

  factory CommunityForkUpdateReceipt.fromJson(JsonMap json) => CommunityForkUpdateReceipt(
    copy: CommunityForkReceipt.fromJson(json),
    updated: _unsigned(json, 'updated', max: 0xffffffff),
    added: _unsigned(json, 'added', max: 0xffffffff),
    archived: _unsigned(json, 'archived', max: 0xffffffff),
    keptLocal: _unsigned(json, 'kept_local', max: 0xffffffff),
  );
  JsonMap toJson() => {
    ...copy.toJson(),
    'updated': updated,
    'added': added,
    'archived': archived,
    'kept_local': keptLocal,
  };
}

final class CommunitySubscription {
  const CommunitySubscription({required this.publicDeckId, required this.subscribed});
  final String publicDeckId;
  final bool subscribed;

  factory CommunitySubscription.fromJson(JsonMap json) {
    _checkKeys(json, {'public_deck_id', 'subscribed'});
    return CommunitySubscription(
      publicDeckId: json.reqString('public_deck_id'),
      subscribed: json.reqBool('subscribed'),
    );
  }
  JsonMap toJson() => {'public_deck_id': publicDeckId, 'subscribed': subscribed};
}

final class CommunityReport {
  const CommunityReport({required this.publicDeckId, required this.publicVersion, required this.reason});
  final String publicDeckId;
  final int publicVersion;
  final String reason;

  factory CommunityReport.fromJson(JsonMap json) {
    _checkKeys(json, {'public_deck_id', 'public_version', 'reason'});
    return CommunityReport(
      publicDeckId: json.reqString('public_deck_id'),
      publicVersion: _unsigned(json, 'public_version', max: 0xffffffff),
      reason: json.reqString('reason'),
    );
  }
  JsonMap toJson() => {'public_deck_id': publicDeckId, 'public_version': publicVersion, 'reason': reason};
}

final class CommunityHide {
  const CommunityHide({required this.publicDeckId, required this.hidden});
  final String publicDeckId;
  final bool hidden;

  factory CommunityHide.fromJson(JsonMap json) {
    _checkKeys(json, {'public_deck_id', 'hidden'});
    return CommunityHide(publicDeckId: json.reqString('public_deck_id'), hidden: json.reqBool('hidden'));
  }
  JsonMap toJson() => {'public_deck_id': publicDeckId, 'hidden': hidden};
}

final class CommunityBlock {
  const CommunityBlock({required this.publicAuthorId, required this.blocked});
  final String publicAuthorId;
  final bool blocked;

  factory CommunityBlock.fromJson(JsonMap json) {
    _checkKeys(json, {'public_author_id', 'blocked'});
    return CommunityBlock(publicAuthorId: json.reqString('public_author_id'), blocked: json.reqBool('blocked'));
  }
  JsonMap toJson() => {'public_author_id': publicAuthorId, 'blocked': blocked};
}

final class AccountFeedPreferences {
  const AccountFeedPreferences({this.onlyOwnKnowledge = false});
  final bool onlyOwnKnowledge;

  factory AccountFeedPreferences.fromJson(JsonMap json) {
    return AccountFeedPreferences(
      onlyOwnKnowledge: json.containsKey('only_own_knowledge') ? json.reqBool('only_own_knowledge') : false,
    );
  }
  JsonMap toJson() => {'only_own_knowledge': onlyOwnKnowledge};
}

final class AccountFeedPreferenceUpdate {
  const AccountFeedPreferenceUpdate({required this.onlyOwnKnowledge});
  final bool onlyOwnKnowledge;

  factory AccountFeedPreferenceUpdate.fromJson(JsonMap json) {
    _checkKeys(json, {'only_own_knowledge'});
    return AccountFeedPreferenceUpdate(onlyOwnKnowledge: json.reqBool('only_own_knowledge'));
  }
  JsonMap toJson() => {'only_own_knowledge': onlyOwnKnowledge};
}

final class CommunityPreview {
  const CommunityPreview({
    required this.publicDeckId,
    required this.publicVersion,
    required this.cardIndex,
    required this.snapshot,
  });
  final String publicDeckId;
  final int publicVersion;
  final int cardIndex;
  final PublicDeckSnapshot snapshot;

  factory CommunityPreview.fromJson(JsonMap json) {
    if (!json.containsKey('delivery_id') || json['delivery_id'] != null) {
      throw const ProtocolException('preview requires a null delivery_id');
    }
    return CommunityPreview(
      publicDeckId: json.reqString('public_deck_id'),
      publicVersion: _unsigned(json, 'public_version', max: 0xffffffff),
      cardIndex: _unsigned(json, 'card_index', max: 0xffffffff),
      snapshot: json.reqObject('snapshot', PublicDeckSnapshot.fromJson),
    );
  }
  JsonMap toJson() => {
    'public_deck_id': publicDeckId,
    'public_version': publicVersion,
    'card_index': cardIndex,
    'snapshot': snapshot.toJson(),
    'delivery_id': null,
  };
}

final class AnonymousCommunityFeed {
  const AnonymousCommunityFeed({required this.items, this.nextCursor});
  final List<CommunityPreview> items;
  final String? nextCursor;

  factory AnonymousCommunityFeed.fromJson(JsonMap json) {
    return AnonymousCommunityFeed(
      items: _list(json, 'items', CommunityPreview.fromJson),
      nextCursor: json['next_cursor'] == null ? null : json.reqString('next_cursor'),
    );
  }
  JsonMap toJson() => {
    'items': items.map((value) => value.toJson()).toList(),
    if (nextCursor != null) 'next_cursor': nextCursor,
  };
}

final class MixedFeedPage {
  const MixedFeedPage({
    this.mode,
    this.policyVersion,
    required this.sessionId,
    required this.items,
    required this.nextCursor,
    required this.prefetch,
    required this.generatedAt,
  });
  final String? mode;
  final String? policyVersion;
  final String sessionId;
  final List<MixedFeedItem> items;
  final String nextCursor;
  final PrefetchManifest prefetch;
  final DateTime generatedAt;

  factory MixedFeedPage.fromJson(JsonMap json) {
    return MixedFeedPage(
      mode: json['mode'] == null ? null : json.reqString('mode'),
      policyVersion: json['policy_version'] == null ? null : json.reqString('policy_version'),
      sessionId: json.reqString('session_id'),
      items: _list(json, 'items', MixedFeedItem.fromJson),
      nextCursor: json.reqString('next_cursor'),
      prefetch: json.reqObject('prefetch', PrefetchManifest.fromJson),
      generatedAt: json.reqDateTime('generated_at'),
    );
  }
  JsonMap toJson() => {
    if (mode != null) 'mode': mode,
    if (policyVersion != null) 'policy_version': policyVersion,
    'session_id': sessionId,
    'items': items.map((value) => value.toJson()).toList(),
    'next_cursor': nextCursor,
    'prefetch': prefetch.toJson(),
    'generated_at': formatRfc3339(generatedAt),
  };
}

final class CommunityListQuery {
  const CommunityListQuery({this.cursor, this.limit});
  final String? cursor;
  final int? limit;

  factory CommunityListQuery.fromJson(JsonMap json) {
    _checkKeys(json, {'cursor', 'limit'});
    return CommunityListQuery(
      cursor: json.optString('cursor'),
      limit: json['limit'] == null ? null : _unsigned(json, 'limit', max: 0xffffffff),
    );
  }
  JsonMap toJson() => {if (cursor != null) 'cursor': cursor, if (limit != null) 'limit': limit};
}

final class CommunitySubscriptionEntry {
  const CommunitySubscriptionEntry({required this.deck, required this.hasNewVersion});
  final PublicDeckSummary deck;
  final bool hasNewVersion;
  factory CommunitySubscriptionEntry.fromJson(JsonMap json) => CommunitySubscriptionEntry(
    deck: json.reqObject('deck', PublicDeckSummary.fromJson),
    hasNewVersion: json.reqBool('has_new_version'),
  );
  JsonMap toJson() => {'deck': deck.toJson(), 'has_new_version': hasNewVersion};
}

final class CommunitySubscriptionsPage {
  const CommunitySubscriptionsPage({required this.items, this.nextCursor});
  final List<CommunitySubscriptionEntry> items;
  final String? nextCursor;
  factory CommunitySubscriptionsPage.fromJson(JsonMap json) => CommunitySubscriptionsPage(
    items: _list(json, 'items', CommunitySubscriptionEntry.fromJson),
    nextCursor: json.optString('next_cursor'),
  );
  JsonMap toJson() => {
    'items': items.map((item) => item.toJson()).toList(),
    if (nextCursor != null) 'next_cursor': nextCursor,
  };
}

final class CommunityAuthorProfile {
  const CommunityAuthorProfile({this.author});
  final PublicAuthor? author;
  factory CommunityAuthorProfile.fromJson(JsonMap json) =>
      CommunityAuthorProfile(author: json['author'] == null ? null : json.reqObject('author', PublicAuthor.fromJson));
  JsonMap toJson() => {if (author != null) 'author': author!.toJson()};
}

final class CommunityAuthorProfileUpdate {
  const CommunityAuthorProfileUpdate({required this.pseudonym});
  final String pseudonym;
  factory CommunityAuthorProfileUpdate.fromJson(JsonMap json) {
    _checkKeys(json, {'pseudonym'});
    return CommunityAuthorProfileUpdate(pseudonym: json.reqString('pseudonym'));
  }
  JsonMap toJson() => {'pseudonym': pseudonym};
}

final class CommunityHiddenDecksPage {
  const CommunityHiddenDecksPage({required this.publicDeckIds, this.nextCursor});
  final List<String> publicDeckIds;
  final String? nextCursor;
  factory CommunityHiddenDecksPage.fromJson(JsonMap json) => CommunityHiddenDecksPage(
    publicDeckIds: _strings(json, 'public_deck_ids'),
    nextCursor: json.optString('next_cursor'),
  );
  JsonMap toJson() => {'public_deck_ids': publicDeckIds, if (nextCursor != null) 'next_cursor': nextCursor};
}

final class CommunityBlockedAuthorsPage {
  const CommunityBlockedAuthorsPage({required this.publicAuthorIds, this.nextCursor});
  final List<String> publicAuthorIds;
  final String? nextCursor;
  factory CommunityBlockedAuthorsPage.fromJson(JsonMap json) => CommunityBlockedAuthorsPage(
    publicAuthorIds: _strings(json, 'public_author_ids'),
    nextCursor: json.optString('next_cursor'),
  );
  JsonMap toJson() => {'public_author_ids': publicAuthorIds, if (nextCursor != null) 'next_cursor': nextCursor};
}
