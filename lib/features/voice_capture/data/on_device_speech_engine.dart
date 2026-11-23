import 'dart:io';
import 'dart:isolate';
import 'asr_model_manager.dart';
import 'local_asr_pipeline.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import '../../../core/audio/recording_session.dart';
import '../../../core/audio/transcription_engine.dart';
import '../../../core/audio/transcription_result.dart';
import 'audio_preprocessor.dart';
import 'whisper_configuration.dart';

/// المحرك المحلي الحقيقي للتعرف الصوتي دون إنترنت (On-Device Real Speech Engine)
///
/// مبني على حزمة Sherpa-ONNX ونموذج Whisper المكمم محلياً (INT8):
/// 1. خصوصية مطلقة 100%: الاستدلال الصوتي يتم محلياً على المعالج دون أي اتصال بالإنترنت.
/// 2. فحص صادق وموضوعي لملفات الأوزان والرموز: لا يُعلن حالة `ready` إلا بعد
///    التحقق من وجود ملفات النموذج ونجاح تهيئة المحرك.
/// 3. يدعم قراءة ملفات WAV المسجلة بتردد 16kHz وتحويلها إلى نص عربي.
/// 4. معالجة متقدمة للإشارة: قص الصمت (VAD)، تطبيع السعة (Peak Norm)،
///    وتقسيم التسجيلات الطويلة (> 25 ثانية) لمنع تحذير Sherpa-ONNX وحفظ كافة المقاطع.
class OnDeviceSpeechEngine implements SpeechTranscriptionEngine {
  OnDeviceSpeechEngine({
    this.customTranscriber,
    this.runInWorker = true,
    this.preprocessAudio = true,
    this.modelDirectoryPath,
    this.audioPreprocessor = const AudioPreprocessor(),
  });

  /// دالة تفريغ محلية قابلة للحقن (للاختبارات والـ Spike)
  final Future<TranscriptionResult> Function(RecordedAudio audio)?
  customTranscriber;

  /// مسار مجلد النماذج المخصص إن وُجد
  final String? modelDirectoryPath;

  /// معالج الإشارات الصوتية
  final AudioPreprocessor audioPreprocessor;

  final bool runInWorker;
  final bool preprocessAudio;
  Future<OfflineModelStatus>? _statusProbe;
  Future<void> _inferenceQueue = Future.value();
  bool _isDisposed = false;
  sherpa.OfflineRecognizer? _recognizer;
  Map<String, String>? _recognizerConfig;
  bool _isNativeBindingsInitialized = false;

  @override
  Future<OfflineModelStatus> getStatus() async {
    if (_isDisposed) return OfflineModelStatus.error;

    if (customTranscriber != null) {
      return OfflineModelStatus.ready;
    }

    if (runInWorker) {
      return _statusProbe ??= _probeInWorker().whenComplete(() {
        _statusProbe = null;
      });
    }

    if (_recognizer != null) {
      return OfflineModelStatus.ready;
    }

    try {
      final directory = await _resolveModelDirectory();
      final manager = AsrModelManager(customModelDirectory: directory);
      if (!await manager.hasModelFiles()) {
        return OfflineModelStatus.missingModel;
      }
      if (!await manager.verifyModelIntegrity()) {
        return OfflineModelStatus.invalidModel;
      }
      final loaded = await _initRecognizer(
        encoderPath: manager.fileIn(directory, 'tiny-encoder.int8.onnx').path,
        decoderPath: manager.fileIn(directory, 'tiny-decoder.int8.onnx').path,
        tokensPath: manager.fileIn(directory, 'tiny-tokens.txt').path,
      );

      return loaded ? OfflineModelStatus.ready : OfflineModelStatus.error;
    } catch (_) {
      return OfflineModelStatus.error;
    }
  }

  @override
  Future<TranscriptionResult> transcribe(
    RecordedAudio audio, {
    String localeHint = 'ar-SY',
  }) {
    final job = _inferenceQueue.then((_) => _transcribe(audio));
    _inferenceQueue = job.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return job;
  }

