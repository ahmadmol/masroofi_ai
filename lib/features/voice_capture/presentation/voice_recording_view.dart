import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/transcription_engine.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_colors.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../data/asr_model_manager.dart';
import 'voice_capture_controller.dart';

/// واجهة التسجيل الصوتي الحي مع المؤقت وعداد السعة ومحرك الحالة وتنزيل النموذج
class VoiceRecordingView extends ConsumerWidget {
  const VoiceRecordingView({super.key});

  static const Color _debtWarningColor = Color(0xFFEAB308);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final voiceState = ref.watch(voiceCaptureControllerProvider);
    final controller = ref.read(voiceCaptureControllerProvider.notifier);

    final duration = voiceState.recordingDuration;
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final durationText = '$minutes:$seconds';

    final isNearingLimit = duration.inSeconds >= 45;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // شريحة حالة محرك التعرف الصوتي المحلي
          _buildEngineStatusChip(
            context,
            voiceState.isDownloadingModel
                ? OfflineModelStatus.loading
                : voiceState.modelStatus,
          ),
          if (voiceState.modelStatus != OfflineModelStatus.ready) ...[
            const SizedBox(height: AppSpacing.s8),
            const Text(
              'يمكنك التسجيل الآن وحفظ الصوت كمسودة لتفريغه لاحقاً من السجل.',
            ),
          ],

          // بطاقة تنزيل وتثبيت النموذج إذا لم يكن مثبتاً أو أثناء التنزيل
          if (voiceState.modelStatus == OfflineModelStatus.missingModel ||
              voiceState.modelStatus == OfflineModelStatus.invalidModel ||
              voiceState.isDownloadingModel) ...[
            const SizedBox(height: AppSpacing.s16),
            _buildModelDownloadCard(context, ref, voiceState, controller),
          ],

          const SizedBox(height: AppSpacing.s20),

