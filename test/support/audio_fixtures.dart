import 'dart:typed_data';

Uint8List pcmWav({int frames = 80, int channels = 1, int bits = 16, int rate = 8000}) {
  final size = frames * channels * (bits ~/ 8);
  final out = Uint8List(44 + size + (size & 1));
  final data = ByteData.sublistView(out);
  data.setUint32(0, 0x52494646);
  data.setUint32(4, out.length - 8, Endian.little);
  data.setUint32(8, 0x57415645);
  data.setUint32(12, 0x666d7420);
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, channels, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * channels * (bits ~/ 8), Endian.little);
  data.setUint16(32, channels * (bits ~/ 8), Endian.little);
  data.setUint16(34, bits, Endian.little);
  data.setUint32(36, 0x64617461);
  data.setUint32(40, size, Endian.little);
  return out;
}
