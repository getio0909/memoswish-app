import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';

void main() {
  test('historical omitted media fields stay omitted and future quality is unknown', () {
    final old = <String, dynamic>{
      'audio': {'key': 'a.wav', 'url': '', 'mime': 'audio/wav', 'bytes': 1, 'sha256': 'a'},
      'text': 'hello',
      'language': 'en-US',
      'voice': 'default',
      'engine': 'old',
      'duration_ms': 10,
      'words': <dynamic>[],
    };
    expect(TtsTrack.fromJson(old).toJson(), old);
    for (final value in ['native', 'estimated', 'unknown']) {
      final wire = {...old, 'alignment_quality': value};
      expect(TtsTrack.fromJson(wire).toJson(), wire);
    }
    expect(TtsTrack.fromJson({...old, 'alignment_quality': 'future'}).alignmentQuality, AlignmentQuality.unknown);
    expect(TtsTrack.fromJson({...old, 'alignment_quality': null}).toJson(), old);
    final rights = const ContentProvenance(method: 'manual', rights: 'CC-BY-4.0', attribution: 'Artist');
    final declared = {...old, 'provenance': rights.toJson(), 'audio_kind': 'speech'};
    expect(TtsTrack.fromJson(declared).toJson(), declared);
  });
}
