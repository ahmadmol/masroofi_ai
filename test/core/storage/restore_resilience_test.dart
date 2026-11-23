import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/security/authenticated_cipher.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/event_envelope.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';
import 'package:masroofi_ai/features/backup_restore/data/backup_restore_service.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';

class _FailingSettingsRepository implements AppSettingsRepository {
  _FailingSettingsRepository(this.delegate, {required this.failOnSave});

  final AppSettingsRepository delegate;
  bool failOnSave;

  @override
  Future<AppSettings> loadSettings() => delegate.loadSettings();

  @override
  Future<void> saveSettings(AppSettings settings) async {
    if (failOnSave) {
      throw const FileSystemException(
        'محاكاة عطل في نظام الملفات أثناء حفظ الإعدادات',
      );
    }
    return delegate.saveSettings(settings);
  }
}

void main() {
  group('Restore Resilience & Crash Recovery Tests (Isolated Synthetic Data)', () {
    late Directory tempDir;
    late AppDirectories appDirectories;
    late LocalEventStore store;
    late LocalAppSettingsRepository settingsRepo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'restore_resilience_test_',
      );
      appDirectories = AppDirectories(overrideBaseDir: tempDir);
      final eventLogDir = await appDirectories.getEventLogDir();
      store = LocalEventStore(eventLogDir);
      await store.init();

      settingsRepo = LocalAppSettingsRepository(appDirectories: appDirectories);
      await settingsRepo.saveSettings(
        const AppSettings(onboardingCompleted: true),
      );

      // تسجيل أحداث أصلية
      await store.append(
        eventType: LedgerEventTypes.accountCreated,
        payload: {
          'accountId': 'acc-orig-1',
          'name': 'حساب أصلي',
          'openingBalanceQirsh': 100000,
          'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
        },
      );
    });

    tearDown(() async {
      await store.dispose();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      '1. استرجاع الحالة الأصلية تلقائياً عند انقطاع التطبيق بعد حذف الأصل وقبل اكتمال التسمية',
      () async {
        final initialEvents = await store.readAll();
        expect(initialEvents.length, equals(1));
        expect(initialEvents.first.payload['accountId'], equals('acc-orig-1'));

        final segmentFile = File(
          '${(await appDirectories.getEventLogDir()).path}/segment-000001.jsonl',
        );
        final bakFile = File('${segmentFile.path}.bak');
        final tmpFile = File('${segmentFile.path}.restore_tmp');

        // محاكاة سيناريو الانقطاع الكارثي: تم حفظ .bak وحذف الملف الأصلي وتوقف التطبيق فجأة
        await segmentFile.copy(bakFile.path);
        await segmentFile.delete();
        await tmpFile.writeAsString('uncompleted temp line\n');

        expect(await segmentFile.exists(), isFalse);
        expect(await bakFile.exists(), isTrue);
        expect(await tmpFile.exists(), isTrue);

        // إغلاق المتجر الحالي ومحاكاة إعادة تشغيل التطبيق (Restart App)
        await store.dispose();

        final newStore = LocalEventStore(await appDirectories.getEventLogDir());
        await newStore.init();

        // التحقق من أن المتجر استرجع تلقائياً البيانات من .bak وتخلص من .restore_tmp
        expect(await segmentFile.exists(), isTrue);
        expect(await tmpFile.exists(), isFalse);

        final recoveredEvents = await newStore.readAll();
        expect(recoveredEvents.length, equals(1));
        expect(
          recoveredEvents.first.payload['accountId'],
          equals('acc-orig-1'),
        );

        await newStore.dispose();
      },
    );

    test(
      '2. التراجع التلقائي إلى النسخة السابقة عند فشل التحقق أو رمي استثناء أثناء الاستبدال',
      () async {
        final initialEvents = await store.readAll();
        expect(initialEvents.length, equals(1));

        // محاولة استبدال بقائمة تحتوي حدثاً فاسداً في التسلسل (فجوة تسلسل متعمدة)
        final corruptEvents = [
          EventEnvelope.create(
            schemaVersion: 1,
            eventId: 'evt-gap',
            sequence: 5, // المتوقع 1 ولكن قُدم 5
            eventType: LedgerEventTypes.accountCreated,
            occurredAtUtc: DateTime.now().toUtc(),
            payload: {'accountId': 'acc-gap'},
          ),
        ];

        expect(
          () => store.replaceAllEvents(corruptEvents),
          throwsA(isA<StorageFailure>()),
        );

        // التأكد من أن الدفتر لم يمس ولم يتأثر بالفشل
        final eventsAfter = await store.readAll();
        expect(eventsAfter.length, equals(1));
        expect(eventsAfter.first.payload['accountId'], equals('acc-orig-1'));
      },
    );

    test(
      '3. التراجع الذري للأحداث إذا فشلت استعادة الإعدادات في restoreBackup دون ترك حالة مالية جزئية',
      () async {
        final service = BackupRestoreService(
          eventStore: store,
          settingsRepository: settingsRepo,
          appDirectories: appDirectories,
        );

        // إنشاء نسخة احتياطية صالحة
        final backupFile = await service.createEncryptedBackup(
          password: 'ValidPassword123!',
        );

        // إضافة حدث إضافي للدفتر الأصلي
        await store.append(
          eventType: LedgerEventTypes.transactionRecorded,
          payload: {
            'transactionId': 'tx-unique-local',
            'type': 'expense',
            'amountNewSypQirsh': 5000,
            'accountId': 'acc-orig-1',
            'occurredAtUtc': DateTime.now().toUtc().toIso8601String(),
            'source': 'manual',
          },
        );
        expect((await store.readAll()).length, equals(2));

        // مهايئ مستودع إعدادات يفشل عمداً عند الاستعادة
        final failingSettingsRepo = _FailingSettingsRepository(
          settingsRepo,
          failOnSave: true,
        );
        final failingService = BackupRestoreService(
          eventStore: store,
          settingsRepository: failingSettingsRepo,
          appDirectories: appDirectories,
        );

        // تنفيذ الاستعادة مع الإخفاق في خطوة الإعدادات
        expect(
          () => failingService.restoreBackup(
            backupFile: backupFile,
            password: 'ValidPassword123!',
          ),
          throwsA(isA<StorageFailure>()),
        );

        // التأكد من التراجع الذري: الدفتر عاد لحالته الكاملة (2 أحداث) ولم يترك في حالة جزئية ممسوحة
        final eventsAfterFailedSettings = await store.readAll();
        expect(eventsAfterFailedSettings.length, equals(2));
        expect(
          eventsAfterFailedSettings.last.payload['transactionId'],
          equals('tx-unique-local'),
        );
      },
    );

    test(
      'a corrupt complete line leaves both active and rollback files intact',
      () async {
        final logDirectory = await appDirectories.getEventLogDir();
        final segment = File('${logDirectory.path}/segment-000001.jsonl');
        final backup = await segment.copy('${segment.path}.bak');
        final before = await backup.readAsBytes();
        final original = await segment.readAsString();
        final corrupt = original.replaceFirst('100000', '100001');
        expect(corrupt, isNot(original));
        await segment.writeAsString(corrupt, flush: true);
        final reopened = LocalEventStore(logDirectory);
        addTearDown(reopened.dispose);
        await expectLater(reopened.init(), throwsA(isA<CorruptDataFailure>()));
        expect(await segment.readAsString(), corrupt);
        expect(await backup.readAsBytes(), before);
      },
    );

    test(
      'confirmed recovery restores a verified backup and preserves the raw files encrypted',
      () async {
        const password = 'SyntheticSafety2026';
        final source = BackupRestoreService(
          eventStore: store,
          settingsRepository: settingsRepo,
          appDirectories: appDirectories,
        );
        final good = (await store.readAll()).single;
        final encryptedBackup = await source.createEncryptedBackup(
          password: password,
        );
        final logDirectory = await appDirectories.getEventLogDir();
        final segment = File('${logDirectory.path}/segment-000001.jsonl');
        final original = await segment.readAsString();
        final damaged = original.replaceFirst('100000', '100001');
        await segment.copy('${segment.path}.bak');
        await segment.writeAsString(damaged, flush: true);
        await settingsRepo.saveSettings(
          const AppSettings(onboardingCompleted: true, reducedMotion: true),
        );
        final reopened = LocalEventStore(logDirectory);
        addTearDown(reopened.dispose);
        final recovery = BackupRestoreService(
          eventStore: reopened,
          settingsRepository: settingsRepo,
          appDirectories: appDirectories,
        );
        expect(
          (await recovery.previewBackup(
            backupFile: encryptedBackup,
            password: password,
          )).integrityVerified,
          isTrue,
        );
        await expectLater(reopened.init(), throwsA(isA<CorruptDataFailure>()));
        await recovery.restoreBackup(
          backupFile: encryptedBackup,
          password: password,
          recoverCorruptLedger: true,
        );
        expect((await reopened.readAll()).single.checksum, good.checksum);
        expect((await settingsRepo.loadSettings()).reducedMotion, isTrue);
        final backups = await appDirectories.getBackupsDir();
        final snapshots = await Directory(
          '${backups.path}/safety_snapshots',
        ).list().toList();
        final raw = AuthenticatedCipher.decrypt(
          package: await (snapshots.single as File).readAsBytes(),
          password: password,
        );
        final files =
            (jsonDecode(utf8.decode(raw))
                    as Map<String, dynamic>)['rawLedgerFiles']
                as Map<String, dynamic>;
        expect(
          utf8.decode(base64Decode(files['segment-000001.jsonl'] as String)),
          damaged,
        );
        expect(
          utf8.decode(
            base64Decode(files['segment-000001.jsonl.bak'] as String),
          ),
          original,
        );
      },
    );

    for (final blockedName in [
      'segment-000001.jsonl.restore_tmp',
      'segment-000001.jsonl.bak.restore_tmp',
      'segment-000001.jsonl.bak',
    ]) {
      test(
        'staging failure at $blockedName preserves the complete ledger',
        () async {
          final logDirectory = await appDirectories.getEventLogDir();
          final segment = File('${logDirectory.path}/segment-000001.jsonl');
          final before = await segment.readAsBytes();
          final current = (await store.readAll()).single;
          final replacement = EventEnvelope.create(
            schemaVersion: current.schemaVersion,
            eventId: 'synthetic-restore',
            sequence: current.sequence,
            eventType: current.eventType,
            occurredAtUtc: current.occurredAtUtc,
            idempotencyKey: 'restore:synthetic',
            payload: {...current.payload, 'accountId': 'replacement'},
          );
          final obstruction = Directory('${logDirectory.path}/$blockedName');
          await obstruction.create();
          await expectLater(
            store.replaceAllEvents([replacement]),
            throwsA(isA<StorageFailure>()),
          );
          expect(await segment.readAsBytes(), before);
          final reopened = LocalEventStore(logDirectory);
          addTearDown(reopened.dispose);
          expect((await reopened.readAll()).single.checksum, current.checksum);

          await obstruction.delete();
          await reopened.replaceAllEvents([replacement]);
          expect(
            (await reopened.readAll()).single.checksum,
            replacement.checksum,
          );
          expect(await File('${segment.path}.bak').readAsBytes(), before);
        },
      );
    }
  });
}
