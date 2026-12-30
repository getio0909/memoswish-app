import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/engine/practice/practice_judge.dart';

/// 用真正的模型核对几笔手写和几段录音。推理库由 CI 下载，本机没有时跳过。
final _library = Platform.environment['ONNXRUNTIME_LIBRARY'];

Stroke _line(List<double> points) => Float32List.fromList(points);

/// 从 [from] 度画到 [to] 度的一段圆弧，0 度在右边，顺着屏幕坐标往下转。
Stroke _arc(double x, double y, double radius, double from, double to) => Float32List.fromList([
  for (var i = 0; i <= 24; i++)
    for (final value in [
      x + radius * math.cos((from + (to - from) * i / 24) * math.pi / 180),
      y + radius * math.sin((from + (to - from) * i / 24) * math.pi / 180),
    ])
      value,
]);

List<Stroke> _cat() => [
  _arc(40, 80, 30, -40, -320),
  _arc(120, 80, 30, 0, -360),
  _line([150, 48, 150, 112]),
  _line([200, 10, 200, 100, 206, 110, 218, 112]),
  _line([180, 48, 222, 48]),
];

List<Stroke> _dog() => [
  _arc(40, 80, 30, 0, -360),
  _line([70, 5, 70, 112]),
  _arc(125, 80, 30, -90, -450),
  _arc(210, 80, 30, 0, -360),
  _line([240, 48, 240, 130, 230, 150, 208, 154, 188, 146]),
];

/// 「中」和「人」，每个字占 200 见方。
List<Stroke> _han() => [
  _line([50, 60, 50, 120]),
  _line([50, 60, 150, 60, 150, 120]),
  _line([50, 118, 150, 118]),
  _line([100, 20, 100, 185]),
  _line([300, 25, 296, 80, 275, 135, 235, 180]),
  _line([299, 70, 325, 130, 370, 180]),
];

Float32List _voice(String name) {
  final bytes = File('test/engine/practice_voice/$name.pcm').readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final samples = Float32List(bytes.length ~/ 2);
  for (var i = 0; i < bytes.length ~/ 2; i++) {
    samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return samples;
}

void main() {
  final judge = OnDeviceJudge((name) async => File('assets/practice/$name').readAsBytesSync(), library: _library);
  tearDownAll(judge.close);

  test('reads handwriting against the expected word', () async {
    expect(await judge.ready, isTrue);
    final right = await judge.read(_cat(), ['cat']);
    expect((right!.correct, right.read), (true, 'cat'));
    final wrong = await judge.read(_cat(), ['dog']);
    expect((wrong!.correct, wrong.read), (false, 'cat'));
    expect((await judge.read(_dog(), ['dog']))!.correct, isTrue);
    expect((await judge.read(_dog(), ['dig']))!.correct, isFalse);
    expect((await judge.read(_han(), ['中人']))!.correct, isTrue);
    expect((await judge.read(_han(), ['中大']))!.correct, isFalse);
    // 只点了一下。
    expect(
      (await judge.read(
        [
          _line([5, 5]),
        ],
        ['cat'],
      ))!.correct,
      isFalse,
    );
    // 字表里没有「ệ」：不能一律说写错。
    expect(await judge.read(_cat(), ['Việt']), isNull);
    expect((await judge.read(_cat(), ['Việt', 'cat']))!.correct, isTrue);
    expect((await judge.read(_cat(), ['été']))!.correct, isFalse);
    expect(judge.canRead('Привет'), isFalse);
    expect(judge.canRead('안녕'), isFalse);
  }, skip: _library == null);

  test('hears whether the expected word was said', () async {
    Future<SpeechVerdict> say(String recording, String word) async =>
        (await judge.listen(_voice(recording), word, 'en-US'))!.verdict;
    expect(await say('house', 'house'), SpeechVerdict.good);
    expect(await say('three', 'three'), SpeechVerdict.good);
    expect(await say('house', 'three'), SpeechVerdict.different);
    final near = await judge.listen(_voice('tree'), 'three', 'en-GB');
    expect(near!.verdict, SpeechVerdict.close);
    final off = [
      for (final unit in near.units)
        for (final sound in unit.sounds)
          if (!sound.correct) (sound.symbol, sound.heard),
    ];
    expect(off, [('θ', 't')]);
    // 一点就停、录得太短也有结果。
    for (final length in [0, 100, 800, 32000]) {
      expect((await judge.listen(Float32List(length), 'house', 'en-US'))!.verdict, SpeechVerdict.unheard);
    }
  }, skip: _library == null);

  test('looks up how a word is said, and says so when it cannot', () async {
    final english = await judge.reading('house', 'en-US');
    expect([for (final unit in english!) unit.shown], ['haʊs']);
    expect([for (final unit in (await judge.reading('中午', 'zh-CN'))!) unit.shown], ['zhōng', 'wǔ']);
    Future<List<String>> pinyin(String text, String? hint) async => [
      for (final unit in (await judge.reading(text, 'zh-CN', hint: hint))!) unit.shown,
    ];
    // 只差声调的多音字按卡片上写的读。
    expect(await pinyin('好', 'hào'), ['hào']);
    expect(await pinyin('好', 'hǎo'), ['hǎo']);
    expect(await pinyin('你好', 'ní hǎo'), ['nǐ', 'hǎo']);
    expect(await judge.reading('madrugar', 'es-ES'), isNull);
    expect(await judge.listen(_voice('house'), 'madrugar', 'es-ES'), isNull);
  }, skip: _library == null);

  test('the bundled files are the recorded ones', () {
    final record = jsonDecode(File('tool/practice-models.json').readAsStringSync()) as Map<String, Object?>;
    final bundled = {
      for (final file in Directory('assets/practice').listSync().cast<File>())
        file.uri.pathSegments.last: sha256.convert(file.readAsBytesSync()).toString(),
    };
    expect(bundled, {
      for (final MapEntry(:key, :value) in record.entries) key: (value! as Map<String, Object?>)['sha256'],
    });
  });

  test('leaving the page gives the models back', () async {
    final page = OnDeviceJudge((name) async => File('assets/practice/$name').readAsBytesSync(), library: _library);
    expect((await page.read(_cat(), ['cat']))!.correct, isTrue);
    final unfinished = page.listen(_voice('house'), 'house', 'en-US');
    page.close();
    expect(await unfinished, isNull);
    expect(await page.read(_cat(), ['cat']), isNull);
    // 刚打开就离开。
    final hurried = OnDeviceJudge((name) async => File('assets/practice/$name').readAsBytesSync(), library: _library);
    final asked = hurried.ready;
    hurried.close();
    expect(await asked, isFalse);
  }, skip: _library == null);

  test('without the engine everything is left to the learner', () async {
    final missing = OnDeviceJudge((name) async => Uint8List(0), library: '/nowhere/libonnxruntime.so');
    addTearDown(missing.close);
    expect(await missing.ready, isFalse);
    expect(await missing.read(_cat(), ['cat']), isNull);
    expect(await missing.reading('house', 'en-US'), isNull);
    expect(await missing.listen(Float32List(16000), 'house', 'en-US'), isNull);
  });
}
