import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/audio/recording_session.dart';
import 'package:masroofi_ai/features/voice_capture/data/local_asr_pipeline.dart';
import 'wav_diagnostics_test.dart' as fixtures;

void main() {
  late Directory directory;
  late File file;
  late RecordedAudio audio;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('asr_parity_test_');
    file = File('${directory.path}/recording.wav');
    file.writeAsBytesSync(
      fixtures.wav(
        List.generate(
          32000,
          (i) => i < 4000 || i > 28000 ? 0 : (i.isEven ? 10000 : -10000),
        ),
      ),
    );
    audio = RecordedAudio(
      captureId: 'test_capture',
      filePath: file.path,
      duration: const Duration(seconds: 2),
      fileSizeBytes: file.lengthSync(),
      format: 'wav',
    );
  });
  tearDown(() => directory.deleteSync(recursive: true));
  test(
    'direct decoding sees both WAV boundaries and chunking covers every retained sample',
    () async {
      final short = List<int>.generate(16000, (i) => i.isEven ? 11000 : -11000);
      file.writeAsBytesSync(fixtures.wav(short));
      await const LocalAsrPipeline().transcribe(
        audio: audio,
        preprocessAudio: false,
        modelProvenance: const {},
        decodeChunk: (samples, rate) {
          expect(rate, 16000);
          expect(samples, short.map((value) => value / 32768));
          return 'اختبار';
        },
      );
      final long = List<int>.generate(
        30 * 16000,
        (i) => i.isEven ? 11000 : -11000,
      );
      file.writeAsBytesSync(fixtures.wav(long));
      final savedBytes = file.readAsBytesSync();
      var consumed = 0;
      var calls = 0;
      final result = await const LocalAsrPipeline().transcribe(
        audio: audio,
        modelProvenance: const {},
        decodeChunk: (samples, rate) {
          calls++;
          expect(samples.length, lessThanOrEqualTo(25 * rate));
          for (final sample in samples) {
            if (sample.isNegative != long[consumed++].isNegative) {
              fail('Unexpected sample order or chunk boundary');
            }
          }
          return 'اختبار';
        },
      );
      expect(calls, greaterThan(1));
      expect(consumed, long.length);
      expect(result.diagnostics['retainedStartSample'], 0);
      expect(result.diagnostics['retainedEndSample'], long.length);
      expect(file.readAsBytesSync(), savedBytes);
    },
  );
  test(
    'original and processed branches preserve ID, WAV, raw words and repeated amounts',
    () async {
      const text = 'دفعت خمسين ألف خمسين ألف وألفين';
      final original = file.readAsBytesSync();
      final results = [];
      for (final processed in [false, true, true]) {
        results.add(
          await const LocalAsrPipeline().transcribe(
            audio: audio,
            preprocessAudio: processed,
            modelProvenance: {'testDouble': true},
            decodeChunk: (samples, rate) {
              expect(rate, 16000);
              expect(samples, isNotEmpty);
              return text;
            },
          ),
        );
      }
      for (final result in results) {
        expect(result.captureId, audio.captureId);
        expect(result.transcript, text);
        expect(result.rawTranscript, text);
        expect(
          result.diagnostics['audioSha256'],
          results[0].diagnostics['audioSha256'],
        );
        expect(result.diagnostics['originalUnmodified'], isTrue);
      }
      expect(
        results[1].diagnostics['chunks'],
        results[2].diagnostics['chunks'],
      );
      expect(file.readAsBytesSync(), original);
    },
  );
  test('a changed WAV cannot produce a trusted transcript', () async {
    await expectLater(
      const LocalAsrPipeline().transcribe(
        audio: audio,
        modelProvenance: {'testDouble': true},
        decodeChunk: (_, _) {
          file.writeAsBytesSync([0, 1, 2]);
          return 'irrelevant';
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
  });
  test('invalid sample rate is rejected before any decode', () async {
    file.writeAsBytesSync(fixtures.wav([1000, 2000], rate: 44100));
    var calls = 0;
    await expectLater(
      const LocalAsrPipeline().transcribe(
        audio: audio,
        modelProvenance: {'testDouble': true},
        decodeChunk: (_, _) {
          calls++;
          return '';
        },
      ),
      throwsA(isA<FormatException>()),
    );
    expect(calls, 0);
  });
}
