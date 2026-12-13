import 'package:flutter/material.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/notifications/local_notification_service.dart';
import '../../../core/notifications/notification_item.dart';

/// نافذة عرض الإشعارات والتنبيهات المحلية في التطبيق
class NotificationsSheet extends ConsumerWidget {
  const NotificationsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const NotificationsSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final notifications = ref.watch(activeNotificationsProvider);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      padding: const EdgeInsets.all(AppSpacing.s20),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: AppRadius.br8,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            Row(
              children: [
                Icon(
                  Icons.notifications_active_rounded,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  'مركز التنبيهات والإشعارات',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (notifications.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: AppRadius.br12,
                    ),
                    child: Text(
                      '${notifications.length} تنبيه',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              'تنبيهات محلية مشتقة من ميزانياتك وديونك دون إرسال بياناتك لأي خادم.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            if (notifications.isEmpty)
              const Expanded(
                child: Center(
                  child: AppEmptyState(
                    title: 'لا توجد تنبيهات حالياً',
                    description:
                        'دفترك المالي وميزانياتك والتزاماتك في حالة متوازنة ومستقرة.',
                    iconData: Icons.check_circle_outline_rounded,
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: notifications.length,
                  separatorBuilder: (ctx, idx) =>
                      const SizedBox(height: AppSpacing.s8),
                  itemBuilder: (context, index) {
                    final item = notifications[index];
                    return _buildNotificationCard(context, item);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationCard(BuildContext context, NotificationItem item) {
    final theme = Theme.of(context);

    final f = context.finance;
    final (Color iconColor, Color bgColor) = switch (item.type) {
      NotificationType.budgetAlert => (f.warning, f.warningSoft),
      NotificationType.debtDueAlert => (f.expense, f.expenseSoft),
      NotificationType.dailyReminder => (
        theme.colorScheme.primary,
        f.surfaceMint,
      ),
      NotificationType.systemNotice => (f.transfer, f.transferSoft),
      NotificationType.transactionLogged => (f.gold, f.goldSoft),
    };

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.s8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: AppRadius.br12,
            ),
            child: Icon(item.type.icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  item.body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
