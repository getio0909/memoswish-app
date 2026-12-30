import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/platform/android_voice_recorder.dart';
import '../../domain/domain.dart';
import '../../domain/ports/voice_recorder.dart';
import '../../engine/practice/practice_judge.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';

/// 模型只在练习的页面开着时留在内存里。
final practiceJudgeProvider = Provider.autoDispose<PracticeJudge>((ref) {
  final judge = OnDeviceJudge((name) async {
    final data = await rootBundle.load('assets/practice/$name');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  });
  ref.onDispose(judge.close);
  return judge;
});

final voiceRecorderProvider = Provider<VoiceRecorder>((ref) => const AndroidVoiceRecorder());

/// 目前只有 Android 有录音和识字；其他平台不显示入口。
bool get supportsPractice => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// 练哪些卡片：[deckId] 为空时是全部卡组；[loaded] 是学习页已经取来的，断网时也能练。
///
/// 每次打开练习建一个，按实例区分，重新打开时会重新取卡片。
class PracticeSource {
  PracticeSource({required this.deckId, required this.loaded});
  final String? deckId;
  final List<FeedItem> loaded;

  /// 学过的在前，最可能忘记的最先；还没有学过的排在最后。
  Future<List<LearnCard>> cards(FeedRepository repository, {required bool online}) async {
    final learned = <FeedItem>[];
    if (online) {
      final result = await repository.fetchPractice(deckId: deckId, limit: 50);
      if (result case RepositoryData<FeedPage>(:final value)) learned.addAll(value.items);
    }
    final seen = <String>{};
    return [
      for (final item in [
        ...loaded.where((item) => item.reason != FeedReason.new_),
        ...learned,
        ...loaded.where((item) => item.reason == FeedReason.new_),
      ])
        if (seen.add(item.card.id)) item.card,
    ];
  }
}

/// 取一次卡片，换语言时不必重取。
final practiceCardsProvider = FutureProvider.autoDispose.family<List<LearnCard>, PracticeSource>((ref, source) {
  final online = ref.watch(studyAccessProvider) == StudyAccess.confirmed;
  return source.cards(ref.watch(feedRepositoryProvider), online: online);
}, retry: (_, _) => null);

/// 同一个词出现在几张卡片上时只练一次；双向的卡片正反各有一张。
List<PracticeWord> practiceWords(
  Iterable<LearnCard> cards, {
  required String interface,
  required Map<String, String> languages,
}) {
  final seen = <String>{};
  return [
    for (final card in cards)
      if (practiceWord(card, interface: interface, chosen: languages[card.deckId]) case final word?)
        if (seen.add('${word.language}\u0000${word.text.toLowerCase()}')) word,
  ];
}
