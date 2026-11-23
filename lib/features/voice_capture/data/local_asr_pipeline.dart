import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../../../core/audio/recording_session.dart';
import '../../../core/audio/transcription_result.dart';
import 'audio_preprocessor.dart';
import 'wav_diagnostics.dart';

typedef DecodeAudioChunk = String Function(Float32List samples, int sampleRate);

/// Single audio/ASR path shared by production and diagnostics. No reference,
/// parser, correction rule or example text is accepted by this service.
class LocalAsrPipeline {
  const LocalAsrPipeline();

  Future<TranscriptionResult> transcribe({
    required RecordedAudio audio,
    required DecodeAudioChunk decodeChunk,
    required Map<String, dynamic> modelProvenance,
    bool preprocessAudio = true,
    AudioPreprocessor preprocessor = const AudioPreprocessor(),
  }) async {
    final timer = Stopwatch()..start();
    final file = File(audio.filePath);
    final bytes = await file.readAsBytes();
    final digest = sha256.convert(bytes).toString();
    final inspection = WavInspection.inspect(bytes);
    if (inspection.metrics['validForInference'] != true) {
      throw const FormatException('INVALID_PCM16_MONO_16000_WAV');
    }
    final samples = inspection.samples;
    if (!preprocessAudio && samples.length > 25 * 16000) {
      throw const FormatException('DIRECT_ASR_LIMIT_25_SECONDS');
    }
    final processed = preprocessAudio
        ? preprocessor.process(samples, sampleRate: 16000)
        : null;
    final chunks = processed?.chunks ?? [samples];
    final chunkTexts = <String>[];
    final ranges = <Map<String, dynamic>>[];
    var offset = processed?.retainedStartSample ?? 0;
    final decodeTimer = Stopwatch();
    for (final chunk in chunks) {
      final chunkHash = sha256
          .convert(
            chunk.buffer.asUint8List(chunk.offsetInBytes, chunk.lengthInBytes),
          )
          .toString();
      decodeTimer.start();
      chunkTexts.add(decodeChunk(chunk, 16000));
      decodeTimer.stop();
      ranges.add({
        'startSample': offset,
        'endSampleExclusive': offset + chunk.length,
        'float32Sha256': chunkHash,
      });
      offset += chunk.length;
    }
    decodeTimer.stop();
    // Only joining the independent engine outputs, never removing repetitions.
    final raw = chunkTexts.join(' ').trim();
    if (sha256.convert(await file.readAsBytes()).toString() != digest) {
      throw const FileSystemException('AUDIO_CHANGED_DURING_INFERENCE');
    }
    return TranscriptionResult(
      captureId: audio.captureId,
      transcript: raw,
      rawTranscript: raw,
      segments: chunkTexts,
      engineName: 'sherpa_onnx_whisper_tiny_int8',
      isOnDeviceVerified: true,
      inferenceDurationMs: timer.elapsedMilliseconds,
      diagnostics: {
        'captureId': audio.captureId,
        'audioSha256': digest,
        'pipeline': 'LocalAsrPipeline.v1',
        'decodeMs': decodeTimer.elapsedMilliseconds,
        'preprocessAudio': preprocessAudio,
        'postprocessing':
            'identity; join chunk outputs only; no token deletion or numeric correction',
        'chunkRawTranscripts': chunkTexts,
        'audio': inspection.metrics,
        'retainedStartSample': processed?.retainedStartSample ?? 0,
        'retainedEndSample': processed?.retainedEndSample ?? samples.length,
        'chunks': ranges,
        'originalUnmodified': true,
        ...modelProvenance,
      },
    );
  }
}
