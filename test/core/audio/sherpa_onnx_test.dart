import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

void main() {
  test('Sherpa ONNX classes exist and model files exist', () {
    final modelDir = Directory('models/arabic_asr');
    final encoderFile = File('${modelDir.path}/tiny-encoder.int8.onnx');
    final decoderFile = File('${modelDir.path}/tiny-decoder.int8.onnx');
    final tokensFile = File('${modelDir.path}/tiny-tokens.txt');

    expect(encoderFile.existsSync(), isTrue);
    expect(decoderFile.existsSync(), isTrue);
    expect(tokensFile.existsSync(), isTrue);

    expect(sherpa.OfflineRecognizerConfig, isNotNull);
    expect(sherpa.OfflineModelConfig, isNotNull);
    expect(sherpa.OfflineWhisperModelConfig, isNotNull);
  });
}
