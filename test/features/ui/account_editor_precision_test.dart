import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/features/accounts/data/event_sourced_accounts_repository.dart';
import 'package:masroofi_ai/features/accounts/domain/financial_account.dart';
import 'package:masroofi_ai/features/accounts/presentation/account_editor_sheet.dart';

class _RecordingAccountsRepository implements AccountsRepository {
  String? renamedTo;
  final renameKeys = <String?>[];
  int balanceWrites = 0;

  @override
  Future<void> renameAccount({
    required String accountId,
    required String newName,
    String? idempotencyKey,
  }) async {
    renamedTo = newName;
    renameKeys.add(idempotencyKey);
  }

  @override
  Future<void> setOpeningBalance({
    required String accountId,
    required int? openingBalanceQirsh,
    String? idempotencyKey,
  }) async {
    balanceWrites++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final opening in [100042, -100042]) {
    testWidgets('renaming preserves all opening qirsh for $opening', (
      tester,
    ) async {
      final repository = _RecordingAccountsRepository();
      final account = FinancialAccount(
        id: 'fixture-account',
        name: 'حساب تجريبي',
        createdAtUtc: DateTime.utc(2026, 1, 1),
        openingBalanceQirsh: opening,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [accountsRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () =>
                      AccountEditorSheet.show(context, initialAccount: account),
                  child: const Text('تعديل الحساب'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('تعديل الحساب'));
      await tester.pumpAndSettle();
      expect(
        find.text(opening < 0 ? '- 1,000.42' : '1,000.42'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).first, 'اسم تجريبي جديد');
      final save = find.text('حفظ التعديلات');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      final position = tester.getCenter(save.hitTestable());
      await tester.tapAt(position);
      // The first tap starts closing the sheet. Repeat at the same coordinates.
      await tester.tapAt(position);
      await tester.pumpAndSettle();
      expect(repository.renamedTo, 'اسم تجريبي جديد');
      expect(repository.renameKeys.single, startsWith('form:acc_rename:'));
      expect(repository.balanceWrites, 0);
    });
  }
}
