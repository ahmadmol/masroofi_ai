import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import '../../../core/audio/recording_session.dart';
import 'on_device_speech_engine.dart';
import 'asr_model_comparison.dart';
import 'wav_diagnostics.dart';

Future<Map<String, dynamic>> dispatchAsrDiagnosis(
  String wavPath,
  String modelDir,
  String captureId,
) =>
    Isolate.run(() => runAsrDiagnosis(wavPath, modelDir, captureId: captureId));

/// All three cases use the production engine and shared LocalAsrPipeline.
/// No reference text is accepted here. Call on an isolate; results stay on phone.
Future<Map<String, dynamic>> runAsrDiagnosis(
  String wavPath,
  String modelDir, {
  String? captureId,
}) async {
  final file = File(wavPath);
  final bytes = await file.readAsBytes();
  final inspection = WavInspection.inspect(bytes);
  final id =
      captureId ?? file.parent.uri.pathSegments.where((s) => s.isNotEmpty).last;
  final digest = sha256.convert(bytes).toString();
  final report = <String, dynamic>{
    'gate': 'BLOCKED_ASR_ACCURACY',
    'capturedAtUtc': DateTime.now().toUtc().toIso8601String(),
    'source': 'physical_android_microphone',
    'captureId': id,
    'audioSha256': digest,
    'audio': inspection.metrics,
    'sherpaPackage': '2.0.1',
    'cases': <String, dynamic>{},
  };
  if (inspection.metrics['validForInference'] != true ||
      inspection.samples.length > 25 * 16000) {
    report['errorCode'] =
        'ABC_REQUIRES_VALID_PCM16_MONO_16KHZ_WAV_AT_MOST_25_SECONDS';
    return report;
  }
  final audio = RecordedAudio(
    captureId: id,
    filePath: wavPath,
    duration: Duration(
      microseconds: inspection.samples.length * 1000000 ~/ 16000,
    ),
    fileSizeBytes: bytes.length,
    format: 'wav',
  );
  final cases = report['cases'] as Map<String, dynamic>;
  for (final key in ['A', 'B', 'C']) {
    final engine = OnDeviceSpeechEngine(
      modelDirectoryPath: modelDir,
      preprocessAudio: key != 'A',
      // C invokes precisely the same public worker path as production.
      runInWorker: key == 'C',
    );
    final timer = Stopwatch()..start();
    try {
      final result = await engine.transcribe(audio);
      cases[key] = {
        'description': key == 'A'
            ? 'Shared engine, original WAV without audio preprocessing'
            : key == 'B'
            ? 'Shared engine, production AudioPreprocessor, direct native worker'
            : 'Actual OnDeviceSpeechEngine.transcribe default production worker path',
        'captureId': result.captureId,
        'rawTranscript': result.rawTranscript ?? result.transcript,
        'postprocessedTranscript': result.transcript,
        'postprocessing': result.diagnostics['postprocessing'],
        'errorCode': result.errorCode,
        'totalEngineMs': timer.elapsedMilliseconds,
        'inferenceMs': result.diagnostics['decodeMs'],
        'rssAfterBytes': ProcessInfo.currentRss,
        ...result.diagnostics,
      };
    } finally {
      await engine.dispose();
    }
  }
  final b = cases['B'] as Map<String, dynamic>;
  final c = cases['C'] as Map<String, dynamic>;
  report['productionParity'] = {
    'sameCaptureId': cases.values.every((value) => value['captureId'] == id),
    'sameWavSha256': cases.values.every(
      (value) => value['audioSha256'] == digest,
    ),
    'sameModelFiles':
        cases.values.every(
          (value) =>
              jsonEncode(value['modelFiles']) == jsonEncode(b['modelFiles']),
        ) &&
        b['modelFiles'] != null,
    'sameConfiguration':
        cases.values.every(
          (value) =>
              jsonEncode(value['configuration']) ==
              jsonEncode(b['configuration']),
        ) &&
        b['configuration'] != null,
    'sameProcessedSamplesAndChunks':
        jsonEncode(b['chunks']) == jsonEncode(c['chunks']) &&
        b['chunks'] != null,
    'bRawEqualsProductionRaw':
        b['rawTranscript'] == c['rawTranscript'] &&
        b['errorCode'] == null &&
        c['errorCode'] == null,
    'productionDisplayEqualsEngineOutput':
        c['errorCode'] == null &&
        (c['rawTranscript'] as String? ?? '').trim().isNotEmpty &&
        c['rawTranscript'] == c['postprocessedTranscript'],
    'originalUnmodified':
        sha256.convert(await file.readAsBytes()).toString() == digest,
  };
  if (const bool.fromEnvironment('MASROOFI_ASR_PADDING_QA')) {
    for (final padding in [300, 3000]) {
      cases['whisper-tiny-int8/tail-$padding'] =
          await compareTinyWhisperPadding(
            modelDirectory: modelDir,
            audio: audio,
            tailPaddings: padding,
          );
    }
  }
  final benchmarkDirectory = Directory(
    modelDir,
  ).parent.uri.resolve('asr_bench/').toFilePath();
  for (final model in comparisonModels.keys) {
    for (final preprocess in [false, true]) {
      final mode = preprocess ? 'processed' : 'original';
      final result = await compareModel(
        model: model,
        root: benchmarkDirectory,
        audio: audio,
        preprocess: preprocess,
      );
      cases['$model/$mode'] =
          result['audioSha256'] != null && result['audioSha256'] != digest
          ? {'errorCode': 'WAV_HASH_MISMATCH'}
          : result;
    }
  }
  report['processMaxRssBytes'] = ProcessInfo.maxRss;
  report['memoryScope'] =
      'whole Android process, not model-specific allocation';
  return report;
}
