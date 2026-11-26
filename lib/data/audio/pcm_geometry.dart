/// 仅检查整数 PCM RIFF 几何，不解码、不依据 duration hint 申请内存。
library;

import 'dart:io';
import 'dart:typed_data';

import '../../domain/ports/audio_track_player.dart';

class PcmGeometry {
  const PcmGeometry(this.frames, this.channels, this.sampleRate);
  final int frames;
  final int channels;
  final int sampleRate;
  int get decodedBytes => frames * channels * 4;
  Duration get duration => Duration(microseconds: frames * 1000000 ~/ sampleRate);
}

const maxPcmFileBytes = 10 * 1024 * 1024;

Future<PcmGeometry> inspectPcmFile(String path) async {
  final file = await File(path).open();
  try {
    return await _inspect(await file.length(), (offset, count) async {
      await file.setPosition(offset);
      return file.read(count);
    });
  } finally {
    await file.close();
  }
}

Future<PcmGeometry> inspectPcmBytes(Uint8List bytes) =>
    _inspect(bytes.length, (offset, count) async => Uint8List.sublistView(bytes, offset, offset + count));

Future<int> inspectAudioPayload(AudioSourceSpec source, {required bool desktop}) async {
  final path = source.localPath;
  if (path == null) throw StateError('Audio requires a verified local asset');
  try {
    return (await inspectPcmFile(path)).decodedBytes;
  } on FormatException {
    if (desktop) rethrow;
    // 旧移动格式仍经 just_audio；不推断其解码字节，预留完整单资源保守额度。
    return 32 * 1024 * 1024;
  }
}

Future<PcmGeometry> _inspect(int length, Future<Uint8List> Function(int, int) read) async {
  Never invalid() => throw const FormatException('Unsupported or malformed integer PCM WAV');
  if (length < 44 || length > maxPcmFileBytes) invalid();
  Future<ByteData> at(int offset, int count) async {
    if (offset < 0 || count < 0 || offset + count > length) invalid();
    final bytes = await read(offset, count);
    if (bytes.length != count) invalid();
    return ByteData.sublistView(bytes);
  }

  final header = await at(0, 12);
  if (header.getUint32(0) != 0x52494646 ||
      header.getUint32(8) != 0x57415645 ||
      header.getUint32(4, Endian.little) + 8 != length) {
    invalid();
  }
  int? channels, rate, bits, dataSize;
  var pos = 12;
  var chunks = 0;
  while (pos < length) {
    if (++chunks > 4096) invalid();
    final h = await at(pos, 8);
    final size = h.getUint32(4, Endian.little);
    final body = pos + 8;
    final end = body + size;
    if (end + (size & 1) > length) invalid();
    switch (h.getUint32(0)) {
      case 0x666d7420:
        if (channels != null || dataSize != null || (size != 16 && size != 40)) invalid();
        final f = await at(body, size);
        channels = f.getUint16(2, Endian.little);
        rate = f.getUint32(4, Endian.little);
        bits = f.getUint16(14, Endian.little);
        final format = f.getUint16(0, Endian.little);
        if (size == 16 ? format != 1 : format != 0xfffe) invalid();
        if (channels < 1 ||
            channels > 2 ||
            rate < 8000 ||
            rate > 96000 ||
            ![8, 16, 24, 32].contains(bits) ||
            f.getUint16(12, Endian.little) != channels * (bits ~/ 8) ||
            f.getUint32(8, Endian.little) != rate * channels * (bits ~/ 8)) {
          invalid();
        }
        if (size == 40) {
          final mask = f.getUint32(20, Endian.little);
          const guid = [1, 0, 0, 0, 0, 0, 16, 0, 128, 0, 0, 170, 0, 56, 155, 113];
          if (f.getUint16(16, Endian.little) != 22 ||
              f.getUint16(18, Endian.little) != bits ||
              !(channels == 1 ? [0, 1, 4] : [0, 3]).contains(mask)) {
            invalid();
          }
          for (var i = 0; i < guid.length; i++) {
            if (f.getUint8(24 + i) != guid[i]) invalid();
          }
        }
      case 0x64617461:
        if (dataSize != null || channels == null) invalid();
        dataSize = size;
      case 0x4a554e4b:
        break;
      default:
        // 不把其他解码器可解释的块交给原生层；这是播放允许列表，不是通用 WAV 解析器。
        invalid();
    }
    pos = end + (size & 1);
  }
  if (channels == null || bits == null || rate == null || dataSize == null || dataSize == 0) invalid();
  final block = channels * (bits ~/ 8);
  if (dataSize % block != 0) invalid();
  final frames = dataSize ~/ block;
  if (frames > rate * 300 || frames * channels * 4 > 32 * 1024 * 1024) invalid();
  return PcmGeometry(frames, channels, rate);
}
