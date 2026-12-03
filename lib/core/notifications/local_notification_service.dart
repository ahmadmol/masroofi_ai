import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show appFlavor;
import '../../features/debts/domain/financial_debt.dart';
import '../../features/settings/domain/app_settings.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../../features/transactions/domain/financial_transaction.dart';
import '../ledger/ledger_projection.dart';
import '../ledger/ledger_read_model_provider.dart';
import 'notification_item.dart';
import 'push_notification_adapter.dart';
import 'transaction_alerts_service.dart';

/// مزود مهايئ الإشعارات السحابية (Push Notification Adapter)
final pushNotificationAdapterProvider = Provider<PushNotificationAdapter>((
  ref,
) {
  if (appFlavor == 'qa') return const NoopPushNotificationAdapter();
  return ref.watch(firebasePushNotificationAdapterProvider);
});

/// مزود قائمة إشعارات FCM المستلمة
final receivedPushNotificationsProvider =
    NotifierProvider<ReceivedPushNotificationsNotifier, List<NotificationItem>>(
      ReceivedPushNotificationsNotifier.new,
    );

class ReceivedPushNotificationsNotifier
    extends Notifier<List<NotificationItem>> {
  @override
  List<NotificationItem> build() {
    final adapter = ref.watch(pushNotificationAdapterProvider);
    if (!adapter.isAvailable) return const [];

    void addMessage(Map<String, dynamic> payload) {
      final title = (payload['title'] as String?) ?? 'إشعار سحابي جديد';
      final body = (payload['body'] as String?) ?? '';
      final messageId =
          (payload['messageId'] as String?) ??
          'fcm_${DateTime.now().microsecondsSinceEpoch}';
      if (state.any((item) => item.id == messageId)) return;

      final item = NotificationItem(
        id: messageId,
        type: NotificationType.systemNotice,
        title: title,
        body: body,
        createdAtUtc: DateTime.now().toUtc(),
        metadata: (payload['data'] as Map<String, dynamic>?) ?? {},
      );

      state = [item, ...state];
    }

    final foreground = adapter.onMessageReceived.listen(addMessage);
    final opened = adapter.onMessageOpenedApp.listen(addMessage);
    ref.onDispose(() {
      unawaited(foreground.cancel());
      unawaited(opened.cancel());
    });
    ref.listen(
      settingsControllerProvider.select((settings) {
        return settings.value?.fcmPushEnabled ?? false;
      }),
      (_, enabled) {
        if (!enabled) clear();
      },
    );
    return const [];
  }

  void clear() => state = const [];
}

/// مزود خدمة الإشعارات المحلية
final localNotificationServiceProvider = Provider<LocalNotificationService>((
  ref,
) {
  final pushAdapter = ref.watch(pushNotificationAdapterProvider);
  return LocalNotificationService(pushAdapter: pushAdapter);
});

/// مزود قائمة التنبيهات والإشعارات النشطة في واجهة المستخدم
final activeNotificationsProvider = Provider<List<NotificationItem>>((ref) {
  final ledgerAsync = ref.watch(ledgerReadModelProvider);
  final settingsAsync = ref.watch(settingsControllerProvider);

  final ledger = ledgerAsync.asData?.value;
  final settings = settingsAsync.asData?.value;

  if (ledger == null || settings == null || !settings.notificationsEnabled) {
    return const [];
  }

  final service = ref.watch(localNotificationServiceProvider);
  final localList = service.generateActiveNotifications(
    ledger: ledger,
    settings: settings,
  );

  final pushList = ref.watch(receivedPushNotificationsProvider);
  final txAlerts = ref.watch(transactionAlertsProvider);
  if (pushList.isEmpty && txAlerts.isEmpty) {
    return localList;
  }

  final combined = [...txAlerts, ...pushList, ...localList];
  combined.sort((a, b) => b.createdAtUtc.compareTo(a.createdAtUtc));
  return combined;
});

/// مزود عدد الإشعارات غير المقروءة / النشطة
final unreadNotificationCountProvider = Provider<int>((ref) {
  final list = ref.watch(activeNotificationsProvider);
  return list.length;
});

/// خدمة إدارة الإشعارات المحلية والتنبيهات المالية الذكية
class LocalNotificationService {
  LocalNotificationService({required this.pushAdapter});

