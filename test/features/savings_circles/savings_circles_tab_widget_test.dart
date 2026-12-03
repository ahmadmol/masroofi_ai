import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_projection.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/features/savings_circles/data/savings_circles_repository.dart';
import 'package:masroofi_ai/features/savings_circles/domain/savings_circle.dart';
import 'package:masroofi_ai/features/savings_circles/presentation/savings_circles_tab_view.dart';

class _MemoryRepo implements SavingsCirclesRepository {
  _MemoryRepo(this.circles);

  List<SavingsCircle> circles;
  int saves = 0;

  @override
  Future<List<SavingsCircle>> loadAll() async => circles;

  @override
  Future<void> saveAll(List<SavingsCircle> next) async {
    saves++;
    circles = next;
  }
}

class _EmptyLedger extends LedgerNotifier {
  @override
  Future<LedgerReadModel> build() async => const LedgerReadModel(
    accounts: {},
    transactions: {},
    templates: {},
    primaryAccountId: null,
    categories: {},
  );
}

void main() {
  testWidgets('circle card shows round and records this month payment', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(480, 1600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime.now();
    final repo = _MemoryRepo([
      SavingsCircle(
        id: 'c1',
        name: 'جمعية الجيران',
        monthlyShareQirsh: 500000,
        membersCount: 10,
        myTurnIndex: 7,
        startMonth: DateTime(now.year, now.month - 2),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savingsCirclesRepositoryProvider.overrideWithValue(repo),
          ledgerReadModelProvider.overrideWith(_EmptyLedger.new),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: SavingsCirclesTabView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('جمعية الجيران'), findsOneWidget);
    expect(find.text('الدور 3 من 10'), findsOneWidget);
    expect(find.textContaining('دوري: الشهر 7'), findsOneWidget);

    await tester.tap(find.text('سجّلت دفعة هذا الشهر'));
    await tester.pumpAndSettle();
    expect(find.text('قسط الدور 3'), findsOneWidget);
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();

    expect(repo.saves, 1);
    expect(repo.circles.single.isRoundPaid(3), isTrue);
    expect(find.text('قسط هالشهر مسجّل ✓'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty state invites adding a circle', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savingsCirclesRepositoryProvider.overrideWithValue(_MemoryRepo([])),
        ],
        child: const MaterialApp(home: Scaffold(body: SavingsCirclesTabView())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ما عندك جمعيات'), findsOneWidget);
    await tester.tap(find.text('إضافة جمعية'));
    await tester.pumpAndSettle();
    expect(find.text('جمعية جديدة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
