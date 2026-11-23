import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/categories/data/category_repository.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';
import 'package:masroofi_ai/features/transactions/domain/financial_transaction.dart';

void main() {
  test(
    'edited and archived categories keep their original transaction references',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'masroofi-category-',
      );
      final store = LocalEventStore(directory);
      addTearDown(() async {
        await store.dispose();
        await directory.delete(recursive: true);
      });
      final categories = EventSourcedCategoriesRepository(store);
      final transactions = EventSourcedTransactionsRepository(store);
      await store.append(
        eventType: LedgerEventTypes.accountCreated,
        payload: {'accountId': 'fixture-account', 'name': 'حساب تجريبي'},
      );
      Future<void> create() => categories.createCategory(
        name: 'فئة تجريبية',
        kind: CategoryKind.expense,
        iconKey: 'category',
        colorToken: 'teal',
        idempotencyKey: 'form:category-create:fixture',
      );
      await Future.wait([create(), create()]);
      final created = LedgerProjection.project(await store.readAll());
      final category = created.categories.values.singleWhere(
        (category) => !category.isBuiltIn,
      );
      final transaction = await transactions.recordTransaction(
        type: TransactionType.expense,
        amountNewSypQirsh: 123,
        accountId: 'fixture-account',
        categoryId: category.id,
        occurredAtUtc: DateTime.utc(2026, 1, 1),
      );
      await categories.updateCategory(
        categoryId: category.id,
        name: 'اسم تجريبي جديد',
      );
      await categories.archiveCategory(category.id);

      final archived = LedgerProjection.project(await store.readAll());
      expect(archived.categories[category.id]?.name, 'اسم تجريبي جديد');
      expect(archived.categories[category.id]?.archived, isTrue);
      expect(
        archived.getActiveCategories(CategoryKind.expense).map((cat) => cat.id),
        isNot(contains(category.id)),
      );
      expect(archived.transactions[transaction]?.categoryId, category.id);
      expect(archived.totalExpensesQirsh, 123);
    },
  );
}
