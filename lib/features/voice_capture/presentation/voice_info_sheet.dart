import 'package:flutter/material.dart';
import '../../../core/design_system/components/app_bottom_sheet.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_spacing.dart';

/// ورقة سفلية توضيحية لزر التسجيل الصوتي في المرحلة الأولى
///
/// لا تطلب صلاحيات الميكروفون ولا تدّعي أن التسجيل الصوتي يعمل الآن.
class VoiceInfoSheet extends StatelessWidget {
  const VoiceInfoSheet({super.key});

  static Future<void> show(BuildContext context) {
    return AppBottomSheet.show(
      context: context,
      title: 'التسجيل الصوتي الذكي',
      subtitle: 'قيد التطوير للمرحلة الثالثة (Script 03)',
      child: const VoiceInfoSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.mic_rounded,
              size: 36,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s20),
        Text(
          'تسجيل المصاريف بالصوت واللهجة السورية',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          'ستتمكن قريباً من التحدث بلهجتك اليومية مثل: «صرفت عشرين ألف جديدة مواصلات وخمسين ألف أكل»، ليقوم التطبيق باستخراج الحركات ومراجعتها معك وتأكيدها.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.textTheme.bodySmall?.color,
            height: 1.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.s16),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.s12),
          child: Row(
            children: [
              Icon(
                Icons.security_rounded,
                color: theme.colorScheme.primary,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Text(
                  'التزام الخصوصية: لا يتم طلب إذن الميكروفون حالياً، وستعمل الميزة محلياً دون إرسال صوتك لخوادم خارجية.',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        AppButton.filled(
          isFullWidth: true,
          label: 'فهمت ذلك',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
