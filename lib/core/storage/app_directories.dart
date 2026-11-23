import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'storage_version.dart';

/// إدارة المجلدات المحلية الخاصة بالتطبيق داخل مساحة التطبيق الآمنة (Application Support).
class AppDirectories {
  AppDirectories({this.overrideBaseDir});

  final Directory? overrideBaseDir;

  Future<Directory> getSupportDirectory() async =>
      overrideBaseDir ?? await getApplicationSupportDirectory();

  static Directory voiceTempDirectory(Directory support) =>
      Directory(p.join(support.path, 'voice_temp'));

  static Directory voiceDraftsDirectory(Directory support) =>
      Directory(p.join(support.path, 'voice_drafts_v1'));

  /// الحصول على المجلد الأساسي للتخزين الآمن
  Future<Directory> getBaseStorageDir() async {
    final base = await getSupportDirectory();
    final targetDir = Directory('${base.path}/${StorageVersion.storageSubDir}');
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }
    return targetDir;
  }

  /// مجلد سجل الأحداث
  Future<Directory> getEventLogDir() async {
    final base = await getBaseStorageDir();
    final dir = Directory('${base.path}/event-log');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// مجلد النسخ الاحتياطية
  Future<Directory> getBackupsDir() async {
    final base = await getBaseStorageDir();
    final dir = Directory('${base.path}/backups');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }
}
