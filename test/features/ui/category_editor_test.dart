import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/features/categories/data/category_repository.dart';
import 'package:masroofi_ai/features/categories/domain/category.dart';
import 'package:masroofi_ai/features/categories/presentation/categories_screen.dart';

class _CategoryLedger extends LedgerNotifier {
  @override
  Future<LedgerReadModel> build() async => const LedgerReadModel(
    accounts: {},
    transactions: {},
    templates: {},
    primaryAccountId: null,
    categories: {
      'fixture': Category(
        id: 'fixture',
        name: 'تصنيف من الدفتر',
        kind: CategoryKind.expense,
        iconKey: 'home',
        colorToken: 'teal',
      ),
    },
  );
}

class _RecordingCategories implements CategoriesRepository {
  String? updated;
  String? archived;

  @override
  Future<void> updateCategory({
    required String categoryId,
    String? name,
    String? iconKey,
    String? colorToken,
    int? order,
    String? idempotencyKey,
  }) async {
    expect(categoryId, 'fixture');
    expect(idempotencyKey, isNotEmpty);
    updated = name;
  }

  @override
  Future<void> archiveCategory(
    String categoryId, {
    String? idempotencyKey,
  }) async {
    expect(idempotencyKey, isNotEmpty);
    archived = categoryId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'category management edits the ledger category and confirms archive',
    (tester) async {
      final repository = _RecordingCategories();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ledgerReadModelProvider.overrideWith(_CategoryLedger.new),
            categoriesRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(home: CategoriesScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final item = find.text('تصنيف من الدفتر');
      await tester.tap(item);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'اسم فئة جديد');
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(repository.updated, 'اسم فئة جديد');

      await tester.tap(item);
      await tester.pumpAndSettle();
      await tester.tap(find.text('أرشفة'));
      await tester.pumpAndSettle();
      expect(repository.archived, isNull);
      await tester.tap(find.text('تأكيد الأرشفة'));
      await tester.pumpAndSettle();
      expect(repository.archived, 'fixture');
      expect(tester.takeException(), isNull);
    },
  );
}
