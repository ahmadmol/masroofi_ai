import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/route_names.dart';
import '../../../core/audio/transcription_engine.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../accounts/domain/financial_account.dart';
import '../../categories/domain/category.dart';
import '../domain/arabic_financial_parser.dart';
import 'voice_capture_controller.dart';
import 'voice_drafts.dart';

/// واجهة مراجعة وتعديل نص التفريغ الصوتي قبل التحليل المالي
class TranscriptionReviewView extends ConsumerStatefulWidget {
  const TranscriptionReviewView({super.key});

  @override
  ConsumerState<TranscriptionReviewView> createState() =>
      _TranscriptionReviewViewState();
}

class _TranscriptionReviewViewState
    extends ConsumerState<TranscriptionReviewView> {
  late final TextEditingController _textController;
  bool _savingDraft = false;

  @override
  void initState() {
    super.initState();
    final currentTranscript = ref
        .read(voiceCaptureControllerProvider)
        .transcript;
    _textController = TextEditingController(text: currentTranscript);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final voiceState = ref.watch(voiceCaptureControllerProvider);
    final controller = ref.read(voiceCaptureControllerProvider.notifier);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);
    final audio = voiceState.recordedAudio;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // رأس الإرشاد
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  voiceState.isTranscriptManuallyEntered
                      ? Icons.edit_note_rounded
                      : Icons.spellcheck_rounded,
                  color: theme.colorScheme.primary,
                  size: 24,
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        voiceState.isTranscriptManuallyEntered
                            ? 'أدخل أو عدّل النص المنطوق'
                            : 'راجع نص التفريغ الصوتي',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s4),
                      Text(
                        voiceState.isTranscriptManuallyEntered
                            ? 'اكتب ما صرفته أو قبضته بالعامية السورية، وسيقوم المحلل باستخراج الحركات بدقة.'
                            : 'تحقق من صحة المبالغ والكلمات قبل التحليل، يمكنك تصحيح أي خطأ يدوياً.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.textTheme.bodySmall?.color?.withValues(
                            alpha: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.s20),

          // حقل إدخال وتحرير النص
          TextField(
            controller: _textController,
            maxLines: 5,
            minLines: 3,
            textDirection: TextDirection.rtl,
            onChanged: (val) => controller.updateTranscript(val),
            decoration: InputDecoration(
              hintText:
                  'مثال: صرفت عشرين ألف جديدة مواصلات وخمسين ألف أكل وقبضت مية ألف جديدة...',
              hintTextDirection: TextDirection.rtl,
              labelText: 'نص الحركات المالية',
              alignLabelWithHint: true,
              border: OutlineInputBorder(borderRadius: AppRadius.br12),
              filled: true,
            ),
          ),

          // اقتراحات سريعة للاختبار والتجربة (تظهر فقط في وضع الإدخال اليدوي الصريح)
          if (voiceState.isTranscriptManuallyEntered) ...[
            const SizedBox(height: AppSpacing.s12),
            Text(
              'أمثلة للكتابة',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.textTheme.labelSmall?.color?.withValues(
                  alpha: 0.7,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: [
                ActionChip(
                  label: const Text('مثال: بنزين وأكل (جديدة)'),
                  onPressed: () {
                    const sample =
                        'صرفت خمسين ألف جديدة بنزين ومية وخمسين ألف جديدة أكل';
                    _textController.text = sample;
                    controller.updateTranscript(sample);
                  },
                ),
                ActionChip(
                  label: const Text('مثال: قديم وجديد مع دخل'),
                  onPressed: () {
                    const sample =
                        'صرفت عشرين ألف قديمة قهوة وقبضت خمسين ألف جديدة من الشغل';
                    _textController.text = sample;
                    controller.updateTranscript(sample);
                  },
                ),
                ActionChip(
                  label: const Text('مثال: تحويل ونقدي'),
                  onPressed: () {
                    const sample =
                        'حولت عشرة آلاف جديدة من نقدي لمحفظة وصرفت ألفين جديدة مواصلات';
                    _textController.text = sample;
                    controller.updateTranscript(sample);
                  },
                ),
              ],
            ),
          ],

          const SizedBox(height: AppSpacing.s16),

          // رسائل الأخطاء
          if (audio != null && voiceState.transcript.trim().isNotEmpty) ...[
            CheckboxListTile(
              value: voiceState.transcriptReviewed,
              title: const Text('راجعت النص والأرقام والعملات وهي تطابق كلامي'),
              onChanged: (value) =>
                  controller.acknowledgeTranscript(value ?? false),
            ),
            const Text(
              'صحّح الكلمات والمبالغ في النص، ثم راجع الحركات قبل تأكيد الحفظ.',
            ),
          ],
          if (voiceState.errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.s12),
              decoration: BoxDecoration(
                color: theme.colorScheme.error.withValues(alpha: 0.1),
                borderRadius: AppRadius.br12,
                border: Border.all(
                  color: theme.colorScheme.error.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: theme.colorScheme.error,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      voiceState.errorMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
          ],

          // زر تحليل النص الصوتي
          AppButton.filled(
            onPressed:
                voiceState.requiresAsrReview ||
                    voiceState.transcript.trim().isEmpty ||
                    _savingDraft
                ? null
                : () {
                    final activeAccounts =
                        ledgerAsync.value?.activeAccounts ??
                        <FinancialAccount>[];
                    final primaryAccount = ledgerAsync.value?.primaryAccount;
                    final defaultAccountId =
                        primaryAccount?.id ??
                        (activeAccounts.isNotEmpty
                            ? activeAccounts.first.id
                            : null);

                    final activeCategories =
                        ledgerAsync.value?.categories.values.toList() ??
                        <Category>[];

                    final parsingContext = ParsingContext(
                      nowLocal: DateTime.now(),
                      requireExplicitEraPerClause: true,
                      assumeNewSypForTypedDigits: audio == null,
                      activeAccounts: activeAccounts,
                      defaultAccountId: defaultAccountId,
                      availableCategories: activeCategories,
                    );

                    controller.parseTranscript(parsingContext);
                  },
            label: 'حلّل النص واستخرج الحركات المالية',
            icon: const Icon(Icons.auto_awesome_rounded),
            isFullWidth: true,
            height: 52,
          ),

          const SizedBox(height: AppSpacing.s12),

          if (audio != null) ...[
            if (voiceState.errorMessage != null)
              AppButton.tonal(
                onPressed: _savingDraft
                    ? null
                    : () => controller.transcribeExistingAudio(audio),
                label: 'إعادة تفريغ التسجيل',
                icon: const Icon(Icons.refresh_rounded),
                isFullWidth: true,
              ),
            AppButton.outlined(
              onPressed: _savingDraft
                  ? null
                  : () async {
                      setState(() => _savingDraft = true);
                      try {
                        await ref
                            .read(voiceDraftsProvider.notifier)
                            .saveForLater(
                              audio,
                              needsModel:
                                  voiceState.modelStatus !=
                                  OfflineModelStatus.ready,
                              unclearTranscript:
                                  voiceState.hasUnclearTranscript,
                              text: voiceState.transcript.trim(),
                              raw: voiceState.rawAsrTranscript,
                            );
                        if (!context.mounted) return;
                        controller.reset();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حُفظ التسجيل في مسودات الصوت'),
                          ),
                        );
                        context.go(RouteNames.transactions);
                      } catch (_) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('تعذّر حفظ المسودة. حاول مجدداً.'),
                          ),
                        );
                      } finally {
                        if (mounted) setState(() => _savingDraft = false);
                      }
                    },
              label: 'حفظ التسجيل كمسودة',
              icon: const Icon(Icons.save_outlined),
              isFullWidth: true,
            ),
            const SizedBox(height: AppSpacing.s12),
          ],

          // زر إعادة التسجيل
          AppButton.tonal(
            onPressed: _savingDraft ? null : () => controller.reset(),
            label: 'إلغاء وإعادة التسجيل',
            icon: const Icon(Icons.refresh_rounded),
            isFullWidth: true,
          ),
        ],
      ),
    );
  }
}
