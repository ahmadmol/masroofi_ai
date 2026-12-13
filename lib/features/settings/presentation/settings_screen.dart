import 'ai_voice_settings_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/settings_tiles.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/notifications/local_notification_service.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../core/security/dashboard_visibility.dart';
import '../../../core/storage/data_integrity_report.dart';
import '../../../core/storage/local_event_store_provider.dart';
import '../../cloud_backup/cloud_screen.dart';
import '../../backup_restore/data/backup_restore_service.dart';
import '../../backup_restore/presentation/backup_restore_sheets.dart';
// (أُزيل تشخيص Whisper المحلي — الصوت يعمل الآن عبر Gemini/التعرف المباشر)
import '../domain/app_settings.dart';
import 'data_integrity_report_sheet.dart';
import 'installed_version_label.dart';
import 'notifications_sheet.dart';
import 'pin_setup_sheet.dart';
import 'privacy_statement_sheet.dart';
import 'settings_controller.dart';

/// شاشة الإعدادات والتفضيلات الشاملة (المرحلة الخامسة - Script 05)
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const _fcmClipboard = MethodChannel('masroofi/fcm_clipboard');

  Future<void> _confirmAudioCleanup(BuildContext context, WidgetRef ref) async {
    final service = ref.read(backupRestoreServiceProvider);
    String message;
    try {
      final recordings = await service.previewTemporaryAudioCleanup();
      if (!context.mounted) return;
      if (recordings.isEmpty) {
        message = 'لا توجد تسجيلات مؤهلة للتنظيف.';
      } else {
        final bytes = recordings.fold(0, (total, item) => total + item.bytes);
        final size = (bytes / 1024).toStringAsFixed(1);
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('حذف التسجيلات المؤقتة'),
            content: Text(
              'سيُحذف ${recordings.length} من التسجيلات بحجم $size كيلوبايت. تبقى الحركات والمسودات محفوظة.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('تأكيد الحذف'),
              ),
            ],
          ),
        );
        if (confirmed != true || !context.mounted) return;
        final deleted = await service.cleanTemporaryAudioFiles(recordings);
        message = 'عدد التسجيلات المحذوفة: $deleted';
      }
    } catch (error) {
      message = FailureMessages.forUser(
        error,
        fallback: 'تعذّر تنظيف التسجيلات. حاول مجدداً.',
      );
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  static String _fcmStatusText(FcmStatus status) => switch (status) {
    FcmStatus.pending => 'جارٍ تطبيق إعداد الإشعارات السحابية…',
    FcmStatus.enabled => 'الإشعارات السحابية مفعّلة عبر Firebase',
    FcmStatus.disabled => 'الإشعارات السحابية متوقفة',
    FcmStatus.permissionDenied => 'يلزم السماح بالإشعارات في إعدادات Android',
    FcmStatus.activationFailed => 'تعذّر تجهيز تسجيل الإشعارات السحابية',
    FcmStatus.revocationFailed => 'تعذّر تأكيد إلغاء التسجيل لدى Firebase',
    FcmStatus.consentSaveFailed => 'تعذّر حفظ اختيار الإشعارات. أعد المحاولة',
    FcmStatus.unsupported => 'الإشعارات السحابية غير متاحة على هذا الجهاز',
  };

  Future<void> _copyFcmToken(BuildContext context, WidgetRef ref) async {
    final token = await ref.read(pushNotificationAdapterProvider).getToken();
    if (!context.mounted ||
        ref.read(fcmStatusProvider) != FcmStatus.enabled ||
        ref.read(settingsControllerProvider).value?.fcmPushEnabled != true ||
        token == null) {
      return;
    }
    var message = 'تم نسخ رمز تسجيل الجهاز';
    try {
      await _fcmClipboard.invokeMethod<void>('copyToken', token);
    } catch (_) {
      message = 'تعذّر نسخ رمز تسجيل الجهاز';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settingsAsync = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    final lockState = ref.watch(appLockControllerProvider);
    final fcmStatus = ref.watch(fcmStatusProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات والخصوصية')),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState.readFailure(
          error: err,
          onRetry: () => ref.invalidate(settingsControllerProvider),
        ),
        data: (settings) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
            children: [
              if (appFlavor != 'qa') ...[
                const CloudSettingsTile(),
                const SizedBox(height: AppSpacing.s16),
              ],
              AiVoiceSettingsSection(settings: settings),
              const SizedBox(height: AppSpacing.s24),
              // 1. المظهر
              _buildSectionHeader(context, 'المظهر والعرض'),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'وضع المظهر (Theme)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s12),
                    ThemeSelector(
                      currentMode: settings.themeMode,
                      onChanged: (mode) => controller.updateThemeMode(mode),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // 2. العملة
              _buildSectionHeader(context, 'العملة والضبط المالي'),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'العملة المستخدمة',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'جميع مبالغ مصروفي بالليرة السورية الجديدة (ل.س).\n100 ليرة سورية قديمة تعادل ليرة سورية جديدة واحدة.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // 3. الأمان وقفل التطبيق
              _buildSectionHeader(context, 'الأمان وحماية التطبيق'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s8,
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(
                        Icons.lock_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('قفل التطبيق برمز PIN'),
                      subtitle: Text(
                        lockState.isPinConfigured
                            ? 'الرمز مفعّل'
                            : 'حماية الدفتر المالي عند مغادرة التطبيق',
                      ),
                      value:
                          settings.appLockEnabled && lockState.isPinConfigured,
                      onChanged: (val) {
                        if (val) {
                          PinSetupSheet.show(context);
                        } else {
                          ref
                              .read(appLockControllerProvider.notifier)
                              .removePin();
                        }
                      },
                    ),
                    if (lockState.isPinConfigured) ...[
                      const Divider(),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.password_rounded,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('تغيير رمز الـ PIN'),
                        subtitle: const Text(
                          'إعادة تعيين الرمز السري المكون من 4 أرقام',
                        ),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => PinSetupSheet.show(context),
                      ),
                      const Divider(),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.timer_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('القفل التلقائي'),
                        subtitle: Text(
                          settings.autoLockDurationSeconds == 0
                              ? 'فوراً عند الخروج'
                              : 'بعد دقيقة واحدة من الخمول',
                        ),
                        trailing: DropdownButton<int>(
                          value: settings.autoLockDurationSeconds,
                          underline: const SizedBox.shrink(),
                          borderRadius: AppRadius.br16,
                          items: const [
                            DropdownMenuItem(value: 0, child: Text('فوراً')),
                            DropdownMenuItem(value: 60, child: Text('دقيقة')),
                            DropdownMenuItem(
                              value: 300,
                              child: Text('5 دقائق'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              controller.updateAutoLockDuration(val);
                            }
                          },
                        ),
                      ),
                    ],
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(
                        Icons.visibility_off_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('حجب الأرقام في الواجهة الرئيسية'),
                      subtitle: const Text(
                        'عرض المبالغ المخفية يتطلب بصمة الإصبع',
                      ),
                      value: settings.maskAmountsOnDashboard,
                      onChanged: (hide) async {
                        if (!hide &&
                            !await verifyDashboardFingerprint(context)) {
                          return;
                        }
                        if (context.mounted) {
                          await controller.updateMaskAmountsOnDashboard(hide);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // 4. الإشعارات والتنبيهات
              _buildSectionHeader(context, 'الإشعارات والتنبيهات الذكية'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s8,
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.notifications_active_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('مركز التنبيهات'),
                      subtitle: const Text(
                        'عرض الإشعارات والتحذيرات المالية المباشرة',
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => NotificationsSheet.show(context),
                    ),
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(
                        Icons.notifications_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('تفعيل التنبيهات'),
                      subtitle: const Text(
                        'السماح للتطبيق بإظهار التنبيهات المحلية',
                      ),
                      value: settings.notificationsEnabled,
                      onChanged: (val) =>
                          controller.updateNotificationsEnabled(val),
                    ),
                    if (settings.notificationsEnabled) ...[
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(
                          Icons.receipt_long_rounded,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('إشعار عند كل حركة'),
                        subtitle: const Text(
                          'إشعار فوري بكل مصروف أو دخل أو سحب مع الرصيد المتبقي',
                        ),
                        value: settings.transactionAlertsEnabled,
                        onChanged: (val) => controller.updateWith(
                          (s) => s.copyWith(transactionAlertsEnabled: val),
                        ),
                      ),
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(
                          Icons.alarm_rounded,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('التذكير المسائي اليومي'),
                        subtitle: const Text(
                          'تذكير لطيف لتسجيل مصاريفك عند الساعة 9:00 مساءً',
                        ),
                        value: settings.dailyReminderEnabled,
                        onChanged: (val) =>
                            controller.updateDailyReminderEnabled(val),
                      ),
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(
                          Icons.pie_chart_outline_rounded,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('تنبيهات الميزانيات'),
                        subtitle: const Text(
                          'تحذير استباقي عند بلوغ 80% و100% من السقف',
                        ),
                        value: settings.budgetAlertsEnabled,
                        onChanged: (val) =>
                            controller.updateBudgetAlertsEnabled(val),
                      ),
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(
                          Icons.handshake_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('تنبيهات استحقاق الديون'),
                        subtitle: const Text(
                          'تذكير بالديون المستحقة والمتأخرة',
                        ),
                        value: settings.debtAlertsEnabled,
                        onChanged: (val) =>
                            controller.updateDebtAlertsEnabled(val),
                      ),
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(
                          Icons.privacy_tip_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('إخفاء المبالغ في الإشعارات'),
                        subtitle: const Text(
                          'عدم عرض الأرقام المالية في نصوص التنبيه لحماية الخصوصية',
                        ),
                        value: settings.hideSensitiveAmountsInNotifications,
                        onChanged: (val) =>
                            controller.updateHideSensitiveAmounts(val),
                      ),
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(
                          Icons.cloud_sync_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        title: const Text('الإشعارات السحابية (FCM)'),
                        subtitle: Text(_fcmStatusText(fcmStatus)),
                        value: settings.fcmPushEnabled,
                        onChanged: fcmStatus == FcmStatus.unsupported
                            ? null
                            : controller.updateFcmPushEnabled,
                      ),
                      if (settings.fcmPushEnabled &&
                          fcmStatus == FcmStatus.enabled)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.copy_rounded),
                          title: const Text('نسخ رمز تسجيل الجهاز'),
                          onTap: () => _copyFcmToken(context, ref),
                        ),
                      if (fcmStatus == FcmStatus.activationFailed ||
                          fcmStatus == FcmStatus.revocationFailed ||
                          fcmStatus == FcmStatus.consentSaveFailed ||
                          fcmStatus == FcmStatus.permissionDenied)
                        TextButton(
                          onPressed: () => controller.updateFcmPushEnabled(
                            settings.fcmPushEnabled,
                          ),
                          child: const Text('إعادة المحاولة'),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // 5. النسخ الاحتياطي والاستعادة والتصدير
              _buildSectionHeader(context, 'النسخ الاحتياطي والتصدير'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s8,
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.cloud_upload_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('إنشاء نسخة احتياطية مشفرة'),
                      subtitle: const Text(
                        'تشفير الدفتر بأمان بكلمة مرور (AES-256 + HMAC)',
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => CreateBackupSheet.show(context),
                    ),
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.cloud_download_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('استعادة نسخة احتياطية'),
                      subtitle: const Text(
                        'معاينة دقيقة وفحص أمان ونقطة تراجع تلقائية',
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => RestoreBackupSheet.show(context),
                    ),
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.fact_check_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('تقرير سلامة البيانات'),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => showDataIntegrityReport(
                        context,
                        DataIntegrityReport(
                          store: ref.read(localEventStoreProvider),
                          directories: ref.read(appDirectoriesProvider),
                        ),
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.file_download_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('تصدير البيانات المالية'),
                      subtitle: const Text(
                        'تصدير إلى Excel (CSV يدعم العربية) أو JSON',
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => ExportDataSheet.show(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // 6. الخصوصية وبيانات التطبيق
              _buildSectionHeader(context, 'الخصوصية وتنظيف الذاكرة'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s8,
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.shield_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('بيان الخصوصية والسياسة'),
                      subtitle: const Text(
                        'التخزين المحلي والنسخ الاختياري وخصوصية الصوت',
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => PrivacyStatementSheet.show(context),
                    ),
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.cleaning_services_outlined,
                        color: Color(0xFFF59E0B),
                      ),
                      title: const Text('تنظيف التسجيلات المؤقتة'),
                      subtitle: const Text(
                        'حذف المقاطع الصوتية المسجلة المؤقتة لتوفير المساحة',
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => _confirmAudioCleanup(context, ref),
                    ),
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(
                        Icons.auto_delete_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('حذف الصوت تلقائياً بعد التأكيد'),
                      subtitle: const Text(
                        'حذف التسجيل الصوتي فور اعتماد وتثبيت المعاملة المالية',
                      ),
                      value: settings.autoDeleteAudioAfterConfirmation,
                      onChanged: (val) => controller.updateAutoDeleteAudio(val),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // 7. التفضيلات العامة (بداية الأسبوع وتقليل الحركة)
              _buildSectionHeader(context, 'التفضيلات العامة'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s8,
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.calendar_today_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('بداية الأسبوع'),
                      subtitle: Text(settings.weekStartsOn.displayName),
                      trailing: DropdownButton<WeekStartDay>(
                        value: settings.weekStartsOn,
                        underline: const SizedBox.shrink(),
                        borderRadius: AppRadius.br16,
                        items: WeekStartDay.values.map((day) {
                          return DropdownMenuItem(
                            value: day,
                            child: Text(day.displayName),
                          );
                        }).toList(),
                        onChanged: (newDay) {
                          if (newDay != null) {
                            controller.updateWeekStartsOn(newDay);
                          }
                        },
                      ),
                    ),
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(
                        Icons.motion_photos_off_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text('تقليل الحركة والمؤثرات'),
                      subtitle: const Text(
                        'تعطيل ضبابية الزجاج والأنيميشن للأجهزة الضعيفة',
                      ),
                      value: settings.reducedMotion,
                      onChanged: (val) => controller.updateReducedMotion(val),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),

              // 8. حول التطبيق
              _buildSectionHeader(context, 'حول التطبيق'),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.s8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: AppRadius.br12,
                          ),
                          child: Icon(
                            Icons.wallet_rounded,
                            color: theme.colorScheme.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Masroofi AI — مصروفي',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const InstalledVersionLabel(),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s12),
                    Text(
                      'تطبيق مالي شخصي سيادي صُمم بعناية للمواطن السوري، يدعم المعاملات بالليرة السورية الجديدة والقديمة وفق المرسوم رقم 293 لعام 2025، ويعمل بالكامل أوفلاين دون اتصال بأي خادم.',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s32),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        right: AppSpacing.s4,
        bottom: AppSpacing.s8,
      ),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