  final PushNotificationAdapter pushAdapter;

  /// توليد جميع التنبيهات النشطة (ميزانيات، ديون، تذكير يومي)
  List<NotificationItem> generateActiveNotifications({
    required LedgerReadModel ledger,
    required AppSettings settings,
    DateTime? referenceDateUtc,
  }) {
    if (!settings.notificationsEnabled) {
      return const [];
    }

    final notifications = <NotificationItem>[];
    final now = referenceDateUtc ?? DateTime.now().toUtc();

    // 1. تنبيهات الميزانيات
    if (settings.budgetAlertsEnabled) {
      notifications.addAll(
        checkBudgetAlerts(
          ledger: ledger,
          settings: settings,
          referenceDateUtc: now,
        ),
      );
    }

    // 2. تنبيهات الديون والسلف
    if (settings.debtAlertsEnabled) {
      notifications.addAll(
        checkDebtDueAlerts(
          ledger: ledger,
          settings: settings,
          referenceDateUtc: now,
        ),
      );
    }

    // 3. التذكير اليومي لتسجيل المصاريف
    if (settings.dailyReminderEnabled) {
      final reminder = getDailyReminder(
        ledger: ledger,
        settings: settings,
        referenceDateUtc: now,
      );
      if (reminder != null) {
        notifications.add(reminder);
      }
    }

    // ترتيب الإشعارات من الأحدث إلى الأقدم
    notifications.sort((a, b) => b.createdAtUtc.compareTo(a.createdAtUtc));
    return notifications;
  }

  /// فحص تجاوز أو اقتراب ميزانيات الشهر الحالي
  List<NotificationItem> checkBudgetAlerts({
    required LedgerReadModel ledger,
    required AppSettings settings,
    DateTime? referenceDateUtc,
  }) {
    final now = referenceDateUtc ?? DateTime.now().toUtc();
    final notifications = <NotificationItem>[];

    for (final budget in ledger.budgets.values) {
      if (budget.archived ||
          budget.year != now.year ||
          budget.month != now.month) {
        continue;
      }

      if (budget.amountNewSypQirsh <= 0) continue;

      // احتساب المصاريف الفعلية الحقيقية فقط (مع استبعاد الدخل والتحويلات والديون)
      final progress = ledger.getBudgetProgress(
        budget.categoryId,
        now.year,
        now.month,
      );
      final actualExpenseQirsh = progress?.spentAmountNewSypQirsh ?? 0;

      final percentage = (actualExpenseQirsh / budget.amountNewSypQirsh) * 100;
      final categoryName =
          ledger.categories[budget.categoryId]?.name ?? budget.categoryId;

      if (percentage >= 100) {
        final bodyText = settings.hideSensitiveAmountsInNotifications
            ? 'تجاوزت سقف الميزانية المحدد لتصنيف ($categoryName).'
            : 'تجاوزت سقف الميزانية لتصنيف ($categoryName): تم صرف ${(actualExpenseQirsh / 100).toStringAsFixed(0)} من أصل ${(budget.amountNewSypQirsh / 100).toStringAsFixed(0)} ل.س جديدة.';

        notifications.add(
          NotificationItem(
            id: 'budget_exceeded_${budget.id}_${now.year}_${now.month}',
            type: NotificationType.budgetAlert,
            title: 'تجاوز ميزانية $categoryName',
            body: bodyText,
            createdAtUtc: now,
            targetRoute: '/accounts',
            metadata: {
              'budgetId': budget.id,
              'categoryId': budget.categoryId,
              'percentage': percentage,
            },
          ),
        );
      } else if (percentage >= 80) {
        final bodyText = settings.hideSensitiveAmountsInNotifications
            ? 'اقتربت من سقف الميزانية لتصنيف ($categoryName) بنسبة ${percentage.toInt()}٪.'
            : 'استهلكت ${percentage.toInt()}٪ من ميزانية ($categoryName): متبقي ${(budget.amountNewSypQirsh - actualExpenseQirsh) ~/ 100} ل.س جديدة.';

        notifications.add(
          NotificationItem(
            id: 'budget_near_${budget.id}_${now.year}_${now.month}',
            type: NotificationType.budgetAlert,
            title: 'اقتراب من سقف ميزانية $categoryName',
            body: bodyText,
            createdAtUtc: now,
            targetRoute: '/accounts',
            metadata: {
              'budgetId': budget.id,
              'categoryId': budget.categoryId,
              'percentage': percentage,
            },
          ),
        );
      }
    }

    return notifications;
  }

