import 'dart:math' as math;
import 'dart:typed_data';

/// Runs on the phone. No samples, audio bytes, or transcript are logged/exported.
class WavInspection {
  WavInspection(this.metrics, this.samples);
  final Map<String, dynamic> metrics;
  final Float32List samples;

  static WavInspection inspect(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    String tag(int offset) =>
        String.fromCharCodes(bytes.sublist(offset, offset + 4));
    if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
      throw const FormatException('INVALID_RIFF_WAVE');
    }
    int? format, channels, rate, byteRate, align, bits, audioOffset, audioSize;
    for (var offset = 12; offset + 8 <= bytes.length;) {
      final size = data.getUint32(offset + 4, Endian.little);
      final start = offset + 8;
      if (start + size > bytes.length) {
        throw const FormatException('TRUNCATED_WAV_CHUNK');
      }
      if (tag(offset) == 'fmt ') {
        if (size < 16) throw const FormatException('INVALID_FMT');
        format = data.getUint16(start, Endian.little);
        channels = data.getUint16(start + 2, Endian.little);
        rate = data.getUint32(start + 4, Endian.little);
        byteRate = data.getUint32(start + 8, Endian.little);
        align = data.getUint16(start + 12, Endian.little);
        bits = data.getUint16(start + 14, Endian.little);
      } else if (tag(offset) == 'data') {
        if (audioOffset != null) {
          throw const FormatException('MULTIPLE_DATA_CHUNKS');
        }
        audioOffset = start;
        audioSize = size;
      }
      offset = start + size + (size.isOdd ? 1 : 0);
    }
    final metadata = <String, dynamic>{
      'fileBytes': bytes.length,
      'riffDeclaredBytes': data.getUint32(4, Endian.little) + 8,
      'formatCode': format,
      'encoding': format == 1 ? 'PCM signed little-endian' : 'unsupported',
      'sampleRate': rate,
      'channels': channels,
      'bitsPerSample': bits,
      'blockAlign': align,
      'byteRate': byteRate,
      'dataBytes': audioSize,
    };
    if (format != 1 ||
        channels != 1 ||
        bits != 16 ||
        rate != 16000 ||
        align != 2 ||
        byteRate != 32000 ||
        audioOffset == null ||
        audioSize == null ||
        audioSize == 0 ||
        audioSize % 2 != 0 ||
        metadata['riffDeclaredBytes'] != bytes.length) {
      metadata['validForInference'] = false;
      return WavInspection(metadata, Float32List(0));
    }
    final samples = Float32List(audioSize ~/ 2);
    for (var i = 0; i < samples.length; i++) {
      samples[i] = data.getInt16(audioOffset + i * 2, Endian.little) / 32768.0;
    }
    metadata.addAll(signalMetrics(samples, rate!));
    metadata['validForInference'] = true;
    return WavInspection(metadata, samples);
  }

  static Map<String, dynamic> signalMetrics(Float32List samples, int rate) {
    var sum = 0.0, sumSquares = 0.0, peak = 0.0;
    var clipped = 0, quietFrames = 0, frames = 0;
    var firstActive = -1, lastActive = -1;
    final frameLength = math.max(1, (rate * .02).round());
    for (var start = 0; start < samples.length; start += frameLength) {
      final end = math.min(samples.length, start + frameLength);
      var energy = 0.0;
      for (var i = start; i < end; i++) {
        final value = samples[i];
        sum += value;
        sumSquares += value * value;
        energy += value * value;
        peak = math.max(peak, value.abs());
        if (value.abs() >= 32760 / 32768) clipped++;
      }
      frames++;
      if (math.sqrt(energy / (end - start)) < .012) {
        quietFrames++;
      } else {
        if (firstActive == -1) firstActive = start;
        lastActive = end;
      }
    }
    final count = samples.length;
    return {
      'sampleCount': count,
      'durationSeconds': count / rate,
      'rms': count == 0 ? 0.0 : math.sqrt(sumSquares / count),
      'peak': peak,
      'dcOffset': count == 0 ? 0.0 : sum / count,
      'clippedSamples': clipped,
      'clippingRatio': count == 0 ? 0.0 : clipped / count,
      'lowEnergyFrameRatio': frames == 0 ? 1.0 : quietFrames / frames,
      'energyThresholdRms': .012,
      'energyFrameMs': 20,
      'leadingLowEnergySeconds': firstActive == -1
          ? count / rate
          : firstActive / rate,
      'trailingLowEnergySeconds': lastActive == -1
          ? count / rate
          : (count - lastActive) / rate,
      'speechBoundaryIntegrity':
          'requires human listening; energy is not speech detection',
      'distortionAssessment':
          'clipping/DC metrics only; requires human listening',
    };
  }
}
