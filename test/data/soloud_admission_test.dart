import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/audio/soloud_player.dart';
import 'package:memoswish/domain/ports/audio_track_player.dart';

import '../support/audio_fixtures.dart';
import '../support/fakes.dart';

void main() {
  for (final failure in ['wrong-digest', 'changed-geometry', 'truncated']) {
    test('SoLoud rejects $failure before native allocation or device initialization', () async {
      final dir = await Directory.systemTemp.createTemp('soloud-admission-');
      final file = File('${dir.path}/audio.wav');
      await file.writeAsBytes(failure == 'truncated' ? [1, 2, 3] : pcmWav());
      final clock = FakeClock();
      final player = SoLoudTrackPlayer(scheduler: ManualScheduler(clock));
      try {
        final source = AudioSourceSpec(
          uri: file.uri,
          localPath: file.path,
          assetDigest: failure == 'wrong-digest' ? '0' * 64 : null,
          pcmBudgetBytes: failure == 'changed-geometry' ? 4 : 320,
        );
        await expectLater(
          player.load(source),
          failure == 'changed-geometry' ? throwsStateError : throwsFormatException,
        );
        expect(player.backendReady, isFalse);
        expect(player.decodedBytes, isNull);
      } finally {
        await player.dispose();
        await dir.delete(recursive: true);
      }
    });
  }
}
