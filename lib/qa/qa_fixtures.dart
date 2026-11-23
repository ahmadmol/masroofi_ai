import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/ledger/ledger_event_types.dart';
import '../core/storage/app_directories.dart';
import '../core/storage/event_envelope.dart';
import '../core/storage/local_event_store.dart';
import '../core/storage/storage_version.dart';
import '../features/settings/data/app_settings_repository.dart';
import '../features/voice_capture/data/voice_draft_store.dart';

enum QaFixture {
  empty(0, 0, 0),
  small(3, 2, 2),
  medium(500, 4, 10),
  large(5000, 10, 30),
  obligations(3, 2, 2),
  storage(3, 2, 2);

  const QaFixture(this.transactions, this.accounts, this.categories);

  final int transactions;
  final int accounts;
  final int categories;
}

Future<void> seedQaFixture(
  QaFixture scenario,
  AppDirectories directories,
  LocalEventStore store,
) async {
  if (scenario == QaFixture.empty || (await store.readAll()).isNotEmpty) return;
  final date = DateTime.now();
  final settings = LocalAppSettingsRepository(appDirectories: directories);
  final previous = await settings.loadSettings();
  await settings.saveSettings(previous.copyWith(onboardingCompleted: true));
  if (scenario == QaFixture.large) {
    final support = await directories.getSupportDirectory();
    final drafts = VoiceDraftStore(
      AppDirectories.voiceDraftsDirectory(support),
    );
    for (var i = 1; i <= 4; i++) {
      await drafts.write(
        VoiceDraft(
          id: 'cap_00000000-0000-4000-8000-00000000000$i',
          createdAt: date.toUtc(),
          status: VoiceDraftStatus.readyForReview,
          title: 'مسودة تجريبية $i',
          raw: 'دفعت مئة ليرة جديدة للمواصلات',
          text: 'دفعت مئة ليرة جديدة للمواصلات',
        ),
      );
    }
  }
  if (scenario == QaFixture.storage) {
    final support = await directories.getSupportDirectory();
    final drafts = VoiceDraftStore(
      AppDirectories.voiceDraftsDirectory(support),
    );
    final audio = AppDirectories.voiceTempDirectory(support);
    final before = date.subtract(const Duration(days: 8));
    for (final (id, modified) in [
      ('cap_0a11', before),
      ('cap_0a12', before),
      ('cap_0a13', date),
    ]) {
      final file = File(p.join(audio.path, id, 'recording.wav'));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(List.filled(4096, 0));
      await file.setLastModified(modified);
    }
    await drafts.write(
      VoiceDraft(
        id: 'cap_0a12',
        createdAt: before.toUtc(),
        status: VoiceDraftStatus.waitingForModel,
      ),
    );
  }
  await store.replaceAllEvents(buildQaEvents(scenario, date));
}

List<EventEnvelope> buildQaEvents(QaFixture scenario, DateTime localDate) {
  if (scenario == QaFixture.empty) return [];
  final date = DateTime(
    localDate.year,
    localDate.month,
    localDate.day,
    12,
  ).toUtc();
  final events = <EventEnvelope>[];

  void add(String type, Map<String, Object?> payload, {DateTime? at}) {
    final sequence = events.length + 1;
    events.add(
      EventEnvelope.create(
        schemaVersion: StorageVersion.currentEventStoreSchemaVersion,
        eventId: 'qa-fixture-$sequence',
        sequence: sequence,
        eventType: type,
        occurredAtUtc: at ?? date,
        idempotencyKey: 'qa:fixture:$sequence',
        payload: payload,
      ),
    );
  }

  void transaction(
    int number,
    String type,
    int qirsh,
    int account, {
    int? destination,
    int? category,
    DateTime? at,
  }) {
    add(LedgerEventTypes.transactionRecorded, {
      'transactionId': 'qa-transaction-$number',
      'revision': 1,
      'type': type,
      'amountNewSypQirsh': qirsh,
      'accountId': 'qa-account-$account',
      if (destination != null) 'toAccountId': 'qa-account-$destination',
      if (category != null) 'categoryId': 'qa-category-$category',
      'occurredAtUtc': (at ?? date).toIso8601String(),
      'source': 'manual',
    }, at: at);
  }

  for (var i = 0; i < scenario.accounts; i++) {
    add(LedgerEventTypes.accountCreated, {
      'accountId': 'qa-account-$i',
      'name': 'حساب تجريبي ${i + 1}',
      'type': i == 0 ? 'cash' : 'wallet',
      'openingBalanceQirsh': i == 0 ? 1000000 : 100000,
      'isPrimary': i == 0,
    });
  }
  for (var i = 0; i < scenario.categories; i++) {
    add(LedgerEventTypes.categoryCreated, {
      'categoryId': 'qa-category-$i',
      'name': i == 0 ? 'مواصلات تجريبية' : 'تصنيف تجريبي ${i + 1}',
      'kind': i == 1 ? 'income' : 'expense',
      'iconKey': 'other',
      'colorToken': 'primary',
      'order': i,
    });
  }

  transaction(0, 'income', 300000, 0, category: 1);
  transaction(1, 'expense', 200000, 0, category: 0);
  transaction(2, 'transfer', 150000, 0, destination: 1);
  add(LedgerEventTypes.debtCreated, {
    'debtId': 'qa-debt',
    'type': 'lend',
    'contactName': 'طرف تجريبي',
    'amountNewSypQirsh': 100000,
    'accountId': 'qa-account-0',
    'createdAtUtc': date.toIso8601String(),
    'occurredAtUtc': date.toIso8601String(),
  });
  add(LedgerEventTypes.debtPaymentRecorded, {
    'debtId': 'qa-debt',
    'paymentId': 'qa-debt-payment',
    'amountNewSypQirsh': 40000,
    'accountId': 'qa-account-1',
    'paidAtUtc': date.toIso8601String(),
  });
  add(LedgerEventTypes.budgetCreated, {
    'budgetId': 'qa-budget',
    'categoryId': 'qa-category-0',
    'amountNewSypQirsh': 250000,
    'year': localDate.year,
    'month': localDate.month,
    'createdAtUtc': date.toIso8601String(),
  });
  if (scenario != QaFixture.small) {
    add(LedgerEventTypes.recurringObligationCreated, {
      'obligationId': 'qa-obligation',
      'title': 'التزام تجريبي',
      'amountNewSypQirsh': 10000,
      'categoryId': 'qa-category-0',
      'frequency': 'monthly',
      'dueDay': 15,
      'createdAtUtc': date.toIso8601String(),
    });
  }
  if (scenario == QaFixture.obligations) {
    for (final (frequency, title) in [
      ('weekly', 'التزام أسبوعي قديم تجريبي'),
      ('yearly', 'التزام سنوي قديم تجريبي'),
    ]) {
      add(LedgerEventTypes.recurringObligationCreated, {
        'obligationId': 'qa-legacy-$frequency',
        'title': title,
        'amountNewSypQirsh': 3450,
        'categoryId': 'qa-category-0',
        'frequency': frequency,
        'dueDay': 15,
        'createdAtUtc': date.toIso8601String(),
      });
    }
  }
  for (var i = 3; i < scenario.transactions; i++) {
    final income = i % 5 == 0;
    final category = i % scenario.categories;
    transaction(
      i,
      income ? 'income' : 'expense',
      100 + i % 10000,
      i % scenario.accounts,
      category: income ? 1 : (category == 1 ? 0 : category),
      at: date.subtract(Duration(days: i % 180)),
    );
  }
  return events;
}