  /// فحص مواعيد استحقاق الديون والسلف
  List<NotificationItem> checkDebtDueAlerts({
    required LedgerReadModel ledger,
    required AppSettings settings,
    DateTime? referenceDateUtc,
  }) {
    final now = referenceDateUtc ?? DateTime.now().toUtc();
    final notifications = <NotificationItem>[];

    for (final debt in ledger.debts.values) {
      if (debt.isFullySettled || debt.dueDateUtc == null) {
        continue;
      }

      final dueDate = debt.dueDateUtc!;
      final diff = dueDate.difference(now);
      final days = diff.inDays;

      final isBorrow = debt.type == DebtType.borrow;
      final party = debt.contactName;

      if (days < 0) {
        // دين متأخر
        final title = isBorrow
            ? 'دين متأخر عليك لـ $party'
            : 'دين متأخر لك عند $party';
        final body = settings.hideSensitiveAmountsInNotifications
            ? 'تجاوز موعد الاستحقاق المحدد للدين.'
            : 'تجاوز موعد الاستحقاق. المبلغ المتبقي: ${(debt.remainingAmountNewSypQirsh / 100).toStringAsFixed(0)} ل.س جديدة.';

        notifications.add(
          NotificationItem(
            id: 'debt_overdue_${debt.id}',
            type: NotificationType.debtDueAlert,
            title: title,
            body: body,
            createdAtUtc: now,
            targetRoute: '/debts/${debt.id}',
            metadata: {'debtId': debt.id, 'daysOverdue': -days},
          ),
        );
      } else if (days <= 3) {
        // قرب موعد الاستحقاق (خلال 3 أيام)
        final title = isBorrow
            ? 'اقتراب موعد سداد دين لـ $party'
            : 'اقتراب موعد تحصيل دين من $party';
        final daysText = days == 0 ? 'اليوم' : 'خلال $days أيام';
        final body = settings.hideSensitiveAmountsInNotifications
            ? 'موعد الاستحقاق يحل $daysText.'
            : 'موعد الاستحقاق يحل $daysText. المبلغ المتبقي: ${(debt.remainingAmountNewSypQirsh / 100).toStringAsFixed(0)} ل.س جديدة.';

        notifications.add(
          NotificationItem(
            id: 'debt_due_soon_${debt.id}',
            type: NotificationType.debtDueAlert,
            title: title,
            body: body,
            createdAtUtc: now,
            targetRoute: '/debts/${debt.id}',
            metadata: {'debtId': debt.id, 'daysRemaining': days},
          ),
        );
      }
    }

    return notifications;
  }

  /// تذكير يومي بتسجيل المصاريف إذا لم يتم تسجيل أي حركة اليوم
  NotificationItem? getDailyReminder({
    required LedgerReadModel ledger,
    required AppSettings settings,
    DateTime? referenceDateUtc,
  }) {
    final now = referenceDateUtc ?? DateTime.now().toUtc();
    final localNow = now.toLocal();

    // نتحقق إذا كان الوقت الحالي بعد وقت التذكير المحدد
    final reminderTimeToday = DateTime(
      localNow.year,
      localNow.month,
      localNow.day,
      settings.dailyReminderHour,
      settings.dailyReminderMinute,
    );

    if (localNow.isBefore(reminderTimeToday)) {
      return null;
    }

    final todayTx = ledger.getTransactionsForLocalDate(localNow);
    final hasExpenseToday = todayTx.any(
      (tx) => tx.type == TransactionType.expense,
    );

    if (!hasExpenseToday) {
      return NotificationItem(
        id: 'daily_reminder_${localNow.year}_${localNow.month}_${localNow.day}',
        type: NotificationType.dailyReminder,
        title: 'تذكير مسائي بمصاريف اليوم',
        body:
            'لم تُسجّل أي مصاريف لليوم بعد. تكلّم بلهجتك أو سجّل يدوياً لتظل ميزانيتك دقيقة.',
        createdAtUtc: now,
        targetRoute: '/',
      );
    }

    return null;
  }
}
