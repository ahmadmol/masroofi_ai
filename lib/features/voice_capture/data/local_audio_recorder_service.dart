import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:path/path.dart' as p;
import '../../../core/audio/audio_capture_failure.dart';
import '../../../core/audio/audio_recorder_service.dart';
import '../../../core/audio/microphone_permission_status.dart';
import '../../../core/audio/recording_session.dart';
import '../../../core/storage/app_directories.dart';

/// تطبيق محلي لخدمة تسجيل الصوت باستخدام حزمة record والتخزين الخاص
class LocalAudioRecorderService implements AudioRecorderService {
  LocalAudioRecorderService({
    AudioRecorder? audioRecorder,
    Future<Directory> Function()? supportDirectory,
    this.retainCompletedAudio = false,
  }) : _audioRecorder = audioRecorder ?? AudioRecorder(),
       _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  final AudioRecorder _audioRecorder;
  final bool retainCompletedAudio;
  final Future<Directory> Function() _supportDirectory;
  RecordingSession? _currentSession;
  String? _lastRecordedFilePath;
  StreamSubscription<Amplitude>? _amplitudeSubscription;
  final StreamController<double> _amplitudeController =
      StreamController<double>.broadcast();

  @override
  Stream<double> get amplitudeStream => _amplitudeController.stream;

  @override
  Future<MicrophonePermissionStatus> checkPermission() async {
    try {
      final hasPerm = await _audioRecorder.hasPermission(request: false);
      return hasPerm
          ? MicrophonePermissionStatus.granted
          : MicrophonePermissionStatus.undetermined;
    } catch (_) {
      return MicrophonePermissionStatus.denied;
    }
  }

  @override
  Future<MicrophonePermissionStatus> requestPermissionOnUserAction() async {
    try {
      final granted = await _audioRecorder.hasPermission();
      return granted
          ? MicrophonePermissionStatus.granted
          : MicrophonePermissionStatus.denied;
    } catch (_) {
      return MicrophonePermissionStatus.denied;
    }
  }

  @override
  Future<RecordingSession> startCapture({required String captureId}) async {
    final cleanCaptureId = captureId.trim();
    if (cleanCaptureId.isEmpty) {
      throw const RecorderInitializationFailure('معرف الجلسة captureId مطلوب');
    }
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(cleanCaptureId)) {
      throw const RecorderInitializationFailure('معرف الجلسة غير صالح');
    }

    if (await _audioRecorder.isRecording()) {
      throw const RecordingAlreadyActiveFailure();
    }

    final hasPerm = await _audioRecorder.hasPermission(request: false);
    if (!hasPerm) {
      throw const MicrophonePermissionDeniedFailure();
    }

    try {
      final appSupportDir = await _supportDirectory();
      final root = AppDirectories.voiceTempDirectory(appSupportDir);
      final tempAudioDir = Directory(p.join(root.path, cleanCaptureId));
      if (!tempAudioDir.existsSync()) {
        await tempAudioDir.create(recursive: true);
      }

      final filePath =
          '${tempAudioDir.path}${Platform.pathSeparator}recording.wav';

      // إعداد التسجيل بتردد 16kHz أحادي القناة بتنسيق WAV متوافق مع نماذج التعرف الصوتي المحلية
      const config = RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      );

      await _audioRecorder.start(config, path: filePath);

      _lastRecordedFilePath = filePath;
      _currentSession = RecordingSession(
        captureId: cleanCaptureId,
        filePath: filePath,
        startedAt: DateTime.now(),
        isPaused: false,
      );

      // الاستماع لمستوى شدة الصوت
      _amplitudeSubscription?.cancel();
      _amplitudeSubscription = _audioRecorder
          .onAmplitudeChanged(const Duration(milliseconds: 100))
          .listen((amp) {
            // تحويل dBFS (-60 إلى 0) إلى قيمة بين 0.0 و 1.0
            final currentDb = amp.current;
            final normalized = ((currentDb + 60.0) / 60.0).clamp(0.0, 1.0);
            _amplitudeController.add(normalized);
          });

