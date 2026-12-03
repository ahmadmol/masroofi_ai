import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_directories.dart';
import '../../../core/storage/atomic_json_file.dart';
import '../../../core/storage/storage_failure.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/savings_circle.dart';

/// تخزين الجمعيات محلياً (لا سحابة).
abstract class SavingsCirclesRepository {
  Future<List<SavingsCircle>> loadAll();
  Future<void> saveAll(List<SavingsCircle> circles);
}

/// يحفظ الجمعيات في ملف JSON ذري `savings_circles_v1.json` داخل مجلد التطبيق الآمن.
class LocalSavingsCirclesRepository implements SavingsCirclesRepository {
  LocalSavingsCirclesRepository({
    required this.appDirectories,
    this.atomicJsonFileOverride,
  });

  static const String fileName = 'savings_circles_v1.json';
  static const int schemaVersion = 1;

  final AppDirectories appDirectories;
  final AtomicJsonFile? atomicJsonFileOverride;
  AtomicJsonFile? _file;

  Future<AtomicJsonFile> _getFile() async {
    final override = atomicJsonFileOverride;
    if (override != null) return override;
    final existing = _file;
    if (existing != null) return existing;
    final baseDir = await appDirectories.getBaseStorageDir();
    return _file ??= AtomicJsonFile(File('${baseDir.path}/$fileName'));
  }

  @override
  Future<List<SavingsCircle>> loadAll() async {
    final data = await (await _getFile()).read();
    if (data == null) return const [];
    final version = (data['schemaVersion'] as int?) ?? 1;
    if (version > schemaVersion) {
      throw UnsupportedSchemaVersionFailure(
        storedVersion: version,
        supportedVersion: schemaVersion,
      );
    }
    try {
      return List.unmodifiable(
        ((data['circles'] as List<dynamic>?) ?? const []).map(
          (e) => SavingsCircle.fromJson(e as Map<String, dynamic>),
        ),
      );
    } catch (e, stack) {
      throw StorageFailure(
        'تعذّرت قراءة بيانات الجمعيات المحفوظة',
        cause: e,
        stackTrace: stack,
      );
    }
  }

  @override
  Future<void> saveAll(List<SavingsCircle> circles) async {
    await (await _getFile()).write({
      'schemaVersion': schemaVersion,
      'circles': circles.map((c) => c.toJson()).toList(),
    });
  }
}

final savingsCirclesRepositoryProvider = Provider<SavingsCirclesRepository>((
  ref,
) {
  return LocalSavingsCirclesRepository(
    appDirectories: ref.watch(appDirectoriesProvider),
  );
});