          // بطاقة التوجيه الصوتي السوري
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      color: theme.colorScheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Expanded(
                      child: Text(
                        'تكلم بلهجتك اليومية براحتك',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s8),
                Text(
                  'مثال: «اليوم صرفت عشرين ألف جديدة مواصلات، وعشرة آلاف أكل، وقبضت خمسين ألف جديدة من الشغل»',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color?.withValues(
                      alpha: 0.8,
                    ),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.s24),

          // عرض المؤقت وحالة التسجيل
          Center(
            child: Text(
              voiceState.isRecording
                  ? (isNearingLimit
                        ? 'يقترب التسجيل من الحد الأقصى (60 ثانية)...'
                        : 'جاري الاستماع...')
                  : voiceState.isPaused
                  ? 'التسجيل متوقف مؤقتاً'
                  : voiceState.stage == VoiceFlowStage.transcribing
                  ? 'جاري معالجة الصوت...'
                  : 'اضغط على الميكروفون لبدء التسجيل',
              style: theme.textTheme.titleMedium?.copyWith(
                color: voiceState.isRecording
                    ? (isNearingLimit
                          ? _debtWarningColor
                          : AppColors.lightExpense)
                    : theme.colorScheme.onSurface,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.s12),

          // عرض الوقت مع بيان الحد الأقصى (60 ثانية)
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    durationText,
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: isNearingLimit
                          ? _debtWarningColor
                          : theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  Text(
                    '/ 01:00',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.textTheme.bodySmall?.color?.withValues(
                        alpha: 0.5,
                      ),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.s24),

          // مؤشر النبض الصوتي المتفاعل مع السعة الحقيقية
          Center(child: _buildAudioWaveVisualizer(context, voiceState)),

          const SizedBox(height: AppSpacing.s24),

          // رسائل الخطأ أو الرفض إن وجدت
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
            const SizedBox(height: AppSpacing.s20),
          ],

          // أزرار التحكم بالتسجيل
          if (voiceState.stage == VoiceFlowStage.idle ||
              voiceState.stage == VoiceFlowStage.permissionDenied ||
              voiceState.stage ==
                  VoiceFlowStage.permissionPermanentlyDenied) ...[
            AppButton.filled(
              onPressed: () => controller.startRecording(),
              label: 'ابدأ التسجيل الصوتي',
              icon: const Icon(Icons.mic_rounded),
              isFullWidth: true,
              height: 56,
            ),
            const SizedBox(height: AppSpacing.s12),
            AppButton.outlined(
              onPressed: () => controller.switchToManualTextInput(),
              label: 'أو اكتب النص يدوياً بدون تسجيل',
              icon: const Icon(Icons.edit_note_rounded),
              isFullWidth: true,
            ),
          ] else if (voiceState.isRecording || voiceState.isPaused) ...[
            Row(
              children: [
                Expanded(
                  child: AppButton.tonal(
                    onPressed: voiceState.isRecording
                        ? () => controller.pauseRecording()
                        : () => controller.resumeRecording(),
                    label: voiceState.isRecording ? 'إيقاف مؤقت' : 'استئناف',
                    icon: Icon(
                      voiceState.isRecording
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: AppButton.filled(
                    onPressed: () => controller.stopRecording(),
                    label: voiceState.modelStatus == OfflineModelStatus.ready
                        ? 'إنهاء وتفريغ'
                        : 'إنهاء التسجيل',
                    icon: const Icon(Icons.stop_rounded),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            AppButton.danger(
              onPressed: () => controller.cancelRecording(),
              label: 'إلغاء التسجيل وحذف الملف',
              icon: const Icon(Icons.delete_outline_rounded),
              isFullWidth: true,
            ),
          ] else if (voiceState.stage == VoiceFlowStage.transcribing) ...[
            const Center(child: CircularProgressIndicator()),
          ],
        ],
      ),
    );
  }

  Widget _buildModelDownloadCard(
    BuildContext context,
    WidgetRef ref,
    VoiceCaptureState state,
    VoiceCaptureController controller,
  ) {
    final theme = Theme.of(context);
    final isDownloading = state.isDownloadingModel;
    final progress = state.modelDownloadProgress;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: AppRadius.br16,
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.s8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: AppRadius.br8,
                ),
                child: Icon(
                  Icons.download_for_offline_rounded,
                  color: theme.colorScheme.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تجهيز الإضافة بالصوت',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s4),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          Text(
            'التنزيل اختياري لمرة واحدة. بعد التجهيز، يُعالَج التسجيل على هاتفك دون إنترنت.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.8),
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          if (isDownloading && progress != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress.progress > 0 ? progress.progress : null,
                minHeight: 8,
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  progress.status == ModelDownloadStatus.verifying
                      ? 'جارٍ إكمال التجهيز…'
                      : 'جاري التنزيل: ${(progress.progress * 100).toStringAsFixed(1)}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
                InkWell(
                  onTap: () => controller.cancelModelDownload(),
                  child: Text(
                    'إلغاء',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            AppButton.tonal(
              onPressed: () => controller.startModelDownload(),
              label: 'تنزيل لتجهيز الإضافة بالصوت (103.6 ميغابايت)',
              icon: const Icon(Icons.cloud_download_rounded),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAudioWaveVisualizer(
    BuildContext context,
    VoiceCaptureState state,
  ) {
    final theme = Theme.of(context);
    final isRecording = state.isRecording;
    final amp = state.amplitude;

    return SizedBox(
      height: 60,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(15, (index) {
          final offset = ((index - 7).abs()) * 0.1;
          final barHeight = isRecording
              ? (12.0 + (amp * 48.0) * (1.0 - offset)).clamp(8.0, 56.0)
              : 8.0;

          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            width: 4,
            height: barHeight,
            decoration: BoxDecoration(
              color: isRecording
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildEngineStatusChip(
    BuildContext context,
    OfflineModelStatus status,
  ) {
    final theme = Theme.of(context);

    String label;
    IconData icon;
    Color color;

    switch (status) {
      case OfflineModelStatus.ready:
        label = 'الإضافة بالصوت جاهزة دون إنترنت';
        icon = Icons.offline_bolt_rounded;
        color = theme.brightness == Brightness.dark
            ? AppColors.darkIncome
            : AppColors.lightIncome;
        break;
      case OfflineModelStatus.missingModel:
        label = 'الإضافة بالصوت تحتاج إلى تجهيز';
        icon = Icons.info_outline_rounded;
        color = theme.colorScheme.onSurface;
        break;
      case OfflineModelStatus.invalidModel:
        label = 'يلزم إعادة تجهيز الإضافة بالصوت';
        icon = Icons.warning_amber_rounded;
        color = theme.colorScheme.error;
        break;
      case OfflineModelStatus.loading:
        label = 'جارٍ تجهيز الإضافة بالصوت…';
        icon = Icons.hourglass_top_rounded;
        color = theme.colorScheme.primary;
        break;
      case OfflineModelStatus.unsupported:
      case OfflineModelStatus.error:
        label = 'تعذّر تشغيل التفريغ المحلي';
        icon = Icons.warning_amber_rounded;
        color = theme.colorScheme.error;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppRadius.br8,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
