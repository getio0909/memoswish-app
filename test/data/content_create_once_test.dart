import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/content_repository.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

/// 服务器已建好但回复丢失；之后的请求正常。
class _LossyApi extends MemoswishApi {
  _LossyApi() : super(baseUrl: 'https://learn.example');
  final created = <Deck>[];
  final saved = <LearnCard>[];
  bool loseReply = true;

  T _reply<T>(T value) {
    if (!loseReply) return value;
    loseReply = false;
    throw const NetworkException('Connection closed');
  }

  @override
  Future<List<Deck>> decks() async => [
    for (final deck in created)
      Deck.fromJson({...deck.toJson(), 'card_count': saved.where((card) => card.deckId == deck.id).length}),
  ];

  @override
  Future<Deck> createContentDeck(String title, String description, String language) async {
    final deck = Deck(
      id: 'deck${created.length}',
      title: title.trim(),
      description: description,
      language: language,
      tags: const [],
      cardCount: 0,
      createdAt: DateTime.utc(2026),
    );
    created.add(deck);
    return _reply(deck);
  }

  @override
  Future<List<LearnCard>> contentCards(String id, {int offset = 0, String query = ''}) async =>
      saved.where((card) => card.deckId == id).skip(offset).take(50).toList();

  @override
  Future<LearnCard> saveContentCard(CardSave command) async {
    final draft = command.card;
    final card = LearnCard(
      id: 'card${saved.length}',
      content: ContentMetadata(publication: command.publish ? 'published' : 'draft'),
      deckId: draft.deckId,
      language: 'en',
      front: draft.front,
      back: draft.back,
      revision: 1,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    saved.add(card);
    return _reply(card);
  }
}

CardSave _card(String front) => CardSave(
  card: CardDraft(
    deckId: 'deck0',
    front: CardFace(title: front),
    back: const CardFace(title: 'back'),
  ),
  publish: true,
);

void main() {
  test('creating a deck again after a lost reply opens the one that was already made', () async {
    final api = _LossyApi();
    final repository = ApiContentRepository(api, onMutation: () async {});
    await expectLater(repository.createDeck(' Verbs ', '', 'en'), throwsA(isA<NetworkException>()));
    expect((await repository.createDeck(' Verbs ', '', 'en')).id, 'deck0');
    expect(api.created, hasLength(1));
    // 确认过之后，再次有意新建同名卡组仍然可以。
    expect((await repository.createDeck(' Verbs ', '', 'en')).id, 'deck1');
  });

  test('saving a new card again after a lost reply keeps one copy, even at the end of a long deck', () async {
    final api = _LossyApi()..loseReply = false;
    final repository = ApiContentRepository(api, onMutation: () async {});
    await repository.createDeck('Verbs', '', 'en');
    for (var i = 0; i < 60; i++) {
      await repository.save(_card('front $i'));
    }
    api.loseReply = true;
    await expectLater(repository.save(_card('last')), throwsA(isA<NetworkException>()));
    expect((await repository.save(_card('last'))).id, 'card60');
    expect(api.saved, hasLength(61));
  });

  test('an older draft with the same words is not taken for the card that was just added', () async {
    final api = _LossyApi()..loseReply = false;
    final repository = ApiContentRepository(api, onMutation: () async {});
    await repository.createDeck('Verbs', '', 'en');
    await repository.save(CardSave(card: _card('same').card));
    api.loseReply = true;
    await expectLater(repository.save(_card('same')), throwsA(isA<NetworkException>()));
    expect((await repository.save(_card('same'))).id, 'card1');
    // 请求没有到达服务器时，旧草稿也不能顶替要发布的卡片。
    api.loseReply = true;
    await expectLater(repository.save(_card('same')), throwsA(isA<NetworkException>()));
    api.saved.removeRange(1, api.saved.length);
    final added = await repository.save(_card('same'));
    expect(added.published, isTrue);
    expect(api.saved, hasLength(2));
  });

  test('a deck or card that was there before the request is not taken for the new one', () async {
    final api = _LossyApi()..loseReply = false;
    await api.createContentDeck('Verbs', '', 'en');
    await api.saveContentCard(_card('same'));
    await api.createContentDeck('Empty', '', 'en');
    final repository = ApiContentRepository(api, onMutation: () async {});
    await repository.decks();
    await repository.cards('deck0');
    api.loseReply = true;
    await expectLater(repository.createDeck('Empty', '', 'en'), throwsA(isA<NetworkException>()));
    api.created.removeLast();
    expect((await repository.createDeck('Empty', '', 'en')).cardCount, 0);
    expect(api.created, hasLength(3));
    api.loseReply = true;
    await expectLater(repository.save(_card('same')), throwsA(isA<NetworkException>()));
    api.saved.removeLast();
    await repository.save(_card('same'));
    expect(api.saved, hasLength(2));
    // 请求其实成功了：即使中途刷新过列表，也认得出是新的那一份。
    api.loseReply = true;
    await expectLater(repository.save(_card('same')), throwsA(isA<NetworkException>()));
    await repository.cards('deck0');
    expect((await repository.save(_card('same'))).id, 'card2');
    expect(api.saved, hasLength(3));
  });

  test('a request that never reached the server is sent again', () async {
    final api = _LossyApi();
    final repository = ApiContentRepository(api, onMutation: () async {});
    await expectLater(repository.createDeck('Verbs', '', 'en'), throwsA(isA<NetworkException>()));
    api.created.clear();
    expect((await repository.createDeck('Verbs', '', 'en')).title, 'Verbs');
    expect(api.created, hasLength(1));
  });
}
