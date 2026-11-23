import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/route_names.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_colors.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../transactions/data/event_sourced_transactions_repository.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/confirm_voice_candidates_use_case.dart';
import '../domain/extraction_candidate.dart';
import 'voice_candidate_card.dart';
import 'voice_capture_controller.dart';

/// واجهة مراجعة واعتماد الحركات المالية المستخرجة من الصوت
class VoiceCandidatesReviewView extends ConsumerWidget {
  const VoiceCandidatesReviewView({super.key, this.embedded = false});
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final voiceState = ref.watch(voiceCaptureControllerProvider);
    final controller = ref.read(voiceCaptureControllerProvider.notifier);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    final ledger = ledgerAsync.value;
    final accounts = ledger?.activeAccounts.toList() ?? [];
    final categories = ledger?.categories.values.toList() ?? [];
    final unclearText =
        voiceState.candidates.isNotEmpty &&
        voiceState.candidates.every(
          (candidate) => candidate.lacksRecognizableFinancialContent,
        );

    // في حال اكتمال الحفظ بنجاح
    if (voiceState.stage == VoiceFlowStage.committed &&
        voiceState.commitResult != null) {
      return _buildCommittedSuccessView(context, ref, voiceState.commitResult!);
    }

    // حساب إجمالي المصاريف والدخول للحركات الجاهزة
    var totalExpenseQirsh = 0;
    var totalIncomeQirsh = 0;
    var readyCount = 0;

    for (final c in voiceState.candidates) {
      if (c.canBeCommitted) {
        readyCount++;
        final q = c.amountNewSypQirsh ?? 0;
        if (c.transactionType == TransactionType.expense) {
          totalExpenseQirsh += q;
        } else if (c.transactionType == TransactionType.income) {
          totalIncomeQirsh += q;
        }
      }
    }

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ملخص الحركات المالية المستخرجة
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.s16),
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    'الملخص قبل التأكيد',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s8,
                      vertical: AppSpacing.s4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: AppRadius.br8,
                    ),
                    child: Text(
                      '$readyCount من أصل ${voiceState.candidates.length} جاهزة',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: AppSpacing.s24),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'إجمالي المصاريف',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        Text(
                          MoneyFormatter.format(
                            amount: MoneyAmount.fromQirsh(totalExpenseQirsh),
                          ),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.lightExpense,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'إجمالي الدخل',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        Text(
                          MoneyFormatter.format(
                            amount: MoneyAmount.fromQirsh(totalIncomeQirsh),
                          ),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.lightIncome,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.s16),

        if (unclearText)
          const Text(
            'النص غير واضح كحركة مالية. راجعه وصحّح الكلمات قبل التأكيد.',
          ),
        if (!embedded)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () =>
                  controller.updateTranscript(voiceState.transcript),
              child: const Text('العودة لمراجعة النص'),
            ),
          ),

        // قائمة بطاقات المرشحات
        if (voiceState.candidates.isEmpty) ...[
          Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s32),
              child: Column(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 48,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  Text(
                    'لم يتم استخراج أي حركات مالية من النص',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: voiceState.candidates.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s12),
            itemBuilder: (context, index) {
              final candidate = voiceState.candidates[index];
              return VoiceCandidateCard(
                key: ValueKey(candidate.candidateId),
                candidate: candidate,
                index: index,
                accounts: accounts,
                categories: categories,
                onChanged: (updated) =>
                    controller.updateCandidate(index, updated),
                onRemove: () => controller.removeCandidate(index),
              );
            },
          ),
        ],

        const SizedBox(height: AppSpacing.s16),

        // زر إضافة حركة يدوية للدفعة
        AppButton.outlined(
          onPressed: () {
            final newId =
                'cand_manual_${DateTime.now().millisecondsSinceEpoch}';
            final newCandidate = ExtractionCandidate(
              candidateId: newId,
              captureId: voiceState.captureId,
              rawFragment: 'حركة مضافة يدوياً',
              normalizedText: 'حركه مضافه يدويا',
              intent: TransactionIntent.expense,
              transactionType: TransactionType.expense,
              enteredCurrencyEra: CurrencyEra.newEra,
              accountId: accounts.isNotEmpty ? accounts.first.id : null,
              occurredAtUtc: DateTime.now().toUtc(),
              reviewStatus: CandidateReviewStatus.needsReview,
              ambiguities: [
                AmbiguityReason.missingAmount,
                AmbiguityReason.missingCategory,
                if (accounts.isEmpty) AmbiguityReason.missingAccount,
              ],
            );
            controller.addCandidate(newCandidate);
          },
          label: 'إضافة حركة',
          icon: const Icon(Icons.add_rounded),
          isFullWidth: true,
        ),

        const SizedBox(height: AppSpacing.s24),

        // زر التأكيد والحفظ النهائي
        AppButton.filled(
          onPressed:
              readyCount > 0 &&
                  readyCount == voiceState.candidates.length &&
                  voiceState.stage != VoiceFlowStage.committing
              ? () async {
                  final repo = ref.read(transactionsRepositoryProvider);
                  final useCase = ConfirmVoiceCandidatesUseCase(
                    transactionsRepository: repo,
                    source: voiceState.recordedAudio == null
                        ? TransactionSource.manual
                        : TransactionSource.voice,
                  );
                  if (embedded) controller.acknowledgeTranscript(true);
                  try {
                    await controller.commitCandidates(useCase);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تعذر الحفظ؛ حاول مجدداً'),
                        ),
                      );
                    }
                  }
                }
              : null,
          isLoading: voiceState.stage == VoiceFlowStage.committing,
          label: 'تأكيد وحفظ',
          icon: const Icon(Icons.check_circle_outline_rounded),
          isFullWidth: true,
          height: 54,
        ),
      ],
    );
    return embedded
        ? content
        : SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: content,
          );
  }

  Widget _buildCommittedSuccessView(
    BuildContext context,
    WidgetRef ref,
    VoiceCommitResult result,
  ) {
    final theme = Theme.of(context);
    final controller = ref.read(voiceCaptureControllerProvider.notifier);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.s24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.s32),
          Center(
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.lightIncome.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                size: 48,
                color: AppColors.lightIncome,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s24),
          Text(
            'تم الحفظ بنجاح في الدفتر!',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.s12),
          Text(
            'تم تسجيل ${result.committedCount} حركات مالية بأمان، وحُذفت الملفات الصوتية المؤقتة لضمان الخصوصية.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.textTheme.bodySmall?.color,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.s32),
          AppButton.filled(
            onPressed: () {
              controller.reset();
              context.go(RouteNames.transactions);
            },
            label: 'عرض سجل المعاملات',
            icon: const Icon(Icons.receipt_long_rounded),
            isFullWidth: true,
            height: 52,
          ),
          const SizedBox(height: AppSpacing.s12),
          AppButton.outlined(
            onPressed: () {
              controller.reset();
              context.go(RouteNames.dashboard);
            },
            label: 'العودة للرئيسية',
            icon: const Icon(Icons.home_rounded),
            isFullWidth: true,
          ),
        ],
      ),
    );
  }
}
