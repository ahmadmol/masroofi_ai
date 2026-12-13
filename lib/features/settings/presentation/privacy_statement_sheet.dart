import 'package:flutter/material.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';

/// وثيقة بيان الخصوصية والأمان المحلي الشاملة داخل التطبيق
class PrivacyStatementSheet extends StatelessWidget {
  const PrivacyStatementSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const PrivacyStatementSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      padding: const EdgeInsets.all(AppSpacing.s20),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: AppRadius.br8,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            Row(
              children: [
                Icon(
                  Icons.verified_user_rounded,
                  color: theme.colorScheme.primary,
                  size: 28,
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  'بيان الخصوصية وحماية البيانات',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),

            Expanded(
              child: ListView(
                children: [
                  _buildSection(
                    context,
                    title: '1. التخزين المحلي والحساب الاختياري',
                    content:
                        'يُحفظ سجلك المالي والجمعيات على جهازك ويمكنك العمل دون حساب. '
                        'عند استخدام الحساب يعالج Supabase بيانات المصادقة ومنها البريد الإلكتروني. '
                        'تسجيل الدخول لا ينقل السجل. يبدأ النسخ عند طلبك، ويمكنك تفعيل النسخ التلقائي أو إيقافه.',
                    icon: Icons.phonelink_lock_rounded,
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  _buildSection(
                    context,
                    title: '2. خصوصية التسجيلات الصوتية والنصوص',
                    content:
                        '• عند اختيار تحليل الصوت عبر Gemini يُرسل التسجيل إلى Google للتفريغ والتحليل. يعمل المحلل المحلي مع خدمة التعرف على الكلام في جهازك، وقد تعتمد هذه الخدمة على الإنترنت.\n'
                        '• يمكنك ضبط حذف التسجيلات بعد التأكيد. لا تتضمن النسخ السحابية ملفات الصوت.\n'
                        '• لا يتم استخراج أو ترحيل أي مبلغ مالي من الصوت دون مراجعتك وموافقتك الصريحة.',
                    icon: Icons.mic_off_rounded,
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  _buildSection(
                    context,
                    title: '3. النسخ الاحتياطي المشفر',
                    content:
                        'تُشفّر ملفات النسخ المحلية بكلمة المرور التي تختارها. تُشفّر النسخ السحابية بمفتاح استعادة مستقل على جهازك قبل الرفع إلى مساحة خاصة في Supabase. '
                        'تشمل النسخة السحابية السجل المالي والجمعيات دون إعدادات الجهاز أو رمز القفل أو مفتاح Gemini. '
                        'احتفظ بمفتاح الاستعادة خارج الجهاز. بعد نجاح الرفع نحتفظ بآخر سبع نسخ. تسجيل الخروج لا يحذف السجل المحلي أو النسخ السحابية.',
                    icon: Icons.enhanced_encryption_rounded,
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  _buildSection(
                    context,
                    title: '4. الصلاحيات وإدارة البيانات',
                    content:
                        '• صلاحية الميكروفون: تُطلب فقط عند رغبتك باستخدام الإدخال الصوتي، ويمكنك تعطيلها واستخدام الإدخال اليدوي دائماً.\n'
                        '• صلاحية الإشعارات: اختيارية بالكامل لجدولة التنبيهات المحلية.\n'
                        '• يمكنك تصدير بياناتك بصيغة CSV أو JSON في أي وقت، كما يمكنك حذف كافة البيانات من إعدادات التطبيق بضغطة زر.',
                    icon: Icons.admin_panel_settings_rounded,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            AppButton.filled(
              label: 'فهمت ذلك',
              onPressed: () => Navigator.pop(context),
              isFullWidth: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required String content,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: theme.colorScheme.primary, size: 20),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            content,
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
