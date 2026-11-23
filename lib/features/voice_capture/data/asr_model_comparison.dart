import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../../../core/audio/recording_session.dart';
import 'asr_model_manager.dart';
import 'local_asr_pipeline.dart';
import 'whisper_configuration.dart';

const comparisonModels = {
  'whisper-base-int8': [
    (
      'base-encoder.int8.onnx',
      29120534,
      '0b8fb1304b6109976038efff5ace81720e00386f3ff6b54ee8c75291ca0a1e11',
    ),
    (
      'base-decoder.int8.onnx',
      130672026,
      '9759d217388a01b3a4c7c15533201067b48ae819c4daafc8624e64b9409dc02d',
    ),
    (
      'base-tokens.txt',
      816730,
      'b34b360dbb493e781e479794586d661700670d65564001f23024971d1f2fa126',
    ),
  ],
  'moonshine-base-ar': [
    (
      'encoder_model.ort',
      31326824,
      '68e50ebe0317ce909f098044a5dda2a76e6b86dc882829a317771fbafc5826ae',
    ),
    (
      'decoder_model_merged.ort',
      109424552,
      '8f272cb50818e28ad86bbffc21e1450a4d57155e95f099ca6a236f38f4d9eafb',
    ),
    (
      'tokens.txt',
      549350,
      '2870d843e14c1e187bf1913a521562a63b53933814bd7f2145120468f494a049',
    ),
  ],
};

Future<Map<String, dynamic>> compareModel({
  required String model,
  required String root,
  required RecordedAudio audio,
  required bool preprocess,
}) async {
  final specs = comparisonModels[model]!;
  final timer = Stopwatch()..start();
  final paths = <String>[];
  for (final (name, size, digest) in specs) {
    final file = File('$root/$model/$name');
    if (!await file.exists()) return {'errorCode': 'MODEL_NOT_PROVISIONED'};
    if (await file.length() != size ||
        (await sha256.bind(file.openRead()).first).toString() != digest) {
      return {'errorCode': 'MODEL_INTEGRITY_CHECK_FAILED'};
    }
    paths.add(file.path);
  }
  final config = model == 'whisper-base-int8'
      ? whisperConfiguration(
          encoder: paths[0],
          decoder: paths[1],
          tokens: paths[2],
        )
      : sherpa.OfflineRecognizerConfig(
          feat: const sherpa.FeatureConfig(sampleRate: 16000, featureDim: 80),
          model: sherpa.OfflineModelConfig(
            moonshine: sherpa.OfflineMoonshineModelConfig(
              encoder: paths[0],
              mergedDecoder: paths[1],
            ),
            tokens: paths[2],
            numThreads: 2,
            provider: 'cpu',
            modelType: 'moonshine',
          ),
          decodingMethod: 'greedy_search',
        );
  return _decodeComparison(
    model: model,
    config: config,
    modelFiles: [
      for (final (name, size, digest) in specs)
        {'file': name, 'sizeBytes': size, 'sha256': digest},
    ],
    timer: timer,
    audio: audio,
    preprocess: preprocess,
  );
}

/// Compare only padding, using the same installed model and preprocessor as B.
Future<Map<String, dynamic>> compareTinyWhisperPadding({
  required String modelDirectory,
  required RecordedAudio audio,
  required int tailPaddings,
}) async {
  final timer = Stopwatch()..start();
  final manager = AsrModelManager(
    customModelDirectory: Directory(modelDirectory),
  );
  if (!await manager.verifyModelIntegrity()) {
    return {'errorCode': 'MODEL_INTEGRITY_CHECK_FAILED'};
  }
  return _decodeComparison(
    model: 'whisper-tiny-int8',
    config: whisperConfiguration(
      encoder: '$modelDirectory/tiny-encoder.int8.onnx',
      decoder: '$modelDirectory/tiny-decoder.int8.onnx',
      tokens: '$modelDirectory/tiny-tokens.txt',
      tailPaddings: tailPaddings,
    ),
    modelFiles: [
      for (final spec in AsrModelManager.modelFiles)
        {
          'file': spec.fileName,
          'sizeBytes': spec.expectedSizeBytes,
          'sha256': spec.expectedSha256.toLowerCase(),
        },
    ],
    timer: timer,
    audio: audio,
    preprocess: true,
  );
}

Future<Map<String, dynamic>> _decodeComparison({
  required String model,
  required sherpa.OfflineRecognizerConfig config,
  required List<Map<String, Object>> modelFiles,
  required Stopwatch timer,
  required RecordedAudio audio,
  required bool preprocess,
}) async {
  final rssBefore = ProcessInfo.currentRss;
  try {
    sherpa.initBindings();
    final recognizer = sherpa.OfflineRecognizer(config);
    try {
      final rssLoaded = ProcessInfo.currentRss;
      final result = await const LocalAsrPipeline().transcribe(
        audio: audio,
        preprocessAudio: preprocess,
        modelProvenance: {
          'configuration': config.toJson(),
          'modelFiles': modelFiles,
        },
        decodeChunk: (samples, rate) {
          final stream = recognizer.createStream();
          try {
            stream.acceptWaveform(samples: samples, sampleRate: rate);
            recognizer.decode(stream);
            return recognizer.getResult(stream).text;
          } finally {
            stream.free();
          }
        },
      );
      return {
        ...result.diagnostics,
        'model': model,
        'rawTranscript': result.rawTranscript,
        'postprocessedTranscript': result.transcript,
        'inferenceMs': result.diagnostics['decodeMs'],
        'totalEngineMs': timer.elapsedMilliseconds,
        'rssBeforeLoadBytes': rssBefore,
        'rssAfterLoadBytes': rssLoaded,
        'rssAfterBytes': ProcessInfo.currentRss,
        'errorCode': result.isSuccessful ? null : 'EMPTY_TRANSCRIPT',
      };
    } finally {
      recognizer.free();
    }
  } catch (_) {
    return {'errorCode': 'NATIVE_MODEL_LOAD_OR_DECODE_FAILED'};
  }
}
