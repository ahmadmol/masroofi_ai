import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/platform/installed_app_info.dart';
import 'package:masroofi_ai/core/security/authenticated_cipher.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';
import 'package:masroofi_ai/features/backup_restore/data/backup_restore_service.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/voice_capture/data/voice_draft_store.dart';
import 'package:masroofi_ai/features/voice_capture/domain/extraction_candidate.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late AppDirectories appDirectories;
  late LocalEventStore eventStore;
  late LocalAppSettingsRepository settingsRepository;
  late BackupRestoreService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('masroofi_backup_test_');
    appDirectories = AppDirectories(overrideBaseDir: tempDir);
    final eventLogDir = await appDirectories.getEventLogDir();
    eventStore = LocalEventStore(eventLogDir);
    await eventStore.init();

    settingsRepository = LocalAppSettingsRepository(
      appDirectories: appDirectories,
    );
    await settingsRepository.saveSettings(
      const AppSettings(onboardingCompleted: true, reducedMotion: true),
    );

    service = BackupRestoreService(
      eventStore: eventStore,
      settingsRepository: settingsRepository,
      appDirectories: appDirectories,
      readInstalledAppInfo: () async =>
          const InstalledAppInfo(versionName: '1.1.0', versionCode: 14),
    );

    // إضافة بعض الأحداث المعزولة
    await eventStore.append(
      eventType: LedgerEventTypes.accountCreated,
      payload: {
        'accountId': 'acc-1',
        'name': 'كاش المحفظة',
        'openingBalanceQirsh': 500000,
        'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
      },
    );

    await eventStore.append(
      eventType: LedgerEventTypes.transactionRecorded,
      payload: {
        'transactionId': 'tx-1',
        'type': 'expense',
        'amountNewSypQirsh': 25000,
        'categoryId': 'طعام ومشروبات',
        'accountId': 'acc-1',
        'note': 'غداء شامي',
        'occurredAtUtc': DateTime.now().toUtc().toIso8601String(),
        'source': 'manual',
      },
    );
  });

  tearDown(() async {
    await eventStore.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('BackupRestoreService Tests on Isolated Data', () {
    test('Creates encrypted backup file successfully', () async {
      final backupFile = await service.createEncryptedBackup(
        password: 'Password123!',
        description: 'نسخة تجريبية معزولة',
      );

      expect(await backupFile.exists(), isTrue);
      expect(backupFile.path.endsWith('.masroofi_bak'), isTrue);
      expect(await backupFile.length(), greaterThan(100));
    });

    test('Previews backup successfully with correct password', () async {
      final backupFile = await service.createEncryptedBackup(
        password: 'MySecurePass2026',
      );

      final preview = await service.previewBackup(
        backupFile: backupFile,
        password: 'MySecurePass2026',
      );

      expect(preview.isCompatible, isTrue);
      expect(preview.integrityVerified, isTrue);
      expect(preview.manifest.appVersion, '1.1.0+14');
      expect(preview.manifest.eventCount, equals(2));
      expect(preview.manifest.transactionCount, equals(1));
      expect(preview.manifest.accountCount, equals(1));
      expect(preview.totalExpenseNewSypQirsh, equals(25000));
      expect(preview.totalIncomeNewSypQirsh, equals(0));
      expect(preview.totalNetWealthNewSypQirsh, equals(475000));
    });

    test(
      'Rejects an authenticated backup with inconsistent manifest counts',
      () async {
        const password = 'ValidTestPassword';
        final file = await service.createEncryptedBackup(password: password);
        final package = await file.readAsBytes();
        final decrypted = AuthenticatedCipher.decrypt(
          package: package,
          password: password,
        );
        final payload =
            jsonDecode(utf8.decode(decrypted)) as Map<String, dynamic>;
        final manifest = payload['manifest'] as Map<String, dynamic>;
        manifest['eventCount'] = 0;
        await file.writeAsBytes(
          AuthenticatedCipher.encrypt(
            plaintext: Uint8List.fromList(utf8.encode(jsonEncode(payload))),
            password: password,
          ),
        );

        final preview = await service.previewBackup(
          backupFile: file,
          password: password,
        );
        expect(preview.isCompatible, isTrue);
        expect(preview.integrityVerified, isFalse);
        await expectLater(
          service.restoreBackup(backupFile: file, password: password),
          throwsA(isA<StorageFailure>()),
        );
        expect(eventStore.count, 2);
      },
    );

    test(
      'Preview throws BackupAuthenticationFailure on wrong password',
      () async {
        final backupFile = await service.createEncryptedBackup(
          password: 'CorrectPassword',
        );

        expect(
          () => service.previewBackup(
            backupFile: backupFile,
            password: 'WrongPassword',
          ),
          throwsA(isA<BackupAuthenticationFailure>()),
        );
      },
    );

    test(
      'Restores backup cleanly and generates safety rollback snapshot',
      () async {
        // 1. إنشاء نسخة احتياطية من الحالة الحالية (2 أحداث)
        final backupFile = await service.createEncryptedBackup(
          password: 'BackupKey789',
        );

        // 2. إضافة حدث إضافي في الدفتر لتغيير الحالة
        await eventStore.append(
          eventType: LedgerEventTypes.transactionRecorded,
          payload: {
            'transactionId': 'tx-2',
            'type': 'expense',
            'amountNewSypQirsh': 10000,
            'categoryId': 'مواصلات',
            'accountId': 'acc-1',
            'note': 'سرفيس',
            'occurredAtUtc': DateTime.now().toUtc().toIso8601String(),
            'source': 'manual',
          },
        );
        expect(eventStore.count, equals(3));

        // 3. استعادة النسخة الاحتياطية (يجب أن تعود الأحداث إلى 2)
        await service.restoreBackup(
          backupFile: backupFile,
          password: 'BackupKey789',
        );

        expect(eventStore.count, equals(2));
        final eventsAfter = await eventStore.readAll();
        expect(eventsAfter.length, equals(2));
        expect(eventsAfter.last.payload['transactionId'], equals('tx-1'));

        // 4. التحقق من توليد لقطة تراجع أمان (Safety Rollback Snapshot)
        final backupsDir = await appDirectories.getBackupsDir();
        final safetyDir = Directory('${backupsDir.path}/safety_snapshots');
        expect(await safetyDir.exists(), isTrue);
        final safetyFiles = safetyDir.listSync();
        expect(safetyFiles, isNotEmpty);
      },
    );

    test('Exports CSV with UTF-8 BOM and correct headers', () async {
      final csvFile = await service.exportCsv();
      expect(await csvFile.exists(), isTrue);

      final content = await csvFile.readAsString();
      final bytes = await csvFile.readAsBytes();
      // تحقق من UTF-8 BOM الفعلي في البايتات (0xEF, 0xBB, 0xBF)
      expect(bytes[0], equals(0xEF));
      expect(bytes[1], equals(0xBB));
      expect(bytes[2], equals(0xBF));
      expect(content, contains('--- سجل العمليات المالية ---'));
      expect(content, contains('غداء شامي'));
      expect(content, contains('250.00'));
    });

    test('Exports JSON with clean structured payload', () async {
      final jsonFile = await service.exportJson();
      expect(await jsonFile.exists(), isTrue);

      final content = await jsonFile.readAsString();
      expect((jsonDecode(content) as Map)['appVersion'], '1.1.0+14');
      expect(content, contains('"transactionsCount": 1'));
      expect(content, contains('"accountsCount": 1'));
      expect(content, contains('"events"'));
    });

    test('unencrypted JSON exports non-security settings only', () async {
      await settingsRepository.saveSettings(
        const AppSettings(
          appLockEnabled: true,
          appLockPinHash: 'synthetic-pin-proof',
          appLockSalt: 'synthetic-pin-salt',
          biometricsEnabled: true,
          fcmPushEnabled: true,
          weekStartsOn: WeekStartDay.monday,
        ),
      );

      final jsonFile = await service.exportJson();
      final text = await jsonFile.readAsString();
      final content = jsonDecode(text) as Map<String, Object?>;
      final settings = content['settings'] as Map<String, Object?>;
      expect(content['exportFormatVersion'], 1);
      expect(settings['weekStartsOn'], 'monday');
      for (final name in [
        'appLockPinHash',
        'appLockSalt',
        'appLockEnabled',
        'biometricsEnabled',
        'fcmPushEnabled',
      ]) {
        expect(settings, isNot(contains(name)));
      }
      expect(text, isNot(contains('synthetic-pin-')));
      expect(
        await settingsRepository.loadSettings(),
        isA<AppSettings>().having(
          (settings) => settings.appLockPinHash,
          'PIN proof',
          'synthetic-pin-proof',
        ),
      );
    });

    test(
      'Safety rollback snapshot is encrypted and cannot be parsed as plain JSON',
      () async {
        final backupFile = await service.createEncryptedBackup(
          password: 'Password_A1',
        );

        await service.restoreBackup(
          backupFile: backupFile,
          password: 'Password_A1',
        );

        final backupsDir = await appDirectories.getBackupsDir();
        final safetyDir = Directory('${backupsDir.path}/safety_snapshots');
        final safetyFiles = safetyDir.listSync().whereType<File>().toList();
        expect(safetyFiles, isNotEmpty);

        final snapFile = safetyFiles.first;
        expect(snapFile.path.endsWith('.masroofi_snap'), isTrue);

        // التأكد من أن الملف ليس JSON صريحاً وأنه مشفر
        final rawBytes = await snapFile.readAsBytes();
        expect(() => utf8.decode(rawBytes), throwsA(isA<FormatException>()));

        // التأكد من إمكانية فك تشفيره بكلمة المرور
        final decrypted = AuthenticatedCipher.decrypt(
          package: rawBytes,
          password: 'Password_A1',
        );
        final jsonDecoded = utf8.decode(decrypted);
        expect(jsonDecoded, contains('"events"'));
        expect(jsonDecoded, contains('"settings"'));
      },
    );

    test(
      'Rejects restore and aborts if backup integrity check fails',
      () async {
        final backupFile = await service.createEncryptedBackup(
          password: 'ValidPass123',
        );

        // قراءة وفك التشفير وتعديل حدث واحد لكسر البصمة الرياضية
        final bytes = await backupFile.readAsBytes();
        final decrypted = AuthenticatedCipher.decrypt(
          package: bytes,
          password: 'ValidPass123',
        );
        final jsonMap =
            jsonDecode(utf8.decode(decrypted)) as Map<String, dynamic>;
        final events = jsonMap['events'] as List<dynamic>;
        // تعديل payload دون تحديث checksum
        (events.first['payload'] as Map<String, dynamic>)['name'] =
            'حساب ملعوب به';

        // إعادة التشفير بنفس المفتاح
        final tamperedBytes = AuthenticatedCipher.encrypt(
          plaintext: Uint8List.fromList(utf8.encode(jsonEncode(jsonMap))),
          password: 'ValidPass123',
        );
        final tamperedFile = File(
          '${backupFile.parent.path}/tampered.masroofi_bak',
        );
        await tamperedFile.writeAsBytes(tamperedBytes, flush: true);

        // يجب أن تفشل المعاينة والاستعادة
        final preview = await service.previewBackup(
          backupFile: tamperedFile,
          password: 'ValidPass123',
        );
        expect(preview.integrityVerified, isFalse);

        expect(
          () => service.restoreBackup(
            backupFile: tamperedFile,
            password: 'ValidPass123',
          ),
          throwsA(isA<StorageFailure>()),
        );
      },
    );

    test('Prevents CSV formula injection for =, +, -, @, \\t, \\r', () async {
      await eventStore.append(
        eventType: LedgerEventTypes.transactionRecorded,
        payload: {
          'transactionId': 'tx-inj',
          'type': 'expense',
          'amountNewSypQirsh': 50000,
          'categoryId': '=cmd|/C calc!A0',
          'accountId': 'acc-1',
          'note': '@SUM(A1:A10)',
          'occurredAtUtc': DateTime.now().toUtc().toIso8601String(),
          'source': 'manual',
        },
      );

      final csvFile = await service.exportCsv();
      final content = await csvFile.readAsString();

      // تم تحييدها بإضافة اقتباس مفرد
      expect(content, contains("'=cmd|/C calc!A0"));
      expect(content, contains("'@SUM(A1:A10)"));
    });

    test('manual audio cleanup preserves drafts and differs by age', () async {
      final support = await appDirectories.getSupportDirectory();
      final recordings = AppDirectories.voiceTempDirectory(support);
      final drafts = VoiceDraftStore(
        AppDirectories.voiceDraftsDirectory(support),
      );
      final oldDate = DateTime.now().subtract(const Duration(days: 8));
      Future<File> wav(String id, {bool old = false}) async {
        final file = File(p.join(recordings.path, id, 'recording.wav'));
        await file.parent.create(recursive: true);
        await file.writeAsBytes([1, 2, 3]);
        if (old) await file.setLastModified(oldDate);
        return file;
      }

      const activeId = 'quick_ab12';
      final active = await wav(activeId, old: true);
      final recent = await wav('cap_ab13');
      final orphan = await wav('quick_ab14', old: true);
      final confirmed = await wav('cap_ab15');
      await drafts.write(
        VoiceDraft(
          id: activeId,
          createdAt: oldDate,
          status: VoiceDraftStatus.readyForReview,
        ),
      );
      await drafts.write(
        VoiceDraft(
          id: 'cap_ab15',
          createdAt: oldDate,
          status: VoiceDraftStatus.confirmed,
          candidates: [
            ExtractionCandidate(
              candidateId: 'candidate',
              captureId: 'cap_ab15',
              rawFragment: '',
              normalizedText: '',
              intent: TransactionIntent.expense,
              occurredAtUtc: oldDate.toUtc(),
              committedTransactionId: 'test-receipt',
            ),
          ],
        ),
      );

      final approved = await service.previewTemporaryAudioCleanup();
      expect(
        approved.map((item) => item.path),
        unorderedEquals([orphan.path, confirmed.path]),
      );
      expect(approved.map((item) => item.bytes), everyElement(3));
      expect(await orphan.exists(), isTrue);
      final newOrphan = await wav('cap_ab16', old: true);
      expect(await service.cleanTemporaryAudioFiles(approved), 2);
      expect(await orphan.exists(), isFalse);
      expect(await confirmed.exists(), isFalse);
      expect(await newOrphan.exists(), isTrue);
      expect(await recent.exists(), isTrue);
      expect(await active.exists(), isTrue);
      expect(
        (await drafts.readAll()).map((draft) => draft.id),
        unorderedEquals([activeId, 'cap_ab15']),
      );
    });
  });
}
