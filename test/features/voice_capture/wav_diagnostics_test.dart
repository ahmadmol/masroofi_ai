import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/features/voice_capture/data/wav_diagnostics.dart';
import 'package:masroofi_ai/features/voice_capture/data/audio_preprocessor.dart';
import 'package:masroofi_ai/features/voice_capture/domain/asr_evaluation.dart';
import 'package:masroofi_ai/features/voice_capture/data/whisper_configuration.dart';

Uint8List wav(List<int> samples, {int rate = 16000, int channels = 1}) {
  final bytes = Uint8List(44 + samples.length * 2);
  final data = ByteData.sublistView(bytes);
  void tag(int offset, String value) =>
      bytes.setRange(offset, offset + 4, value.codeUnits);
  tag(0, 'RIFF');
  data.setUint32(4, bytes.length - 8, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, channels, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * channels * 2, Endian.little);
  data.setUint16(32, channels * 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2, samples[i], Endian.little);
  }
  return bytes;
}

void main() {
  test('session WER weights by reference words and counts failed matches', () {
    final summary = summarizeAsrTrials([
      {
        'wordError': asrWordError('واحد', ''),
        'amountsMatch': false,
        'erasMatch': false,
      },
      {
        'wordError': asrWordError('أكل قهوة بنزين', 'أكل قهوة بنزين'),
        'amountsMatch': true,
        'erasMatch': true,
      },
    ]);
    expect(summary['corpusWer'], .25);
    expect(summary['exactAmountMatchRate'], .5);
    expect(summary['exactEraMatchRate'], .5);
    expect(summarizeAsrTrials([])['corpusWer'], isNull);
  });
  test('real RIFF PCM16 boundaries and normalized sample scale', () {
    final inspected = WavInspection.inspect(wav([-32768, 0, 16384, 32767]));
    expect(inspected.samples, [-1, 0, .5, 32767 / 32768]);
    expect(inspected.metrics['durationSeconds'], 4 / 16000);
    expect(inspected.metrics['clippedSamples'], 2);
    expect(inspected.metrics['sampleRate'], 16000);
    expect(inspected.metrics['channels'], 1);
    expect(inspected.metrics['bitsPerSample'], 16);
  });
  test('measures RMS and quiet frames without claiming speech recognition', () {
    final pcm = List.generate(
      32000,
      (i) => i < 16000 ? (i.isEven ? 16384 : -16384) : 0,
    );
    final inspected = WavInspection.inspect(wav(pcm));
    expect(inspected.metrics['rms'], closeTo(math.sqrt(.125), .000001));
    expect(inspected.metrics['lowEnergyFrameRatio'], .5);
    expect(inspected.metrics['trailingLowEnergySeconds'], 1);
    expect(inspected.metrics['dcOffset'], 0);
  });
  test(
    'rejects truncation and mismatched rate/channel rather than reinterpret samples',
    () {
      final bytes = wav([1, 2]);
      expect(
        () => WavInspection.inspect(bytes.sublist(0, bytes.length - 1)),
        throwsFormatException,
      );
      expect(
        WavInspection.inspect(
          wav([1, 2], rate: 48000),
        ).metrics['validForInference'],
        false,
      );
      expect(WavInspection.inspect(wav([1, 2], channels: 2)).samples, isEmpty);
      expect(() => WavInspection.inspect(Uint8List(10)), throwsFormatException);
    },
  );
  test(
    'preprocessor trace covers every retained sample once without mutating input',
    () {
      final samples = Float32List(16000 * 35);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = .1 * math.sin(i / 8);
      }
      final before = Float32List.fromList(samples);
      final result = const AudioPreprocessor().process(
        samples,
        sampleRate: 16000,
      );
      expect(samples, before);
      expect(
        result.chunks.fold<int>(0, (sum, chunk) => sum + chunk.length),
        result.retainedEndSample - result.retainedStartSample,
      );
      expect(result.retainedStartSample, 0);
      expect(result.retainedEndSample, samples.length);
      expect(result.chunks.every((chunk) => chunk.length <= 25 * 16000), true);
    },
  );
  test(
    'legacy text filter demonstrably removes legitimate repeated amounts',
    () {
      const text = 'دفعت خمسين ألف خمسين ألف';
      expect(
        AudioPreprocessor.deduplicateRepetitivePhrases(text),
        'دفعت خمسين ألف',
      );
      // This proves a filter defect, not the cause of the human ASR failure.
    },
  );
  test(
    'verified configuration preserves production Arabic greedy settings',
    () {
      final config = whisperConfiguration(
        encoder: 'encoder',
        decoder: 'decoder',
        tokens: 'tokens',
      );
      expect(config.model.whisper.language, 'ar');
      expect(config.model.whisper.task, 'transcribe');
      expect(config.decodingMethod, 'greedy_search');
      expect(config.feat.sampleRate, 16000);
      expect(config.model.debug, false);
    },
  );
  test('phone WER counts actual deletions and number substitutions', () {
    expect(asrWordError('صرفت عشرين ألف', 'صرفت خمسين ألف')['S'], 1);
    expect(asrWordError('صرفت عشرين ألف', '')['wer'], 1);
    expect(asrWordError('أكل قهوة', 'اكل قهوة')['wer'], 0);
  });
}
