import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/audio/pcm_geometry.dart';
import 'package:memoswish/domain/ports/audio_track_player.dart';

import '../support/audio_fixtures.dart';

void main() {
  test('all P3.5 integer widths and channels derive bytes from geometry, not duration hints', () async {
    for (final channels in [1, 2]) {
      for (final bits in [8, 16, 24, 32]) {
        final geometry = await inspectPcmBytes(pcmWav(channels: channels, bits: bits));
        expect(geometry.frames, 80);
        expect(geometry.decodedBytes, 80 * channels * 4);
        expect(geometry.duration.inMilliseconds, 10);
      }
    }
  });
  final hostile = <String, void Function(Uint8List)>{
    'truncated RIFF length': (b) => ByteData.sublistView(b).setUint32(4, b.length, Endian.little),
    'oversized data': (b) => ByteData.sublistView(b).setUint32(40, 0xffffffff, Endian.little),
    'empty data': (b) => ByteData.sublistView(b).setUint32(40, 0, Endian.little),
    'float PCM': (b) => ByteData.sublistView(b).setUint16(20, 3, Endian.little),
    'huge channel count': (b) => ByteData.sublistView(b).setUint16(22, 65535, Endian.little),
    'zero rate': (b) => ByteData.sublistView(b).setUint32(24, 0, Endian.little),
    'misleading byte rate': (b) => ByteData.sublistView(b).setUint32(28, 1, Endian.little),
    'wrong block alignment': (b) => ByteData.sublistView(b).setUint16(32, 1, Endian.little),
    'unsupported bits': (b) => ByteData.sublistView(b).setUint16(34, 64, Endian.little),
    'non-integral frame': (b) => ByteData.sublistView(b).setUint32(40, 159, Endian.little),
    'unknown native-interpreted chunk': (b) => ByteData.sublistView(b).setUint32(36, 0x736d706c),
    'short fmt': (b) => ByteData.sublistView(b).setUint32(16, 8, Endian.little),
    'duplicate fmt': (b) => ByteData.sublistView(b).setUint32(36, 0x666d7420),
    'bad RIFF signature': (b) => b[0] = 0,
  };
  for (final entry in hostile.entries) {
    test('reject ${entry.key} before backend allocation', () async {
      final bytes = pcmWav();
      entry.value(bytes);
      await expectLater(inspectPcmBytes(bytes), throwsFormatException);
    });
  }
  test('oversized sparse file, deleted file and legacy codecs fail desktop admission', () async {
    final dir = await Directory.systemTemp.createTemp('pcm-geometry-');
    try {
      final file = File('${dir.path}/asset');
      final handle = await file.open(mode: FileMode.write);
      await handle.truncate(maxPcmFileBytes + 1);
      await handle.close();
      await expectLater(inspectPcmFile(file.path), throwsFormatException);
      await file.writeAsBytes([0x49, 0x44, 0x33]);
      final source = AudioSourceSpec(
        uri: Uri.parse('https://unused.example'),
        localPath: file.path,
        durationHint: const Duration(microseconds: 1),
      );
      await expectLater(inspectAudioPayload(source, desktop: true), throwsFormatException);
      expect(await inspectAudioPayload(source, desktop: false), 32 * 1024 * 1024);
      await file.delete();
      await expectLater(inspectPcmFile(file.path), throwsA(isA<FileSystemException>()));
    } finally {
      await dir.delete(recursive: true);
    }
  });
  test('PCM8 expansion cannot exceed 32 MiB even inside a small encoded file', () async {
    await expectLater(inspectPcmBytes(pcmWav(frames: 9 * 1024 * 1024, bits: 8, rate: 96000)), throwsFormatException);
  });
}
