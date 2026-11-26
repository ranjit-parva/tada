import 'dart:typed_data';

/// A decoded WAV file: mono samples in -1..1 and the sample rate.
class WavData {
  const WavData(this.samples, this.sampleRate);

  /// The samples of the first channel, scaled to -1..1.
  final Float32List samples;

  /// Samples per second, for example 44100.
  final int sampleRate;

  /// The length in time.
  Duration get duration =>
      Duration(microseconds: samples.length * 1000000 ~/ sampleRate);
}

/// Decodes a 16-bit PCM WAV (the files tool/make_sounds.py writes). Keeps the first channel
/// of a multi-channel file. Throws [FormatException] on anything else.
WavData decodeWav(ByteData data) {
  String tag(int at) =>
      String.fromCharCodes([for (var i = 0; i < 4; i++) data.getUint8(at + i)]);
  if (data.lengthInBytes < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('not a RIFF/WAVE file');
  }
  int? channels;
  int? rate;
  int? bits;
  var at = 12;
  while (at + 8 <= data.lengthInBytes) {
    final id = tag(at);
    final size = data.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (id == 'fmt ') {
      final format = data.getUint16(body, Endian.little);
      channels = data.getUint16(body + 2, Endian.little);
      rate = data.getUint32(body + 4, Endian.little);
      bits = data.getUint16(body + 14, Endian.little);
      if (format != 1 || bits != 16) {
        throw FormatException(
          'only 16-bit PCM is supported (format $format, $bits bits)',
        );
      }
    } else if (id == 'data') {
      if (channels == null || rate == null) {
        throw const FormatException('data chunk before fmt chunk');
      }
      final end = (body + size).clamp(body, data.lengthInBytes);
      final frames = (end - body) ~/ (2 * channels);
      final samples = Float32List(frames);
      for (var i = 0; i < frames; i++) {
        samples[i] =
            data.getInt16(body + i * 2 * channels, Endian.little) / 32768;
      }
      return WavData(samples, rate);
    }
    at = body + size + (size.isOdd ? 1 : 0);
  }
  throw const FormatException('no data chunk');
}
