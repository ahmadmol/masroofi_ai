import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/ledger/ledger_event_types.dart';
import '../../../core/platform/installed_app_info.dart';
import '../../../core/security/authenticated_cipher.dart';
import '../../../core/storage/app_directories.dart';
import '../../../core/storage/event_envelope.dart';
import '../../../core/storage/local_event_store.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../../../core/storage/storage_failure.dart';
import '../../../core/storage/storage_version.dart';
import '../../settings/data/app_settings_repository.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../voice_capture/data/local_audio_recorder_service.dart';
import '../../voice_capture/data/voice_draft_store.dart';
import '../domain/backup_manifest.dart';
import '../domain/backup_payload.dart';

typedef AudioCleanupCandidate = ({String path, DateTime modified, int bytes});

final backupRestoreServiceProvider = Provider<BackupRestoreService>((ref) {
  final eventStore = ref.watch(localEventStoreProvider);
  final settingsRepo = ref.watch(appSettingsRepositoryProvider);
  final directories = ref.watch(appDirectoriesProvider);
  return BackupRestoreService(
    eventStore: eventStore,
    settingsRepository: settingsRepo,
    appDirectories: directories,
    readInstalledAppInfo: InstalledAppInfo.read,
  );
}, retry: (_, _) => null);

/// خدمة النسخ الاحتياطي المشفر والاستعادة والتصدير
class BackupRestoreService {
  BackupRestoreService({
    required this.eventStore,
    required this.settingsRepository,
    required this.appDirectories,
    this.appVersion = 'unknown',
    this.readInstalledAppInfo,
  });

  final LocalEventStore eventStore;
  final AppSettingsRepository settingsRepository;
  final AppDirectories appDirectories;
  final String appVersion;
  final Future<InstalledAppInfo?> Function()? readInstalledAppInfo;

  Future<String> _reportedAppVersion() async {
    final info = await readInstalledAppInfo?.call();
    return info == null
        ? appVersion
        : '${info.versionName}+${info.versionCode}';
  }

  static Future<bool> hasBackupHeader(File file) async {
    final header = utf8.encode(AuthenticatedCipher.magicHeader);
    final reader = await file.open();
    try {
      final bytes = await reader.read(header.length);
      if (bytes.length != header.length) return false;
      for (var i = 0; i < header.length; i++) {
        if (bytes[i] != header[i]) return false;
      }
      return true;
    } finally {
      await reader.close();
    }
  }

  /// حساب بصمة التجزئة SHA-256 لقائمة الأحداث
  static String calculateEventsHash(List<EventEnvelope> events) {
    final bytes = utf8.encode(events.map((e) => e.toNdJsonLine()).join('\n'));
    return sha256.convert(bytes).toString();
  }

  /// إنشاء نسخة احتياطية مشفرة بكلمة مرور المستخدم
  Future<File> createEncryptedBackup({
    required String password,
    String? description,
    Directory? targetDir,
  }) async {
    if (password.trim().isEmpty) {
      throw ArgumentError('كلمة المرور لا يمكن أن تكون فارغة');
    }

    final events = await eventStore.readAll();
    final settings = await settingsRepository.loadSettings();
    final ledger = LedgerProjection.project(events);

    final eventsHash = calculateEventsHash(events);

    final manifest = BackupManifest(
      backupVersion: 1,
      appVersion: await _reportedAppVersion(),
      createdAtUtc: DateTime.now().toUtc(),
      eventCount: events.length,
      transactionCount: ledger.transactions.length,
      accountCount: ledger.accounts.length,
      debtCount: ledger.debts.length,
      budgetCount: ledger.budgets.length,
      obligationCount: ledger.recurringObligations.length,
      eventsHash: eventsHash,
      description: description,
    );

    final payload = BackupPayload(
      manifest: manifest,
      settings: settings.toJson(),
      events: events.map((e) => e.toJson()).toList(),
    );

    final jsonString = jsonEncode(payload.toJson());
    final plaintextBytes = Uint8List.fromList(utf8.encode(jsonString));

    final encryptedBytes = AuthenticatedCipher.encrypt(
      plaintext: plaintextBytes,
      password: password,
    );

    final dir = targetDir ?? await appDirectories.getBackupsDir();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final timestampStr = DateTime.now().toIso8601String().replaceAll(':', '-');
    final file = File('${dir.path}/masroofi_backup_$timestampStr.masroofi_bak');
    await file.writeAsBytes(encryptedBytes, flush: true);

    return file;
  }

