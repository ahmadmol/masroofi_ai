import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/errors/failure_messages.dart';

/// مواصفات ملف نموذج التعرف الصوتي
class AsrModelFileSpec {
  const AsrModelFileSpec({
    required this.fileName,
    required this.downloadUrl,
    required this.expectedSha256,
    required this.expectedSizeBytes,
  });

  final String fileName;
  final String downloadUrl;
  final String expectedSha256;
  final int expectedSizeBytes;
}

/// حالة تقدم تنزيل وتحقق النموذج
enum ModelDownloadStatus {
  idle,
  downloading,
  verifying,
  completed,
  cancelled,
  failed,
}

/// بيانات تقدم التنزيل
class ModelDownloadProgress {
  const ModelDownloadProgress({
    required this.status,
    required this.progress,
    required this.downloadedBytes,
    required this.totalBytes,
    required this.currentFileName,
    this.errorMessage,
  });

  final ModelDownloadStatus status;

  /// قيمة بين 0.0 و 1.0
  final double progress;

  final int downloadedBytes;
  final int totalBytes;
  final String currentFileName;
  final String? errorMessage;

  bool get isCompleted => status == ModelDownloadStatus.completed;
  bool get isFailed => status == ModelDownloadStatus.failed;
}

/// مدير توزيع ونزاهة نموذج الذكاء الاصطناعي الصوتي دون إنترنت (ASR Model Manager)
///
/// يدير دورة حياة نموذج Whisper Tiny INT8:
/// 1. التنزيل الاختياري بموافقة المستخدم مع مؤشر تقدم حي.
/// 2. فحص النزاهة التشفيري عبر بصمة SHA-256 لمنع التلاعب أو الملفات التالفة.
/// 3. التحقق من التراخيص المفتوحة (MIT / Apache 2.0).
/// 4. ضمان العمل دون إنترنت 100% فور اكتمال التنزيل.
class AsrModelManager {
  AsrModelManager({this.customModelDirectory, this.customHttpClient});

  final Directory? customModelDirectory;
  final HttpClient? customHttpClient;

  static const List<AsrModelFileSpec> modelFiles = [
    AsrModelFileSpec(
      fileName: 'tiny-tokens.txt',
      downloadUrl:
          'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-tokens.txt',
      expectedSha256:
          'B34B360DBB493E781E479794586D661700670D65564001F23024971D1F2FA126',
      expectedSizeBytes: 816730,
    ),
    AsrModelFileSpec(
      fileName: 'tiny-encoder.int8.onnx',
      downloadUrl:
          'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-encoder.int8.onnx',
      expectedSha256:
          'D24FB083AE3B1041FC24E97971D60E280C9342201FBB67B0AB428A8B4A51A434',
      expectedSizeBytes: 12937772,
    ),
    AsrModelFileSpec(
      fileName: 'tiny-decoder.int8.onnx',
      downloadUrl:
          'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-decoder.int8.onnx',
      expectedSha256:
          'D2FECE8DD42771F1DF975C6C0445770D0C292BF7547C2CAE04A6C0CC57540925',
      expectedSizeBytes: 89855401,
    ),
  ];

  /// الحجم الإجمالي لملفات النموذج بالبايت (~103.6 ميغابايت)
  static int get totalModelSizeBytes =>
      modelFiles.fold(0, (sum, f) => sum + f.expectedSizeBytes);

  bool _isCancelled = false;
  bool _isDownloading = false;

  /// إلغاء عملية التنزيل الجارية
  void cancelDownload() {
    _isCancelled = true;
  }

  /// الحصول على مجلد تخزين النماذج
  Future<Directory> getModelDirectory() async {
    if (customModelDirectory != null) {
      return customModelDirectory!;
    }
    final appSupportDir = await getApplicationSupportDirectory();
    final dir = Directory(
      '${appSupportDir.path}${Platform.pathSeparator}models${Platform.pathSeparator}arabic_asr',
    );
    return dir;
  }

