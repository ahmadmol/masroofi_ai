import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/storage/atomic_json_file.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';

void main() {
  late Directory tempDir;
  late File targetFile;
  late AtomicJsonFile atomicJsonFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('masroofi_atomic_test_');
    targetFile = File('${tempDir.path}/test_settings.json');
    atomicJsonFile = AtomicJsonFile(targetFile);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AtomicJsonFile — الكتابة الذرية والاسترجاع الآمن', () {
    test('قراءة ملف غير موجود تعيد null دون أخطاء', () async {
      final result = await atomicJsonFile.read();
      expect(result, isNull);
    });

    test('كتابة بيانات وقراءتها بنجاح', () async {
      final testData = {'theme': 'dark', 'currency': 'new', 'version': 1};
      await atomicJsonFile.write(testData);

      final readData = await atomicJsonFile.read();
      expect(readData, equals(testData));
    });

    test('إنشاء نسخة احتياطية (.bak) عند إعادة الكتابة', () async {
      final initialData = {'step': 1};
      await atomicJsonFile.write(initialData);

      final updatedData = {'step': 2};
      await atomicJsonFile.write(updatedData);

      final backupFile = File('${targetFile.path}.bak');
      expect(await backupFile.exists(), isTrue);
      expect(await backupFile.readAsString(), contains('"step": 1'));

      final current = await atomicJsonFile.read();
      expect(current, equals(updatedData));
    });

    test('استعادة البيانات تلقائياً من النسخة الاحتياطية عند تلف الملف الأساسي', () async {
      // 1. كتابة بيانات صالحة أولى
      await atomicJsonFile.write({'status': 'valid_backup'});

      // 2. كتابة بيانات ثانية بحيث تصبح الأولى في .bak
      await atomicJsonFile.write({'status': 'valid_current'});

      // 3. إتلاف الملف الأساسي عمداً
      await targetFile.writeAsString('CORRUPTED_JSON_DATA{{{');

      // 4. قراءة الملف -> يجب أن يتعافى تلقائياً من .bak
      final recovered = await atomicJsonFile.read();
      expect(recovered, isNotNull);
      expect(recovered!['status'], equals('valid_backup'));
    });

    test('رمي CorruptDataFailure إذا كان الملف تالفاً ولا توجد نسخة احتياطية', () async {
      await targetFile.writeAsString('NON_JSON_CORRUPTION');

      expect(
        () => atomicJsonFile.read(),
        throwsA(isA<CorruptDataFailure>()),
      );
    });

    test('وجود ملف إعدادات فارغ لا يعامل كأول تشغيل ويرمي CorruptDataFailure عند غياب النسخة الاحتياطية (Regression Test)', () async {
      // إنشاء ملف فارغ 0 بايت
      await targetFile.writeAsString('');

      expect(
        () => atomicJsonFile.read(),
        throwsA(isA<CorruptDataFailure>()),
      );
    });

    test('استعادة البيانات بأمان من النسخة الاحتياطية عند وجود ملف أساسي فارغ (Regression Test)', () async {
      // 1. كتابة بيانات أصلية
      await atomicJsonFile.write({'theme': 'dark', 'configured': true});

      // 2. تحديث الإعدادات لإنشاء .bak يحتوي البيانات السابقة
      await atomicJsonFile.write({'theme': 'light', 'configured': true});

      // 3. تصفير الملف الأساسي لمحاكاة انقطاع الطاقة أو خطأ تفريغ
      await targetFile.writeAsString('   \n  ');

      // 4. القراءة يجب أن تستعيد البيانات بأمان من .bak ولا تعامل كأول تشغيل
      final recovered = await atomicJsonFile.read();
      expect(recovered, isNotNull);
      expect(recovered!['theme'], equals('dark'));
      expect(recovered['configured'], isTrue);

      // 5. التحقق من أن الملف الأساسي تم ترميمه بنجاح
      expect(await targetFile.readAsString(), contains('"theme": "dark"'));
    });

    test('رمي CorruptDataFailure إذا كان كل من الملف الأساسي والنسخة الاحتياطية فارغين أو تالفين', () async {
      await targetFile.writeAsString('');
      final backupFile = File('${targetFile.path}.bak');
      await backupFile.writeAsString('');

      expect(
        () => atomicJsonFile.read(),
        throwsA(isA<CorruptDataFailure>()),
      );
    });

    test('عمليات كتابة متزامنة متعددة دون فساد للبيانات (Concurrency Lock)', () async {
      final futures = <Future<void>>[];
      for (var i = 1; i <= 20; i++) {
        futures.add(atomicJsonFile.write({'counter': i}));
      }

      await Future.wait(futures);

      final finalData = await atomicJsonFile.read();
      expect(finalData, isNotNull);
      expect(finalData!['counter'], isNotNull);
    });
  });
}
