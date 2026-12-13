import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/domain/app_settings.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../../features/transactions/domain/financial_transaction.dart';
import '../ledger/ledger_projection.dart';
import '../ledger/ledger_read_model_provider.dart';
import '../money/money_amount.dart';
import '../money/money_formatter.dart';
import 'notification_item.dart';

/// غلاف رقيق حول إشعارات النظام — قابل للاستبدال في الاختبارات.
abstract interface class SystemNotifier {
  Future<void> show({
    required int id,
    required String title,
    required String body,
  });
}

class LocalSystemNotifier implements SystemNotifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<bool>? _ready;

  static const _channel = AndroidNotificationDetails(
    'masroofi_transactions',
    'حركات مالية',
    channelDescription: 'إشعار عند تسجيل كل مصروف أو دخل أو سحب',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    category: AndroidNotificationCategory.status,
    visibility: NotificationVisibility.private,
    styleInformation: BigTextStyleInformation(''),
  );

  Future<bool> _init() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_voice_mic'),
        ),
      );
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.requestNotificationsPermission();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final ok = await (_ready ??= _init());
    if (!ok) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(android: _channel),
      );
    } catch (_) {}
  }
}

final systemNotifierProvider = Provider<SystemNotifier>(
  (_) => LocalSystemNotifier(),
);

/// إشعارات الحركات المسجلة في هذه الجلسة (تظهر في مركز الإشعارات).
final transactionAlertsProvider =
    NotifierProvider<TransactionAlerts, List<NotificationItem>>(
      TransactionAlerts.new,
    );

/// يراقب الدفتر: كل حركة جديدة ← إشعار نظام + بند في مركز الإشعارات.
class TransactionAlerts extends Notifier<List<NotificationItem>> {
  Set<String>? _known;

  @override
  List<NotificationItem> build() {
    ref.listen<AsyncValue<LedgerReadModel>>(ledgerReadModelProvider, (_, next) {
      final ledger = next.asData?.value;
      if (ledger != null) _onLedger(ledger);
    }, fireImmediately: true);
    return const [];
  }

  void _onLedger(LedgerReadModel ledger) {
    final ids = ledger.transactions.keys.toSet();
    final known = _known;
    _known = ids;
    if (known == null) return; // أول تحميل: لا إشعارات للسجل القديم.
    final fresh = ids.difference(known);
    if (fresh.isEmpty) return;
    final settings = ref.read(settingsControllerProvider).asData?.value;
    if (settings == null ||
        !settings.notificationsEnabled ||
        !settings.transactionAlertsEnabled) {
      return;
    }
    final recentCutoff = DateTime.now().toUtc().subtract(
      const Duration(minutes: 5),
    );
    for (final id in fresh) {
      final tx = ledger.transactions[id];
      if (tx == null ||
          tx.isDeleted ||
          tx.createdAtUtc.isBefore(recentCutoff)) {
        continue;
      }
      final item = describe(tx, ledger, settings);
      state = [item, ...state].take(30).toList();
      unawaited(
        ref
            .read(systemNotifierProvider)
            .show(
              id: id.hashCode & 0x7fffffff,
              title: item.title,
              body: item.body,
            ),
      );
    }
  }

  /// نص الإشعار (عام للاختبار).
  static NotificationItem describe(
    FinancialTransaction tx,
    LedgerReadModel ledger,
    AppSettings settings,
  ) {
    final hide = settings.hideSensitiveAmountsInNotifications;
    String money(int q) => hide
        ? '•••'
        : MoneyFormatter.format(
            amount: MoneyAmount.fromQirsh(q),
            era: tx.displayCurrency,
            abbreviateCurrency: true,
          );
    final cat = tx.categoryId == null ? null : ledger.categories[tx.categoryId];
    final account = ledger.accounts[tx.accountId];
    final balance = ledger.getAccountBalanceQirsh(tx.accountId);
    final what = (tx.note?.trim().isNotEmpty ?? false)
        ? tx.note!.trim()
        : cat?.name;
    final title = switch (tx.type) {
      TransactionType.expense => 'مصروف ${money(tx.amountNewSypQirsh)}',
      TransactionType.income => 'دخل ${money(tx.amountNewSypQirsh)}',
      TransactionType.transfer => 'سحب/تحويل ${money(tx.amountNewSypQirsh)}',
    };
    final parts = <String>[
      ?what,
      if (account != null) 'من ${account.name}',
      if (balance != null) 'المتبقي ${money(balance)}',
    ];
    return NotificationItem(
      id: 'tx_${tx.id}',
      type: NotificationType.transactionLogged,
      title: title,
      body: parts.join(' · '),
      createdAtUtc: tx.createdAtUtc,
      metadata: {'transactionId': tx.id},
    );
  }
}
