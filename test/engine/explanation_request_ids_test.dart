import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/ai/explanation_request_ids.dart';
import 'package:memoswish/engine/ai/study_ai.dart';

import '../support/fakes.dart';

void main() {
  final card = LearnCard.fromJson(loadFixture('card.json'));
  var counter = 0;
  ExplanationRequestIds ids() => ExplanationRequestIds(generate: () => 'request-${++counter}');

  test('a retry of the same request reuses its id so the server replays instead of charging again', () {
    final requests = ids();
    final ask = StudyAiRequest(card, 'en', input: 'Why?');
    final first = requests.next(ask, retry: false);
    expect(requests.next(ask, retry: true), first);
    expect(requests.next(StudyAiRequest(card, 'en', input: 'Why?'), retry: true), first);
  });

  test('new questions, actions, languages or non-retry asks get a new id', () {
    final requests = ids();
    final ask = StudyAiRequest(card, 'en', input: 'Why?');
    final first = requests.next(ask, retry: false);
    expect(requests.next(ask, retry: false), isNot(first));
    final second = requests.next(ask, retry: false);
    expect(requests.next(StudyAiRequest(card, 'en', input: 'How?'), retry: true), isNot(second));
    expect(requests.next(StudyAiRequest(card, 'zh', input: 'How?'), retry: true), isNot(second));
    final examples = requests.next(
      StudyAiRequest(card, 'zh', input: 'How?', action: StudyAiAction.moreExamples),
      retry: true,
    );
    expect(examples, startsWith('request-'));
    final again = StudyAiRequest(card, 'zh', input: 'How?', action: StudyAiAction.moreExamples);
    expect(requests.next(again, retry: true), examples);
  });
}
