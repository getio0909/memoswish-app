/// 听写和跟读的判断，全部在手机上完成：笔迹和录音只在内存里，用完即丢。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../core/logging.dart';
import 'handwriting.dart';
import 'onnx_runtime.dart';
import 'speech.dart';
import 'speech_target.dart';

export 'handwriting.dart' show Stroke, WritingResult, WritingScript, writtenForm;
export 'speech.dart' show SoundResult, SpeechResult, SpeechVerdict, SpokenResult;
export 'speech_target.dart' show SpeechLanguage;

/// 读取随 App 打包的文件。
typedef PracticeAssets = Future<Uint8List> Function(String name);

abstract interface class PracticeJudge {
  /// 这部手机能不能认字和听音；不能时由学习者自己对照。
  Future<bool> get ready;

  /// 这个词写出来能不能认。
  bool canRead(String answer);

  Future<WritingResult?> read(List<Stroke> strokes, List<String> answers);

  /// 要读的词的读音；不是英语或普通话、或有词典里没有的词时返回 null。
  Future<List<({String text, String shown})>?> reading(String text, String language, {String? hint});

  /// [samples] 是 16 kHz 单声道录音。
  Future<SpeechResult?> listen(Float32List samples, String text, String language, {String? hint});

  void close();
}

/// 模型在单独的线程里加载和计算，第一次用到时才启动。
class OnDeviceJudge implements PracticeJudge {
  OnDeviceJudge(this._assets, {String? library}) : _library = library;

  static const _log = Logger('practice');

  final PracticeAssets _assets;
  final String? _library;
  final _waiting = <int, Completer<Object?>>{};
  ReceivePort? _answers;
  Isolate? _worker;
  Future<SendPort?>? _starting;
  Completer<SendPort?>? _port;
  int _next = 0;
  bool _closed = false;

  static const _files = [
    'writing.onnx',
    'writing.txt.gz',
    'speech-encoder.onnx',
    'speech-decoder.onnx',
    'speech-joiner.onnx',
    'speech.json.gz',
    'english.txt.gz',
    'pinyin.txt.gz',
  ];

  Future<SendPort?> _start() => _starting ??= () async {
    final answers = _answers = ReceivePort();
    final port = _port = Completer<SendPort?>();
    answers.listen((message) {
      switch (message) {
        case final SendPort send:
          port.complete(send);
        case (final int id, final Object? value):
          _waiting.remove(id)?.complete(value);
        case null || List<Object?>():
          // 线程退出：没有答完的一律按不能判断处理。
          final started = port.isCompleted;
          _stop();
          // 核对途中出错时，下一次重新启动；一开始就打不开的不再试。
          if (started) _starting = null;
      }
    });
    try {
      final files = <String, TransferableTypedData>{};
      // 没有运行库的手机不必把模型读进内存。
      if (_library != null || Platform.isAndroid) {
        for (final name in _files) {
          files[name] = TransferableTypedData.fromList([await _assets(name)]);
        }
      }
      if (_closed) return null;
      final worker = await Isolate.spawn(
        _work,
        (port: answers.sendPort, library: _library, files: files),
        onExit: answers.sendPort,
        onError: answers.sendPort,
        debugName: 'practice',
      );
      // 还没有加载模型，直接停掉就行。
      if (_closed) worker.kill();
      _worker = worker;
      return await port.future;
    } catch (error, stack) {
      _log.warning('Practice models could not be loaded', error, stack);
      _stop();
      return null;
    }
  }();

  Future<T?> _ask<T>(Object request) async {
    final port = await _start();
    if (port == null || _closed || _answers == null) return null;
    final id = _next++;
    final answer = Completer<Object?>();
    _waiting[id] = answer;
    port.send((id, request));
    return await answer.future as T?;
  }

  @override
  Future<bool> get ready async => await _start() != null;

  @override
  bool canRead(String answer) => WritingScript.of(answer) != null;

  @override
  Future<WritingResult?> read(List<Stroke> strokes, List<String> answers) => _ask((strokes: strokes, answers: answers));

  @override
  Future<List<({String text, String shown})>?> reading(String text, String language, {String? hint}) =>
      _ask((text: text, language: language, hint: hint));

  @override
  Future<SpeechResult?> listen(Float32List samples, String text, String language, {String? hint}) =>
      _ask((samples: samples, text: text, language: language, hint: hint));

  void _stop() {
    if (_port case final port? when !port.isCompleted) port.complete(null);
    _worker?.kill();
    _worker = null;
    _answers?.close();
    _answers = null;
    for (final answer in _waiting.values) {
      answer.complete(null);
    }
    _waiting.clear();
  }

  @override
  void close() {
    _closed = true;
    // 模型占的内存不归 Dart 管，要让线程自己释放，不能直接停掉它。
    if (_port case final port? when port.isCompleted && _worker != null) {
      _worker = null;
      unawaited(port.future.then((port) => port?.send(null)));
    }
    _stop();
  }
}

typedef _Setup = ({SendPort port, String? library, Map<String, TransferableTypedData> files});

void _work(_Setup setup) {
  final runtime = setup.files.isEmpty ? null : OnnxRuntime.open(setup.library);
  if (runtime == null) return;
  Uint8List file(String name) => setup.files[name]!.materialize().asUint8List();
  String text(String name) => utf8.decode(gzip.decode(file(name)));

  // 听写和跟读各用各的模型，用到哪个才加载哪个。
  late final writing = HandwritingReader(runtime, file('writing.onnx'), text('writing.txt.gz'));
  late final lexicon = SpeechLexicon(english: text('english.txt.gz'), pinyin: text('pinyin.txt.gz'));
  late final speech = () {
    final layout = jsonDecode(text('speech.json.gz')) as Map<String, Object?>;
    return SpeechListener(
      runtime,
      encoder: file('speech-encoder.onnx'),
      decoder: file('speech-decoder.onnx'),
      joiner: file('speech-joiner.onnx'),
      tokens: (layout['tokens']! as List).cast(),
      states: [
        for (final state in (layout['states']! as List).cast<List<Object?>>())
          (name: state[0]! as String, integer: state[1] == 'i64', shape: (state[2]! as List).cast<int>()),
      ],
    );
  }();
  SpokenTarget? target(String text, String language, String? hint) => switch (SpeechLanguage.of(language)) {
    null => null,
    final language => lexicon.target(text, language, pinyin: hint),
  };

  final requests = ReceivePort();
  requests.listen((message) {
    if (message == null) {
      runtime.close();
      requests.close();
      return;
    }
    final (id, request) = message as (int, Object);
    Object? answer;
    try {
      answer = switch (request) {
        (strokes: final List<Stroke> strokes, answers: final List<String> answers) => writing.check(strokes, answers),
        (text: final String text, language: final String language, hint: final String? hint) => target(
          text,
          language,
          hint,
        )?.units.map((unit) => (text: unit.text, shown: unit.readings.first.shown)).toList(),
        (
          samples: final Float32List samples,
          text: final String text,
          language: final String language,
          hint: final String? hint,
        ) =>
          switch (target(text, language, hint)) {
            null => null,
            final target => speech.check(samples, target),
          },
        _ => null,
      };
    } on OnnxException {
      // 当作这次没法判断，界面让学习者自己对照。
      answer = null;
    }
    setup.port.send((id, answer));
  });
  setup.port.send(requests.sendPort);
}
