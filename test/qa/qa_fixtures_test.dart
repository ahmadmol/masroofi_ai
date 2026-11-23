import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/data_integrity_report.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/qa/qa_fixtures.dart';

void main() {
  final date = DateTime(2026, 11, 20);

  for (final fixture in QaFixture.values) {
    test('${fixture.name} has the expected synthetic ledger size', () {
      final events = buildQaEvents(fixture, date);
      expect(events.every((event) => event.verifyChecksum()), isTrue);
      final model = LedgerProjection.project(events);
      expect(
        model.categories.values.where((category) => !category.isBuiltIn).length,
        fixture.categories,
      );
      expect(model.accounts.length, fixture.accounts);
      expect(model.transactions.length, fixture.transactions);
    });
  }

  test('small matches the accounting example in the project documentation', () {
    final model = LedgerProjection.project(
      buildQaEvents(QaFixture.small, date),
    );
    expect(model.getAccountBalanceQirsh('qa-account-0'), 850000);
    expect(model.getAccountBalanceQirsh('qa-account-1'), 290000);
    expect(model.getTotalReceivablesRemainingQirsh(), 60000);
    expect(model.getTotalNetWealthQirsh(), 1200000);
    expect(model.totalIncomeQirsh, 300000);
    expect(model.totalExpensesQirsh, 200000);
  });

  test('large seeds a real store and reloads without rewriting data', () async {
    final support = await Directory.systemTemp.createTemp('masroofi-qa-large-');
    final dirs = AppDirectories(overrideBaseDir: support);
    final store = LocalEventStore(await dirs.getEventLogDir());
    addTearDown(() async {
      await store.dispose();
      await support.delete(recursive: true);
    });

    await seedQaFixture(QaFixture.large, dirs, store);
    final reporter = DataIntegrityReport(store: store, directories: dirs);
    final first = await reporter.read();
    expect(first['activeTransactionCount'], 5000);
    expect(first['accountCount'], 10);
    expect(first['draftCount'], 4);

    await seedQaFixture(QaFixture.medium, dirs, store);
    expect(await reporter.read(), first);
  });
}
