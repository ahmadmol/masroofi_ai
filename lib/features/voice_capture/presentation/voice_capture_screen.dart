import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/route_names.dart';
import '../../../core/audio/transcription_engine.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import 'transcription_review_view.dart';
import 'voice_candidates_review_view.dart';
import 'voice_capture_controller.dart';
import 'voice_drafts.dart';
import 'voice_recording_view.dart';

/// الشاشة الرئيسية لتجربة الإدخال الصوتي والمراجعة (Script 03)
class VoiceCaptureScreen extends ConsumerStatefulWidget {
  const VoiceCaptureScreen({super.key});

  @override
  ConsumerState<VoiceCaptureScreen> createState() => _VoiceCaptureScreenState();
}

class _VoiceCaptureScreenState extends ConsumerState<VoiceCaptureScreen>
    with WidgetsBindingObserver {
  bool _savingBeforeExit = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshModel();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshModel();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      final capture = ref.read(voiceCaptureControllerProvider);
      if (capture.isRecording || capture.isPaused) {
        ref.read(voiceCaptureControllerProvider.notifier).stopRecording();
      }
    }
  }

  void _refreshModel() {
    ref.read(voiceCaptureControllerProvider.notifier).refreshEngineStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.dashboard);
    }
  }

  @override
  Widget build(BuildContext context) {
    final voiceState = ref.watch(voiceCaptureControllerProvider);
    final controller = ref.read(voiceCaptureControllerProvider.notifier);

    // تحديد عنوان الشاشة والمرحلة
    String title;
    int currentStep;

    switch (voiceState.stage) {
      case VoiceFlowStage.editingTranscript:
      case VoiceFlowStage.parsing:
        title = 'مراجعة النص والتفريغ';
        currentStep = 2;
        break;
      case VoiceFlowStage.reviewingCandidates:
      case VoiceFlowStage.committing:
      case VoiceFlowStage.committed:
        title = 'مراجعة وتأكيد الحركات';
        currentStep = 3;
        break;
      default:
        title = 'التسجيل الصوتي الذكي';
        currentStep = 1;
        break;
    }

    final recording = voiceState.isRecording || voiceState.isPaused;
    final busy =
        _savingBeforeExit ||
        voiceState.stage == VoiceFlowStage.transcribing ||
        voiceState.stage == VoiceFlowStage.committing;
    final unresolvedRecording =
        voiceState.recordedAudio != null &&
        voiceState.errorMessage != null &&
        voiceState.commitResult == null;

    Future<void> leaveReview() async {
      if (_savingBeforeExit) return;
      if (unresolvedRecording) {
        setState(() => _savingBeforeExit = true);
        try {
          await ref
              .read(voiceDraftsProvider.notifier)
              .saveForLater(
                voiceState.recordedAudio!,
                needsModel: voiceState.modelStatus != OfflineModelStatus.ready,
                unclearTranscript: voiceState.hasUnclearTranscript,
                text: voiceState.transcript,
                raw: voiceState.rawAsrTranscript,
              );
        } catch (_) {
          if (!context.mounted) return;
          setState(() => _savingBeforeExit = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذّر حفظ المسودة. حاول مجدداً.')),
          );
          return;
        }
      }
      if (!mounted) return;
      controller.reset();
      _leave();
    }

    Future<void> leaveRecording() async {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('إلغاء التسجيل؟'),
          content: const Text('سيُحذف التسجيل الجاري عند الإلغاء.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('متابعة التسجيل'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('إلغاء وحذف التسجيل'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
      await controller.cancelRecording();
      if (mounted) _leave();
    }

    return PopScope(
      canPop: !recording && !busy && !unresolvedRecording,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          controller.reset();
        } else if (!busy && recording) {
          await leaveRecording();
        } else if (!busy && unresolvedRecording) {
          await leaveReview();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: IconButton(
            icon: const BackButtonIcon(),
            onPressed: busy
                ? null
                : recording
                ? leaveRecording
                : leaveReview,
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(36),
            child: _buildStepIndicator(context, currentStep),
          ),
        ),
        body: SafeArea(child: _buildBody(voiceState)),
      ),
    );
  }

  Widget _buildStepIndicator(BuildContext context, int currentStep) {
    final theme = Theme.of(context);
    final steps = ['التسجيل', 'النص', 'المراجعة'];

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s20,
        vertical: AppSpacing.s8,
      ),
      child: Row(
        children: List.generate(steps.length, (index) {
          final stepNum = index + 1;
          final isPassed = stepNum <= currentStep;
          final isCurrent = stepNum == currentStep;

          return Expanded(
            child: Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: isPassed
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '$stepNum',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isPassed
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s4),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      steps[index],
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: isCurrent
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isPassed
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                if (index < steps.length - 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s4,
                    ),
                    child: SizedBox(
                      width: AppSpacing.s12,
                      height: 2,
                      child: ColoredBox(
                        color: stepNum < currentStep
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildBody(VoiceCaptureState state) {
    switch (state.stage) {
      case VoiceFlowStage.editingTranscript:
      case VoiceFlowStage.parsing:
        return const TranscriptionReviewView();
      case VoiceFlowStage.reviewingCandidates:
      case VoiceFlowStage.committing:
      case VoiceFlowStage.committed:
        return const VoiceCandidatesReviewView();
      default:
        return const VoiceRecordingView();
    }
  }
}