  /// استرجاع قائمة ملفات النسخ الاحتياطية المتوفرة في مجلد backups
  Future<List<File>> listAvailableBackups({Directory? targetDir}) async {
    final dir = targetDir ?? await appDirectories.getBackupsDir();
    if (!await dir.exists()) {
      return [];
    }
    final entities = dir.listSync();
    final files = entities
        .whereType<File>()
        .where(
          (f) => f.path.endsWith('.masroofi_bak') || f.path.endsWith('.mbak'),
        )
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  /// معاينة محتوى النسخة الاحتياطية قبل الاستعادة
  Future<BackupPreview> previewBackup({
    required File backupFile,
    required String password,
  }) async => (await _inspectBackup(backupFile, password)).preview;

  Future<
    ({
      BackupPreview preview,
      List<EventEnvelope> events,
      Map<String, dynamic> settings,
    })
  >
  _inspectBackup(File backupFile, String password) async {
    if (!await backupFile.exists()) {
      throw StorageFailure(
        'ملف النسخة الاحتياطية غير موجود: ${backupFile.path}',
      );
    }

    final encryptedBytes = await backupFile.readAsBytes();
    final decryptedBytes = AuthenticatedCipher.decrypt(
      package: encryptedBytes,
      password: password,
    );

    final jsonString = utf8.decode(decryptedBytes);
    final payloadJson = jsonDecode(jsonString) as Map<String, dynamic>;
    final payload = BackupPayload.fromJson(payloadJson);
    final manifest = payload.manifest;
    final savedManifest = payloadJson['manifest'] as Map<String, dynamic>;

    final reconstructedEvents = <EventEnvelope>[];
    var integrityVerified = true;
    var isCompatible =
        manifest.backupVersion <= 1 &&
        ((payload.settings['schemaVersion'] as int?) ?? 1) <=
            StorageVersion.currentSettingsSchemaVersion;

    for (final eventMap in payload.events) {
      try {
        final envelope = EventEnvelope.fromJson(eventMap);
        if (envelope.schemaVersion >
                StorageVersion.currentEventStoreSchemaVersion ||
            !LedgerEventTypes.supportedV1.contains(envelope.eventType)) {
          isCompatible = false;
        }
        if (envelope.sequence != reconstructedEvents.length + 1 ||
            !envelope.verifyChecksum()) {
          integrityVerified = false;
        }
        reconstructedEvents.add(envelope);
      } catch (_) {
        integrityVerified = false;
      }
    }

    // مطابقة الـ Hash الإجمالي للأحداث
    final computedHash = calculateEventsHash(reconstructedEvents);
    if (computedHash != payload.manifest.eventsHash) {
      integrityVerified = false;
    }

    final ledger = isCompatible && integrityVerified
        ? LedgerProjection.project(reconstructedEvents)
        : null;
    if (ledger != null) {
      final counts = {
        'eventCount': reconstructedEvents.length,
        'transactionCount': ledger.transactions.length,
        'accountCount': ledger.accounts.length,
        'debtCount': ledger.debts.length,
        'budgetCount': ledger.budgets.length,
        'obligationCount': ledger.recurringObligations.length,
      };
      integrityVerified = counts.entries.every(
        (entry) =>
            !savedManifest.containsKey(entry.key) ||
            savedManifest[entry.key] == entry.value,
      );
    }

    DateTime? earliest;
    DateTime? latest;
    if (ledger != null) {
      for (final tx in ledger.transactions.values) {
        if (earliest == null || tx.occurredAtUtc.isBefore(earliest)) {
          earliest = tx.occurredAtUtc;
        }
        if (latest == null || tx.occurredAtUtc.isAfter(latest)) {
          latest = tx.occurredAtUtc;
        }
      }
    }

    final warning = !isCompatible
        ? 'تتطلب هذه النسخة الاحتياطية إصداراً أحدث من مصروفي.'
        : (!integrityVerified
              ? 'تعذّر التحقق من عدادات النسخة أو بصمات أحداثها.'
              : null);

    return (
      preview: BackupPreview(
        manifest: manifest,
        earliestDateUtc: earliest,
        latestDateUtc: latest,
        totalIncomeNewSypQirsh: ledger?.totalIncomeQirsh ?? 0,
        totalExpenseNewSypQirsh: ledger?.totalExpensesQirsh ?? 0,
        totalNetWealthNewSypQirsh: ledger?.getTotalNetWealthQirsh(),
        isCompatible: isCompatible,
        integrityVerified: integrityVerified && isCompatible,
        compatibilityWarning: warning,
      ),
      events: reconstructedEvents,
      settings: payload.settings,
    );
  }

  /// استعادة البيانات من النسخة الاحتياطية ذرياً مع أخذ نقطة تراجع تلقائية (Safety Rollback Snapshot)
  Future<void> restoreBackup({
    required File backupFile,
    required String password,
    bool recoverCorruptLedger = false,
  }) async {
    final inspected = await _inspectBackup(backupFile, password);
    final preview = inspected.preview;
    if (!preview.isCompatible) {
      throw StorageFailure(
        preview.compatibilityWarning ?? 'النسخة غير متوافقة مع هذا الإصدار',
      );
    }
    if (!preview.integrityVerified) {
      throw StorageFailure(
        preview.compatibilityWarning ??
            'فشل التحقق من السلامة التامة للنسخة الاحتياطية (تالفة أو تم التلاعب بها). تم رفض الاستعادة لحماية الدفتر.',
      );
    }

    if (recoverCorruptLedger) {
      await _saveCorruptLedgerSnapshot(password);
      await eventStore.replaceAllEvents(
        inspected.events,
        recoverCorruptSegment: true,
      );
      return;
    }

    final currentEvents = await eventStore.readAll();

    // 1. أخذ نقطة تراجع تلقائية مشفرة لحماية دفتر المستخدم الحالي قبل أي تعديل
    try {
      await createSafetyRollbackSnapshot(password: password);
    } catch (e) {
      throw StorageFailure(
        'فشل إنشاء نقطة تراجع آمنة ومشفرة: تم إيقاف عملية الاستعادة لحماية بياناتك ($e)',
      );
    }

    // 2. استبدال الأحداث في سجل الأحداث ذرياً
    await eventStore.replaceAllEvents(inspected.events);

    // 3. استعادة وتحديث الإعدادات مع تراجع ذري عند الفشل
    if (inspected.settings.isNotEmpty) {
      try {
        final restoredSettings = AppSettings.fromJson(inspected.settings);
        await settingsRepository.saveSettings(restoredSettings);
      } catch (settingsError) {
        await eventStore.replaceAllEvents(currentEvents);
        throw StorageFailure(
          'فشل استعادة الإعدادات، تم التراجع عن استعادة الدفتر: $settingsError',
        );
      }
    }
  }

  Future<void> _saveCorruptLedgerSnapshot(String password) async {
    final logDir = eventStore.storageDir;
    final files = <String, String>{};
    for (final name in ['segment-000001.jsonl', 'segment-000001.jsonl.bak']) {
      final source = File(p.join(logDir.path, name));
      if (await source.exists()) {
        files[name] = base64Encode(await source.readAsBytes());
      }
    }
    if (files.isEmpty) {
      throw const StorageFailure('تعذّر العثور على ملفات الدفتر الحالي.');
    }
    final encrypted = AuthenticatedCipher.encrypt(
      plaintext: Uint8List.fromList(
        utf8.encode(jsonEncode({'rawLedgerFiles': files})),
      ),
      password: password,
    );
    final root = await appDirectories.getBackupsDir();
    final directory = Directory(p.join(root.path, 'safety_snapshots'));
    await directory.create(recursive: true);
    final timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    final target = File(
      p.join(directory.path, 'pre_recovery_$timestamp.masroofi_snap'),
    );
    await target.writeAsBytes(encrypted, flush: true);
  }

  /// أخذ لقطة تراجع أمان تلقائية مشفرة قبل تنفيذ الاستعادة
  Future<File> createSafetyRollbackSnapshot({required String password}) async {
    if (password.trim().isEmpty) {
      throw ArgumentError('كلمة المرور مطلوبة لتشفير نقطة التراجع');
    }

    final backupsDir = await appDirectories.getBackupsDir();
    final safetyDir = Directory('${backupsDir.path}/safety_snapshots');
    if (!await safetyDir.exists()) {
      await safetyDir.create(recursive: true);
    }

    final currentEvents = await eventStore.readAll();
    final currentSettings = await settingsRepository.loadSettings();

    final data = {
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'settings': currentSettings.toJson(),
      'events': currentEvents.map((e) => e.toJson()).toList(),
    };

    final jsonString = jsonEncode(data);
    final plaintextBytes = Uint8List.fromList(utf8.encode(jsonString));

    // تشفير نقطة التراجع لحماية الدفتر والإعدادات من التسريب المالي
    final encryptedBytes = AuthenticatedCipher.encrypt(
      plaintext: plaintextBytes,
      password: password,
    );

    final timestampStr = DateTime.now().toIso8601String().replaceAll(':', '-');
    final file = File(
      '${safetyDir.path}/pre_restore_safety_$timestampStr.masroofi_snap',
    );
    await file.writeAsBytes(encryptedBytes, flush: true);
    return file;
  }

  /// تحويل القروش بدقة تامة إلى ليرة سورية جديدة دون استخدام double نهائياً
  static String formatQirshAsNewSyp(int qirsh) {
    final isNegative = qirsh < 0;
    final absQirsh = qirsh.abs();
    final whole = absQirsh ~/ 100;
    final frac = (absQirsh % 100).toString().padLeft(2, '0');
    return '${isNegative ? '-' : ''}$whole.$frac';
  }

  /// تهيئة حقل الـ CSV وحمايته الصارمة من CSV Formula Injection
  static String escapeCsvField(String value) {
    var sanitized = value;
    if (sanitized.startsWith('=') ||
        sanitized.startsWith('+') ||
        sanitized.startsWith('-') ||
        sanitized.startsWith('@') ||
        sanitized.startsWith('\t') ||
        sanitized.startsWith('\r')) {
      sanitized = "'$sanitized";
    }
    if (sanitized.contains(',') ||
        sanitized.contains('"') ||
        sanitized.contains('\n') ||
        sanitized.contains('\r')) {
      return '"${sanitized.replaceAll('"', '""')}"';
    }
    return sanitized;
  }

  /// تصدير الحركات والديون بصيغة CSV المتوافقة مع Excel باللغة العربية
  Future<File> exportCsv({Directory? targetDir}) async {
    final events = await eventStore.readAll();
    final ledger = LedgerProjection.project(events);

    final buffer = StringBuffer();
    // UTF-8 BOM لضمان فتح الملف في Microsoft Excel باللغة العربية دون تشويه
    buffer.write('\uFEFF');

    // 1. قسم الحركات المالية
    buffer.writeln('--- سجل العمليات المالية ---');
    buffer.writeln(
      'المعرف,التاريخ,النوع,المبلغ (ليرة جديدة),المبلغ (ليرة قديمة),المبلغ (دولار),التصنيف,الحساب,الوصف,المصدر',
    );

    for (final tx in ledger.transactions.values) {
      final isUsd = tx.currencyCode == 'USD';
      final amount = formatQirshAsNewSyp(tx.amountNewSypQirsh);
      final newSyp = isUsd ? '' : amount;
      final oldSyp = isUsd ? '' : tx.amountNewSypQirsh.toString();
      final usd = isUsd ? amount : '';
      final typeLabel = escapeCsvField(tx.type.displayName);
      final category = escapeCsvField(
        ledger.categories[tx.categoryId]?.name ?? tx.categoryId ?? 'عام',
      );
      final desc = escapeCsvField(tx.note ?? '');
      final account = escapeCsvField(
        ledger.accounts[tx.accountId]?.name ?? 'غير محدد',
      );
      final date = escapeCsvField(
        tx.occurredAtUtc.toLocal().toString().split('.').first,
      );
      final source = escapeCsvField(tx.source.name);

      buffer.writeln(
        '${tx.id},$date,$typeLabel,$newSyp,$oldSyp,$usd,$category,$account,$desc,$source',
      );
    }

    buffer.writeln();

    // 2. قسم الديون والسلف
    buffer.writeln('--- سجل الديون والذمم ---');
    buffer.writeln(
      'المعرف,الطرف المعني,النوع,المبلغ الأصلي (ليرة جديدة),المبلغ المسدد,المتبقي,تاريخ النشوء,تاريخ الاستحقاق,الحالة',
    );

    for (final debt in ledger.debts.values) {
      final contact = escapeCsvField(debt.contactName);
      final typeLabel = escapeCsvField(debt.type.displayName);
      final totalNewSyp = formatQirshAsNewSyp(debt.amountNewSypQirsh);
      final settledNewSyp = formatQirshAsNewSyp(debt.settledAmountNewSypQirsh);
      final remainingNewSyp = formatQirshAsNewSyp(
        debt.remainingAmountNewSypQirsh,
      );
      final issueDate = escapeCsvField(
        debt.occurredAtUtc.toLocal().toString().split(' ').first,
      );
      final dueDate = escapeCsvField(
        debt.dueDateUtc != null
            ? debt.dueDateUtc!.toLocal().toString().split(' ').first
            : 'غير محدد',
      );
      final statusLabel = escapeCsvField(debt.status.displayName);

      buffer.writeln(
        '${debt.id},$contact,$typeLabel,$totalNewSyp,$settledNewSyp,$remainingNewSyp,$issueDate,$dueDate,$statusLabel',
      );
    }

    final baseDir = targetDir ?? await appDirectories.getBaseStorageDir();
    final exportsDir = Directory('${baseDir.path}/exports');
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }

    final timestampStr = DateTime.now().toIso8601String().replaceAll(':', '-');
    final file = File('${exportsDir.path}/masroofi_export_$timestampStr.csv');
    await file.writeAsString(buffer.toString(), flush: true);

    return file;
  }