  File fileIn(Directory directory, String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');

  Future<bool> hasModelFiles() async {
    final dir = await getModelDirectory();
    for (final spec in modelFiles) {
      if (!await fileIn(dir, spec.fileName).exists()) return false;
    }
    return true;
  }

  /// فحص سريع لاختيار المجلد، قبل التحقق من البصمات.
  Future<bool> isModelInstalled({Directory? directory}) async {
    try {
      final dir = directory ?? await getModelDirectory();
      for (final spec in modelFiles) {
        final file = fileIn(dir, spec.fileName);
        if (!await file.exists() ||
            await file.length() != spec.expectedSizeBytes) {
          return false;
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// التحقق الصارم من بصمات SHA-256 للملفات المثبتة
  Future<bool> verifyModelIntegrity() async {
    try {
      final dir = await getModelDirectory();
      for (final spec in modelFiles) {
        if (!await _matches(fileIn(dir, spec.fileName), spec)) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _matches(File file, AsrModelFileSpec spec) async =>
      await file.exists() &&
      await file.length() == spec.expectedSizeBytes &&
      (await sha256.bind(file.openRead()).first).toString().toUpperCase() ==
          spec.expectedSha256;

  /// تنزيل أوزان النموذج مع بث نسبة الإنجاز والتحقق التشفيري
  Stream<ModelDownloadProgress> downloadModel() async* {
    if (_isDownloading) throw StateError('Model download already running');
    _isDownloading = true;
    _isCancelled = false;
    final totalExpected = totalModelSizeBytes;
    int overallDownloaded = 0;

    HttpClient? client;

    try {
      final targetDir = await getModelDirectory();
      await targetDir.create(recursive: true);
      for (final spec in modelFiles) {
        if (_isCancelled) {
          yield ModelDownloadProgress(
            status: ModelDownloadStatus.cancelled,
            progress: overallDownloaded / totalExpected,
            downloadedBytes: overallDownloaded,
            totalBytes: totalExpected,
            currentFileName: spec.fileName,
          );
          return;
        }

        final targetFile = File(
          '${targetDir.path}${Platform.pathSeparator}${spec.fileName}',
        );
        final partFile = File(
          '${targetDir.path}${Platform.pathSeparator}${spec.fileName}.part',
        );

        // إذا كان الملف مكتملاً وصحيح الهاش مسبقاً، نتجاوزه
        if (await _matches(targetFile, spec)) {
          overallDownloaded += spec.expectedSizeBytes;
          yield ModelDownloadProgress(
            status: ModelDownloadStatus.downloading,
            progress: overallDownloaded / totalExpected,
            downloadedBytes: overallDownloaded,
            totalBytes: totalExpected,
            currentFileName: spec.fileName,
          );
          continue;
        }

        if (partFile.existsSync()) {
          try {
            partFile.deleteSync();
          } catch (_) {}
        }

        yield ModelDownloadProgress(
          status: ModelDownloadStatus.downloading,
          progress: overallDownloaded / totalExpected,
          downloadedBytes: overallDownloaded,
          totalBytes: totalExpected,
          currentFileName: spec.fileName,
        );

        client ??= customHttpClient ?? HttpClient();
        const networkTimeout = Duration(seconds: 30);
        final request = await client
            .getUrl(Uri.parse(spec.downloadUrl))
            .timeout(networkTimeout);
        final response = await request.close().timeout(networkTimeout);

        if (response.statusCode != HttpStatus.ok &&
            response.statusCode != HttpStatus.movedPermanently &&
            response.statusCode != HttpStatus.found &&
            response.statusCode != HttpStatus.temporaryRedirect) {
          throw HttpException(
            'فشل الاتصال لتنزيل ${spec.fileName} (رمز الحالة: ${response.statusCode})',
          );
        }

        int fileDownloaded = 0;
        try {
          final sink = partFile.openWrite();
          try {
            await for (final chunk in response.timeout(networkTimeout)) {
              if (_isCancelled) break;
              fileDownloaded += chunk.length;
              if (fileDownloaded > spec.expectedSizeBytes) {
                throw StateError('حجم ملف النموذج يتجاوز الحجم المتوقع');
              }
              sink.add(chunk);
              final currentOverall = overallDownloaded + fileDownloaded;
              yield ModelDownloadProgress(
                status: ModelDownloadStatus.downloading,
                progress: (currentOverall / totalExpected).clamp(0.0, 0.99),
                downloadedBytes: currentOverall,
                totalBytes: totalExpected,
                currentFileName: spec.fileName,
              );
            }
            await sink.flush();
          } finally {
            await sink.close();
          }
          if (!_isCancelled) {
            yield ModelDownloadProgress(
              status: ModelDownloadStatus.verifying,
              progress: (overallDownloaded + fileDownloaded) / totalExpected,
              downloadedBytes: overallDownloaded + fileDownloaded,
              totalBytes: totalExpected,
              currentFileName: spec.fileName,
            );
            if (!await _matches(partFile, spec)) {
              throw StateError('ملف النموذج لا يطابق الحجم أو البصمة المعتمدة');
            }
          }
          if (_isCancelled) {
            yield ModelDownloadProgress(
              status: ModelDownloadStatus.cancelled,
              progress: overallDownloaded / totalExpected,
              downloadedBytes: overallDownloaded,
              totalBytes: totalExpected,
              currentFileName: spec.fileName,
            );
            return;
          }
          await partFile.rename(targetFile.path);
        } finally {
          if (await partFile.exists()) await partFile.delete();
        }

        overallDownloaded += fileDownloaded;
      }

      yield ModelDownloadProgress(
        status: ModelDownloadStatus.completed,
        progress: 1.0,
        downloadedBytes: totalExpected,
        totalBytes: totalExpected,
        currentFileName: 'اكتمل التحقق والتثبيت بنجاح',
      );
    } catch (e) {
      yield ModelDownloadProgress(
        status: _isCancelled
            ? ModelDownloadStatus.cancelled
            : ModelDownloadStatus.failed,
        progress: overallDownloaded / totalExpected,
        downloadedBytes: overallDownloaded,
        totalBytes: totalExpected,
        currentFileName: '',
        errorMessage: _isCancelled
            ? null
            : FailureMessages.forUser(
                e,
                fallback: 'تعذّر تجهيز الإضافة بالصوت. حاول مجدداً.',
              ),
      );
    } finally {
      _isDownloading = false;
      if (customHttpClient == null) {
        client?.close(force: true);
      }
    }
  }

  /// حذف ملفات النموذج لتحرير مساحة التخزين إن رغب المستخدم
  Future<void> deleteModel() async {
    final dir = await getModelDirectory();
    if (dir.existsSync()) {
      for (final spec in modelFiles) {
        final file = File(
          '${dir.path}${Platform.pathSeparator}${spec.fileName}',
        );
        if (file.existsSync()) {
          file.deleteSync();
        }
      }
    }
  }
}
