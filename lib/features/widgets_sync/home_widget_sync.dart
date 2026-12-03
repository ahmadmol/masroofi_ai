import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ledger/ledger_projection.dart';
import '../../core/ledger/ledger_read_model_provider.dart';
import '../../core/money/money_amount.dart';
import '../../core/money/money_formatter.dart';
import '../../core/platform/home_entry_bridge.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../../features/transactions/domain/financial_transaction.dart';

/// مصروف اليوم المحلي (بالقروش).
int todayExpenseQirsh(LedgerReadModel ledger, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final start = DateTime(n.year, n.month, n.day);
  return ledger.activeTransactions
      .where((t) =>
          t.type == TransactionType.expense &&
          !t.occurredAtUtc.toLocal().isBefore(start))
      .fold(0, (s, t) => s + t.amountNewSypQirsh);
}

/// يزامن أداة الشاشة الرئيسية مع الدفتر وحالة تفعيل نقاط الدخول.
final homeWidgetSyncProvider = Provider<void>((ref) {
  final bridge = ref.watch(homeEntryBridgeProvider);
  final enabled = ref.watch(
    settingsControllerProvider.select(
      (s) => s.asData?.value.homeEntryPointsEnabled,
    ),
  );
  final masked = ref.watch(
    settingsControllerProvider.select(
      (s) => s.asData?.value.maskAmountsOnDashboard ?? false,
    ),
  );
  if (enabled != null) unawaited(bridge.setEntryPointsEnabled(enabled));

  final ledger = ref.watch(ledgerReadModelProvider).asData?.value;
  if (ledger == null || enabled == false) return;
  String fmt(int? q) => q == null
      ? '—'
      : masked
          ? '••••'
          : MoneyFormatter.format(
              amount: MoneyAmount.fromQirsh(q),
              abbreviateCurrency: true,
            );
  unawaited(bridge.updateWidget(
    todaySpent: fmt(todayExpenseQirsh(ledger)),
    remaining: fmt(ledger.getTotalKnownBalanceQirsh()),
  ));
});
