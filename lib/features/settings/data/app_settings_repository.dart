import 'dart:io';
import '../../../core/storage/app_directories.dart';
import '../../../core/storage/atomic_json_file.dart';
import '../../../core/storage/storage_failure.dart';
import '../../../core/storage/storage_version.dart';
import '../domain/app_settings.dart';

abstract class AppSettingsRepository {
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
}

class LocalAppSettingsRepository implements AppSettingsRepository {
  LocalAppSettingsRepository({
    required this.appDirectories,
    this.atomicJsonFileOverride,
  });

  final AppDirectories appDirectories;
  final AtomicJsonFile? atomicJsonFileOverride;
  AtomicJsonFile? _settingsFile;

  Future<AtomicJsonFile> _getFile() async {
    if (atomicJsonFileOverride != null) {
      return atomicJsonFileOverride!;
    }
    final existing = _settingsFile;
    if (existing != null) return existing;
    final baseDir = await appDirectories.getBaseStorageDir();
    final file = File('${baseDir.path}/settings.json');
    return _settingsFile ??= AtomicJsonFile(file);
  }

  @override
  Future<AppSettings> loadSettings() async {
    final atomicFile = await _getFile();
    final data = await atomicFile.read();
    if (data == null) {
      return AppSettings.defaultSettings;
    }

    final schemaVersion = (data['schemaVersion'] as int?) ?? 1;
    if (schemaVersion > StorageVersion.currentSettingsSchemaVersion) {
      throw UnsupportedSchemaVersionFailure(
        storedVersion: schemaVersion,
        supportedVersion: StorageVersion.currentSettingsSchemaVersion,
      );
    }

    try {
      return AppSettings.fromJson(data);
    } catch (e, stack) {
      throw StorageFailure(
        'تعذر تحليل إعدادات التطبيق المحفوظة محلياً',
        cause: e,
        stackTrace: stack,
      );
    }
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    final atomicFile = await _getFile();
    await atomicFile.write(settings.toJson());
  }
}