  Future<TranscriptionResult> _transcribe(RecordedAudio audio) async {
    if (_isDisposed) {
      return TranscriptionResult(
        captureId: audio.captureId,
        transcript: '',
        engineName: 'on_device_speech_engine',
        isOnDeviceVerified: true,
        wasOnline: false,
        errorCode: 'ENGINE_DISPOSED',
      );
    }

    // إذا تم تمرير محول مخصص للاختبارات
    if (customTranscriber != null) {
      return await customTranscriber!(audio);
    }

    if (runInWorker) {
      return dispatchSpeechInference(
        (await _resolveModelDirectory()).path,
        audio,
        audioPreprocessor,
        preprocessAudio,
      );
    }

    // فحص وتجهيز النموذج الفعلي
    final status = await getStatus();
    if (status != OfflineModelStatus.ready || _recognizer == null) {
      return TranscriptionResult(
        captureId: audio.captureId,
        transcript: '',
        engineName: 'sherpa_onnx_whisper',
        isOnDeviceVerified: true,
        wasOnline: false,
        errorCode:
            status == OfflineModelStatus.missingModel ||
                status == OfflineModelStatus.invalidModel
            ? 'MODEL_NOT_READY'
            : 'ENGINE_INIT_FAILED',
      );
    }

    // التحقق من وجود ملف الصوت المسجل
    final audioFile = File(audio.filePath);
    if (!audioFile.existsSync() || audioFile.lengthSync() == 0) {
      return TranscriptionResult(
        captureId: audio.captureId,
        transcript: '',
        engineName: 'sherpa_onnx_whisper',
        isOnDeviceVerified: true,
        wasOnline: false,
        errorCode: 'AUDIO_FILE_EMPTY_OR_MISSING',
      );
    }

    try {
      return await const LocalAsrPipeline().transcribe(
        audio: audio,
        preprocessAudio: preprocessAudio,
        preprocessor: audioPreprocessor,
        modelProvenance: {
          'configuration': whisperConfiguration(
            encoder: (_recognizerConfig!['encoder'] as String),
            decoder: (_recognizerConfig!['decoder'] as String),
            tokens: (_recognizerConfig!['tokens'] as String),
          ).toJson(),
          'modelFiles': [
            for (final spec in AsrModelManager.modelFiles)
              {
                'file': spec.fileName,
                'sha256': spec.expectedSha256.toLowerCase(),
                'sizeBytes': spec.expectedSizeBytes,
              },
          ],
        },
        decodeChunk: (samples, sampleRate) {
          final stream = _recognizer!.createStream();
          try {
            stream.acceptWaveform(samples: samples, sampleRate: sampleRate);
            _recognizer!.decode(stream);
            return _recognizer!.getResult(stream).text;
          } finally {
            stream.free();
          }
        },
      );
    } catch (e) {
      return TranscriptionResult(
        captureId: audio.captureId,
        transcript: '',
        engineName: 'sherpa_onnx_whisper',
        isOnDeviceVerified: true,
        wasOnline: false,
        errorCode: 'INFERENCE_FAILED: $e',
      );
    }
  }

  Future<OfflineModelStatus> _probeInWorker() async {
    try {
      final directory = (await _resolveModelDirectory()).path;
      return await dispatchSpeechStatus(directory);
    } catch (_) {
      return OfflineModelStatus.error;
    }
  }

  Future<bool> _initRecognizer({
    required String encoderPath,
    required String decoderPath,
    required String tokensPath,
  }) async {
    if (_recognizer != null) return true;

    try {
      if (!_isNativeBindingsInitialized) {
        sherpa.initBindings();
        _isNativeBindingsInitialized = true;
      }

      final config = whisperConfiguration(
        encoder: encoderPath,
        decoder: decoderPath,
        tokens: tokensPath,
      );

      _recognizer = sherpa.OfflineRecognizer(config);
      _recognizerConfig = {
        'encoder': encoderPath,
        'decoder': decoderPath,
        'tokens': tokensPath,
      };
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Directory> _resolveModelDirectory() async {
    if (modelDirectoryPath != null) return Directory(modelDirectoryPath!);

    final primaryManager = AsrModelManager();
    final primary = await primaryManager.getModelDirectory();
    final primarySized = await primaryManager.isModelInstalled(
      directory: primary,
    );
    final Directory documents;
    try {
      documents = await getApplicationDocumentsDirectory();
    } catch (_) {
      return primary;
    }

    // Older installations may have used the Documents directory.
    final legacy = Directory('${documents.path}/models/arabic_asr');
    if (!await primaryManager.isModelInstalled(directory: legacy)) {
      return primary;
    }
    if (primarySized && await primaryManager.verifyModelIntegrity()) {
      return primary;
    }
    return await AsrModelManager(
          customModelDirectory: legacy,
        ).verifyModelIntegrity()
        ? legacy
        : primary;
  }

  @override
  Future<void> dispose() async {
    _isDisposed = true;
    try {
      _recognizer?.free();
    } catch (_) {}
    _recognizer = null;
  }
}

// Keep isolate closures in top-level functions. A closure inside transcribe can
// capture the engine's shared context, including an unsendable status Future.
Future<TranscriptionResult> dispatchSpeechInference(
  String directory,
  RecordedAudio audio,
  AudioPreprocessor preprocessor,
  bool preprocessAudio,
) => Isolate.run(
  () =>
      transcribeOnNativeWorker(directory, audio, preprocessor, preprocessAudio),
);

Future<TranscriptionResult> transcribeOnNativeWorker(
  String directory,
  RecordedAudio audio,
  AudioPreprocessor preprocessor,
  bool preprocessAudio,
) async {
  final engine = OnDeviceSpeechEngine(
    modelDirectoryPath: directory,
    audioPreprocessor: preprocessor,
    preprocessAudio: preprocessAudio,
    runInWorker: false,
  );
  try {
    return await engine.transcribe(audio);
  } finally {
    await engine.dispose();
  }
}

Future<OfflineModelStatus> dispatchSpeechStatus(String directory) =>
    Isolate.run(() => probeNativeStatus(directory));
Future<OfflineModelStatus> probeNativeStatus(String directory) async {
  final engine = OnDeviceSpeechEngine(
    modelDirectoryPath: directory,
    runInWorker: false,
  );
  try {
    return await engine.getStatus();
  } finally {
    await engine.dispose();
  }
}
