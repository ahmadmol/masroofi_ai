import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// The existing production settings, made explicit for repeatable A/B/C diagnosis.
sherpa.OfflineRecognizerConfig whisperConfiguration({
  required String encoder,
  required String decoder,
  required String tokens,
  int tailPaddings = 1000,
}) => sherpa.OfflineRecognizerConfig(
  feat: const sherpa.FeatureConfig(sampleRate: 16000, featureDim: 80),
  model: sherpa.OfflineModelConfig(
    whisper: sherpa.OfflineWhisperModelConfig(
      encoder: encoder,
      decoder: decoder,
      language: 'ar',
      task: 'transcribe',
      tailPaddings: tailPaddings,
    ),
    tokens: tokens,
    numThreads: 2,
    modelType: 'whisper',
    provider: 'cpu',
    debug: false,
  ),
  decodingMethod: 'greedy_search',
);
