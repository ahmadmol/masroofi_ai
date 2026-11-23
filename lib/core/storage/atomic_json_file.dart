import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'storage_failure.dart';

/// إدارة ملف JSON وحيد بطريقة ذرية (Atomic Write) مع نسخة احتياطية ومنع تداخل عمليات الكتابة المتزامنة.
class AtomicJsonFile {
  AtomicJsonFile(this.file);

  final File file;

  File get _tempFile => File('${file.path}.tmp');
  File get _backupFile => File('${file.path}.bak');

  Future<void>? _lastWriteOperation;

  /// تنفيذ عملية مع قفل تسلسلي لمنع سباقات الكتابة المتزامنة
  Future<T> _synchronized<T>(Future<T> Function() action) {
    final previous = _lastWriteOperation;
    final completer = Completer<void>();
    _lastWriteOperation = completer.future;

    return Future<void>(() async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // تجاهل الخطأ السابق للسماح للعمليات التالية بالعمل
        }
      }
    }).then((_) => action()).whenComplete(() {
      completer.complete();
    });
  }

  /// قراءة الملف واسترجاع محتواه بصيغة Map
  ///
  /// إذا لم يكن الملف الأساسي ولا النسخة الاحتياطية موجودين، يعيد `null` (دلالة على أول تشغيل نظيف تماماً).
  /// إذا كان الملف الأساسي فارغاً أو تالفاً، يحاول استرجاع النسخة الاحتياطية (.bak) بشكل آمن.
  /// إذا كانت النسخة الاحتياطية تالفة أو غير موجودة مع وجود ملف تالف/فارغ، يرمي [CorruptDataFailure].
  Future<Map<String, dynamic>?> read() async {
    return _synchronized(() async {
      final fileExists = await file.exists();
      final backupExists = await _backupFile.exists();

      // حالة عدم وجود كلا الملفين: أول تشغيل نظيف تماماً
      if (!fileExists && !backupExists) {
        return null;
      }

      // إذا كان الملف الأساسي غير موجود لكن النسخة الاحتياطية موجودة
      if (!fileExists && backupExists) {
        try {
          final content = await _backupFile.readAsString();
          if (content.trim().isEmpty) {
            throw const FormatException('ملف النسخة الاحتياطية فارغ');
          }
          final decoded = jsonDecode(content) as Map<String, dynamic>;
          await _safeRestoreFromBackup();
          return decoded;
        } catch (e) {
          throw CorruptDataFailure(file.path, cause: e);
        }
      }

      // الملف الأساسي موجود: محاولة قراءته
      try {
        final content = await file.readAsString();
        if (content.trim().isEmpty) {
          throw const FormatException('الملف الأساسي فارغ');
        }
        return jsonDecode(content) as Map<String, dynamic>;
      } catch (e) {
        // فشلت قراءة الملف الأساسي (تالف أو فارغ)، محاولة الاستعادة من النسخة الاحتياطية إن وجدت
        if (backupExists) {
          try {
            final backupContent = await _backupFile.readAsString();
            if (backupContent.trim().isEmpty) {
              throw const FormatException('ملف النسخة الاحتياطية فارغ');
            }
            final decoded = jsonDecode(backupContent) as Map<String, dynamic>;
            await _safeRestoreFromBackup();
            return decoded;
          } catch (_) {
            throw CorruptDataFailure(file.path, cause: e);
          }
        }
        // لا توجد نسخة احتياطية صالحة والملف الأساسي فارغ أو تالف: ليس أول تشغيل بل تلف بيانات
        throw CorruptDataFailure(file.path, cause: e);
      }
    });
  }

  Future<void> _safeRestoreFromBackup() async {
    try {
      await _tempFile.writeAsBytes(
        await _backupFile.readAsBytes(),
        flush: true,
      );
      await _tempFile.rename(file.path);
    } finally {
      await _discardStagedFile(_tempFile);
    }
  }

  /// كتابة ذرية آمنة للملف
  Future<void> write(Map<String, dynamic> data) async {
    return _synchronized(() async {
      final backupStaging = File('${_backupFile.path}.tmp');
      try {
        final directory = file.parent;
        if (!await directory.exists()) {
          await directory.create(recursive: true);
        }

        final encoded = const JsonEncoder.withIndent('  ').convert(data);

        // 1. الكتابة في ملف مؤقت مع تفريغ فوري للقرص (flush)
        await _tempFile.writeAsString(encoded, flush: true);

        // 2. إذا كان الملف الحالي موجوداً، ننسخه إلى نسخة احتياطية .bak
        if (await file.exists()) {
          await backupStaging.writeAsBytes(
            await file.readAsBytes(),
            flush: true,
          );
          await backupStaging.rename(_backupFile.path);
        }

        // 3. استبدال الملف المؤقت ليصبح هو الملف الأساسي
        await _tempFile.rename(file.path);
      } catch (e, stack) {
        throw StorageFailure(
          'فشلت الكتابة في الملف ${file.path}',
          cause: e,
          stackTrace: stack,
        );
      } finally {
        await _discardStagedFile(_tempFile);
        await _discardStagedFile(backupStaging);
      }
    });
  }

  Future<void> _discardStagedFile(File staged) async {
    try {
      if (await staged.exists()) await staged.delete();
    } on FileSystemException {
      // A leftover staging file never replaces the active file on read.
    }
  }

  /// حذف الملف والنسخة الاحتياطية (لأغراض الاختبارات فقط)
  Future<void> delete() async {
    return _synchronized(() async {
      if (await file.exists()) await file.delete();
      if (await _backupFile.exists()) await _backupFile.delete();
      if (await _tempFile.exists()) await _tempFile.delete();
    });
  }
}
