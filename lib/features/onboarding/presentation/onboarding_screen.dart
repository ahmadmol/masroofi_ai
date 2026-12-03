import 'package:flutter/material.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_colors.dart';
import '../../../core/design_system/tokens/app_shadows.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_parser.dart';
import '../../settings/presentation/settings_controller.dart';

/// شاشة البداية والتهيئة (Onboarding) من 3 خطوات واضحة وصادقة
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _currentStep = 0;

  final TextEditingController _balanceController = TextEditingController();
  String? _balanceError;
  String? _saveError;
  bool _isSaving = false;

  @override
  void dispose() {
    _balanceController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentStep < 2) {
      setState(() => _currentStep++);
    }
  }

  void _prevPage() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    }
  }

  Future<void> _finishOnboarding({bool isSkipping = false}) async {
    if (_isSaving) return;
    int? openingBalanceQirsh;

    if (!isSkipping) {
      final balanceText = _balanceController.text.trim();
      if (balanceText.isNotEmpty) {
        final parsed = MoneyParser.tryParseNewSyp(balanceText);
        if (parsed == null) {
          setState(() => _balanceError = 'يرجى إدخال مبلغ صحيح');
          return;
        }
        openingBalanceQirsh = parsed.newSypQirsh;
      }
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .completeOnboarding(
            preferredCurrencyEra: CurrencyEra.newEra,
            openingBalanceNewQirsh: openingBalanceQirsh,
          );
      if (mounted) context.go('/');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = FailureMessages.forUser(
          error,
          fallback: 'تعذّر حفظ الإعداد. حاول مجدداً.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // شريط التقدم بين الخطوات
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s24,
                vertical: AppSpacing.s16,
              ),
              child: Row(
                children: List.generate(3, (index) {
                  final isActive = index <= _currentStep;
                  return Expanded(
                    child: Container(
                      height: 4,
                      margin: EdgeInsets.only(
                        left: index > 0 ? AppSpacing.s8 : 0,
                      ),
                      decoration: BoxDecoration(
                        color: isActive
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                        borderRadius: AppRadius.brPill,
                      ),
                    ),
                  );
                }),
              ),
            ),

            // محتوى الصفحات
            Expanded(
              child: switch (_currentStep) {
                0 => _buildStep1Welcome(context),
                1 => _buildStep2Currency(context),
                _ => _buildStep3FinancialDraft(context),
              },
            ),
          ],
        ),
      ),
    );
  }

  // --- الخطوة 1: الترحيب والخصوصية ---
  Widget _buildStep1Welcome(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.s24),
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.s16),
          Container(
            height: 200,
            decoration: BoxDecoration(
              gradient: context.finance.heroGradient,
              borderRadius: AppRadius.br28,
              boxShadow: AppShadows.hero,
            ),
            child: ClipRRect(
              borderRadius: AppRadius.br28,
              child: CustomPaint(
                painter: const HeroPatternPainter(gold: AppColors.goldLight),
                child: Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: context.finance.brandGradient,
                      border: Border.all(color: AppColors.goldLight, width: 2),
                      boxShadow: AppShadows.glow(AppColors.brand, alpha: 0.6),
                    ),
                    child: const Icon(
                      Icons.mic_rounded,
                      size: 48,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s24),
          Text(
            'خلّي مصروفك واضح',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.s12),
          Text(
            'قول شو صرفت بلهجتك، ومصروفي بيفهم ويسجّل ويحسبلك كل شي.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.textTheme.bodySmall?.color,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.s20),
          for (final (icon, title, body) in const [
            (
              Icons.graphic_eq_rounded,
              'تسجيل بالصوت',
              '«دفعت تكسي عشرين ألف وأكلت شاورما بعشرة» = عمليتين جاهزتين للحفظ',
            ),
            (
              Icons.auto_awesome,
              'ذكاء اصطناعي مجاني',
              'Gemini يفهم اللهجة السورية ويختار التصنيف والحساب تلقائياً',
            ),
            (
              Icons.insights_rounded,
              'تقارير يومية وأسبوعية وشهرية',
              'اعرف وين راحت مصاريك، والديون، والميزانيات، والجمعيات',
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s12),
              child: Row(
                children: [
                  AppIconTile(icon: icon, size: 44),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleSmall),
                        Text(body, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.s8),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: Row(
              children: [
                Icon(
                  Icons.shield_outlined,
                  color: theme.colorScheme.primary,
                  size: 26,
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Text(
                    'بياناتك المالية محفوظة محلياً على هاتفك فقط، دون الحاجة لإنشاء حساب أو الاتصال بالإنترنت.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s32),
          AppButton.filled(
            isFullWidth: true,
            label: 'ابدأ الإعداد',
            onPressed: _nextPage,
          ),
        ],
      ),
    );
  }

  // --- الخطوة 2: اختيار العملة ---
  Widget _buildStep2Currency(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppIconTile(icon: Icons.payments_rounded, size: 56),
          const SizedBox(height: AppSpacing.s16),
          Text('الليرة السورية الجديدة', style: theme.textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.s12),
          const Text('جميع مبالغ مصروفي بالليرة السورية الجديدة (ل.س).'),
          const SizedBox(height: AppSpacing.s8),
          const Text('كل 100 ليرة سورية قديمة تعادل ليرة سورية جديدة واحدة.'),
          const SizedBox(height: AppSpacing.s16),
          for (final (said, saved) in const [
            ('«دفعت عشرين ألف»', '20,000 ل.س — الرقم كما هو'),
            ('«دفعت عشرين ألف جديدة»', '20,000 ل.س'),
            ('«دفعت ميتين ألف قديمة»', '2,000 ل.س — قسمة على 100'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s8),
              child: AppCard(
                padding: const EdgeInsets.all(AppSpacing.s12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(said, style: theme.textTheme.bodyMedium),
                    ),
                    Icon(
                      Icons.arrow_back_rounded,
                      size: 18,
                      color: context.finance.gold,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Text(saved, style: theme.textTheme.labelLarge),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.s16),
          AppButton.filled(
            label: 'متابعة',
            onPressed: _nextPage,
            isFullWidth: true,
          ),
          TextButton(onPressed: _prevPage, child: const Text('رجوع')),
        ],
      ),
    );
  }

  Widget _buildStep3FinancialDraft(BuildContext context) {
    final theme = Theme.of(context);
    final eraLabel = CurrencyEra.newEra.displayName;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'إعدادك المالي المبدئي (اختياري)',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            'أدخل الرصيد الافتتاحي لحسابك النقدي، أو تخطَّ هذا الإعداد.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.textTheme.bodySmall?.color,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpacing.s20),

          Container(
            padding: const EdgeInsets.all(AppSpacing.s12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
              borderRadius: AppRadius.br16,
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    'يمكنك تحديد ميزانيات لكل تصنيف من أموالي ← الميزانيات.',
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s24),

          // حقل الرصيد
          Text(
            'الرصيد الافتتاحي التقريبي ($eraLabel)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          TextField(
            controller: _balanceController,
            enabled: !_isSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              hintText: 'مثال 50000',
              suffixText: 'ل.س',
              errorText: _balanceError,
              border: OutlineInputBorder(borderRadius: AppRadius.br16),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: AppSpacing.s16,
              ),
            ),
            onChanged: (_) {
              if (_balanceError != null) setState(() => _balanceError = null);
            },
          ),
          const SizedBox(height: AppSpacing.s32),

          if (_saveError case final error?)
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          AppButton.filled(
            isFullWidth: true,
            label: 'إنهاء الإعداد والدخول للرئيسية',
            isLoading: _isSaving,
            onPressed: () => _finishOnboarding(isSkipping: false),
          ),
          const SizedBox(height: AppSpacing.s12),
          AppButton.text(
            isFullWidth: true,
            label: 'تخطي حالياً والدخول للرئيسية',
            onPressed: _isSaving
                ? null
                : () => _finishOnboarding(isSkipping: true),
          ),
        ],
      ),
    );
  }
}