  /// تصدير كامل الدفتر بصيغة JSON مهيكلة ونظيفة
  Future<File> exportJson({Directory? targetDir}) async {
    final events = await eventStore.readAll();
    final ledger = LedgerProjection.project(events);
    final settings = (await settingsRepository.loadSettings()).toJson();
    const exportableSettings = {
      'schemaVersion',
      'onboardingCompleted',
      'themeMode',
      'preferredCurrencyEra',
      'weekStartsOn',
      'reducedMotion',
      'onboardingDraft',
      'notificationsEnabled',
      'dailyReminderEnabled',
      'dailyReminderHour',
      'dailyReminderMinute',
      'budgetAlertsEnabled',
      'debtAlertsEnabled',
    };

    final exportData = {
      'exportFormatVersion': 1,
      'exportedAtUtc': DateTime.now().toUtc().toIso8601String(),
      'appVersion': await _reportedAppVersion(),
      'settings': {for (final key in exportableSettings) key: settings[key]},
      'summary': {
        'totalIncomeNewSypQirsh': ledger.totalIncomeQirsh,
        'totalExpensesNewSypQirsh': ledger.totalExpensesQirsh,
        'totalNetWealthNewSypQirsh': ledger.getTotalNetWealthQirsh(),
        'transactionsCount': ledger.transactions.length,
        'accountsCount': ledger.accounts.length,
        'debtsCount': ledger.debts.length,
        'budgetsCount': ledger.budgets.length,
        'obligationsCount': ledger.recurringObligations.length,
      },
      'events': events.map((e) => e.toJson()).toList(),
    };

    final baseDir = targetDir ?? await appDirectories.getBaseStorageDir();
    final exportsDir = Directory('${baseDir.path}/exports');
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }

    final timestampStr = DateTime.now().toIso8601String().replaceAll(':', '-');
    final file = File('${exportsDir.path}/masroofi_ledger_$timestampStr.json');
    await file.writeAsString(
      JsonEncoder.withIndent('  ').convert(exportData),
      flush: true,
    );

    return file;
  }

  Future<List<AudioCleanupCandidate>> previewTemporaryAudioCleanup() async {
    final support = await appDirectories.getSupportDirectory();
    final voice = AppDirectories.voiceTempDirectory(support);
    final draftDir = AppDirectories.voiceDraftsDirectory(support);
    for (final dir in [support, voice, draftDir]) {
      if (await FileSystemEntity.type(dir.path, followLinks: false) ==
          FileSystemEntityType.link) {
        throw const StorageFailure('رفض تنظيف التسجيلات عبر رابط رمزي');
      }
    }

    if (!await voice.exists()) return [];
    final drafts = await draftDir.exists()
        ? await VoiceDraftStore(draftDir).readAll()
        : const <VoiceDraft>[];
    final confirmedIds = {
      for (final draft in drafts)
        if (draft.status == VoiceDraftStatus.confirmed &&
            draft.candidates.isNotEmpty &&
            draft.candidates.every(
              (candidate) => candidate.committedTransactionId != null,
            ))
          draft.id,
    };
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    final eligible = <AudioCleanupCandidate>[];
    await for (final session in voice.list(followLinks: false)) {
      final id = p.basename(session.path);
      if (session is! Directory ||
          !RegExp(r'^(quick|cap)_[a-f0-9-]+$').hasMatch(id)) {
        continue;
      }
      final wav = File(p.join(session.path, 'recording.wav'));
      if (await FileSystemEntity.type(wav.path, followLinks: false) !=
          FileSystemEntityType.file) {
        continue;
      }
      final info = await wav.stat();
      if (!confirmedIds.contains(id)) {
        if (!info.modified.isBefore(cutoff)) continue;
        final names = ['$id.json', '$id.json.tmp'];
        var hasDraft = false;
        for (final name in names) {
          if (await FileSystemEntity.type(
                p.join(draftDir.path, name),
                followLinks: false,
              ) !=
              FileSystemEntityType.notFound) {
            hasDraft = true;
            break;
          }
        }
        if (hasDraft) continue;
      }
      eligible.add((path: wav.path, modified: info.modified, bytes: info.size));
    }
    return eligible;
  }

  Future<int> cleanTemporaryAudioFiles(
    List<AudioCleanupCandidate> approved,
  ) async {
    final stillEligible = (await previewTemporaryAudioCleanup()).toSet();
    final support = await appDirectories.getSupportDirectory();
    var deleted = 0;
    for (final recording in approved.toSet().intersection(stillEligible)) {
      await LocalAudioRecorderService.deleteRecording(support, recording.path);
      deleted++;
    }
    return deleted;
  }
}