      return _currentSession!;
    } catch (e) {
      if (e is AudioCaptureFailure) rethrow;
      throw RecorderInitializationFailure('فشل بدء التسجيل الصوتي: $e');
    }
  }

  @override
  Future<void> pause() async {
    if (_currentSession == null || !await _audioRecorder.isRecording()) {
      throw const NoActiveRecordingFailure();
    }
    await _audioRecorder.pause();
    _currentSession = _currentSession?.copyWith(isPaused: true);
  }

  @override
  Future<void> resume() async {
    if (_currentSession == null) {
      throw const NoActiveRecordingFailure();
    }
    await _audioRecorder.resume();
    _currentSession = _currentSession?.copyWith(isPaused: false);
  }

  @override
  Future<RecordedAudio> stop() async {
    if (_currentSession == null) {
      throw const NoActiveRecordingFailure();
    }

    try {
      _amplitudeSubscription?.cancel();
      final filePath = await _audioRecorder.stop();
      final session = _currentSession!;
      _currentSession = null;

      final actualPath = filePath ?? session.filePath;
      if (p.normalize(actualPath) != p.normalize(session.filePath)) {
        throw const AudioStorageFailure('RECORDER_WAV_PATH_MISMATCH');
      }
      _lastRecordedFilePath = actualPath;
      final file = File(actualPath);
      final size = file.existsSync() ? await file.length() : 0;
      final duration = DateTime.now().difference(session.startedAt);

      return RecordedAudio(
        captureId: session.captureId,
        filePath: actualPath,
        duration: duration,
        fileSizeBytes: size,
        format: 'wav',
      );
    } catch (e) {
      throw AudioStorageFailure('فشل حفظ ملف التسجيل الصوتي: $e');
    }
  }

  @override
  Future<void> deleteAudioFile(String filePath) async {
    final support = await _supportDirectory();
    await deleteRecording(support, filePath);
    if (_lastRecordedFilePath == filePath) {
      _lastRecordedFilePath = null;
    }
  }

  static Future<void> deleteRecording(
    Directory support,
    String filePath,
  ) async {
    final root = p.normalize(
      p.absolute(AppDirectories.voiceTempDirectory(support).path),
    );
    final target = p.normalize(p.absolute(filePath));
    final relative = p.split(p.relative(target, from: root));
    // Only this service's single WAV in one capture directory may be deleted.
    if (!p.isWithin(root, target) ||
        relative.length != 2 ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(relative.first) ||
        relative.last != 'recording.wav') {
      throw const AudioStorageFailure('رفض حذف ملف خارج التسجيلات المؤقتة');
    }
    for (final path in [support.path, root, p.dirname(target), target]) {
      if (await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.link) {
        throw const AudioStorageFailure('رفض حذف ملف عبر رابط رمزي');
      }
    }
    final file = File(target);
    if (await file.exists()) await file.delete();
    final parent = file.parent;
    if (await parent.exists() && await parent.list().isEmpty) {
      await parent.delete();
    }
  }

  @override
  Future<void> cancelAndDelete() async {
    try {
      _amplitudeSubscription?.cancel();
      if (await _audioRecorder.isRecording() ||
          await _audioRecorder.isPaused()) {
        await _audioRecorder.stop();
      }
    } catch (_) {}

    final targetPath =
        _currentSession?.filePath ??
        (retainCompletedAudio ? null : _lastRecordedFilePath);
    if (targetPath != null) {
      await deleteAudioFile(targetPath);
      _currentSession = null;
      _lastRecordedFilePath = null;
    }
  }

  @override
  Future<void> dispose() async {
    await cancelAndDelete();
    await _amplitudeSubscription?.cancel();
    await _amplitudeController.close();
    await _audioRecorder.dispose();
  }
}
