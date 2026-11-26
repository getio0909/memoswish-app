@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../test/support/legacy_environment.dart';

void main() {
  rejectLegacyEnvironment(Platform.environment);
  test('P3.3 real HTTP controls preserve issued offline feedback and return a short page', () async {
    final url = Platform.environment['MEMOSWISH_E2E_URL'];
    if (url == null || url.isEmpty) throw StateError('Integration prerequisite missing: MEMOSWISH_E2E_URL');
    final api = MemoswishApi(baseUrl: url, accessToken: Platform.environment['MEMOSWISH_E2E_TOKEN']);
    addTearDown(api.close);
    final prior = await api.learnerPreferences();
    final updated = await api.setRetention(RetentionCommand(expectedRevision: prior.revision, desiredRetention: 0.85));
    expect(updated.effectiveRetention, 0.85);
    addTearDown(() async {
      final current = await api.learnerPreferences();
      await api.setRetention(
        RetentionCommand(expectedRevision: current.revision, desiredRetention: prior.desiredRetention),
      );
    });
    final deck = await api.createContentDeck('P3.3 control fixture', '', 'en');
    final card = await api.saveContentCard(
      CardSave(
        card: CardDraft(
          deckId: deck.id,
          front: const CardFace(title: 'Control fixture'),
          back: const CardFace(title: 'Answer'),
        ),
        publish: true,
      ),
    );
    addTearDown(() => api.deleteCard(card));
    final request = 'p33-${card.id}';
    final issued = await api.feed(requestId: request, deckId: deck.id, limit: 10);
    expect(issued.items.length, 1);
    final item = issued.items.single;
    final control = await api.setCardControl(card.id, const CardControlCommand(expectedRevision: 0, action: 'bury'));
    expect(control.buriedUntil, isNotNull);
    expect((await api.hiddenCards()).items.any((v) => v.cardId == card.id), true);
    expect((await api.feed(requestId: request, deckId: deck.id, limit: 10)).toJson(), issued.toJson());
    final empty = await api.feed(requestId: '$request-hidden', deckId: deck.id, limit: 10);
    expect(empty.items, isEmpty);
    expect((await api.stats(deckId: deck.id)).seenCards, 0);
    final event = ImplicitFeedback(
      eventId: '$request-event',
      cardId: card.id,
      deliveryId: item.deliveryId,
      slot: item.slot,
      shownAt: issued.generatedAt,
      dwellTimeMs: 4200,
      loopCount: 1,
      swipeVelocity: 0,
    );
    final batch = FeedbackBatch(
      sessionId: issued.sessionId,
      clientId: 'p33-e2e',
      sentAt: issued.generatedAt,
      events: [event],
    );
    expect((await api.submitFeedback(batch)).accepted, 1);
    expect((await api.submitFeedback(batch)).duplicates, 1);
    expect((await api.cardControl(card.id)).buriedUntil, control.buriedUntil);
    await api.setCardControl(card.id, CardControlCommand(expectedRevision: control.revision, action: 'resume'));
    final resumed = await api.feed(requestId: '$request-resumed', deckId: deck.id, limit: 10);
    expect(resumed.items.single.card.id, card.id);
  });
}
