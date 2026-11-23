import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/transcription_engine.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../domain/arabic_financial_parser.dart';
import 'voice_capture_controller.dart';
import 'voice_candidates_review_view.dart';
import 'voice_drafts.dart';

bool _voiceSheetOpen = false;

Future<void> showVoiceCaptureSheet(
  BuildContext context, {
  bool startWithText = false,
}) async {
  if (_voiceSheetOpen) return;
  _voiceSheetOpen = true;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => VoiceCaptureSheet(startWithText: startWithText),
    );
    if (saved == true && messenger.mounted) {
      messenger.showSnackBar(const SnackBar(content: Text('تم حفظ الحركات')));
    }
  } finally {
    _voiceSheetOpen = false;
  }
}

class VoiceCaptureSheet extends ConsumerStatefulWidget {
  const VoiceCaptureSheet({super.key, this.startWithText = false});

  final bool startWithText;
  @override
  ConsumerState<VoiceCaptureSheet> createState() => _VoiceCaptureSheetState();
}

class _VoiceCaptureSheetState extends ConsumerState<VoiceCaptureSheet>
    with WidgetsBindingObserver {
  final _text = TextEditingController();
  bool _starting = true, _closing = false, _allowPop = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final controller = ref.read(voiceCaptureControllerProvider.notifier);
      controller.reset();
      if (widget.startWithText) {
        controller.switchToManualTextInput();
      } else {
        await controller.startRecording();
      }
      if (mounted) setState(() => _starting = false);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        ref.read(voiceCaptureControllerProvider).isRecording) {
      unawaited(_finish());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    super.dispose();
  }

  void _preview() {
    final ledger = ref.read(ledgerReadModelProvider).value;
    if (ledger == null) return;
    final state = ref.read(voiceCaptureControllerProvider);
    FocusScope.of(context).unfocus();
    ref
        .read(voiceCaptureControllerProvider.notifier)
        .previewTranscript(
          ParsingContext(
            nowLocal: DateTime.now(),
            requireExplicitEraPerClause: true,
            assumeNewSypForTypedDigits:
                state.isTranscriptManuallyEntered && state.recordedAudio == null,
            defaultAccountId: ledger.primaryAccount?.id,
            activeAccounts: ledger.activeAccounts.toList(),
            availableCategories: ledger.categories.values.toList(),
          ),
        );
  }

  Future<void> _finish() async {
    await ref.read(voiceCaptureControllerProvider.notifier).stopRecording();
  }

  Future<void> _close() async {
    if (_closing || _starting) return;
    final state = ref.read(voiceCaptureControllerProvider);
    if (state.stage == VoiceFlowStage.transcribing ||
        state.stage == VoiceFlowStage.committing) {
      return;
    }
    _closing = true;
    try {
      final controller = ref.read(voiceCaptureControllerProvider.notifier);
      final audio = state.recordedAudio;
      if (audio != null && state.commitResult?.isFullSuccess != true) {
        await ref
            .read(voiceDraftsProvider.notifier)
            .saveForLater(
              audio,
              needsModel: state.modelStatus != OfflineModelStatus.ready,
              unclearTranscript: state.hasUnclearTranscript,
              text: state.transcript,
              raw: state.rawAsrTranscript,
            );
        controller.reset();
      } else {
        await controller.cancelRecording();
      }
      if (!mounted) return;
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop(false);
      });
    } catch (_) {
      _closing = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إلغاء التسجيل؛ حاول مجدداً')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(voiceCaptureControllerProvider);
    ref.listen(voiceCaptureControllerProvider, (previous, next) {
      if (next.stage == VoiceFlowStage.editingTranscript &&
          previous?.stage == VoiceFlowStage.transcribing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final current = ref.read(voiceCaptureControllerProvider);
          if (current.stage != VoiceFlowStage.editingTranscript ||
              current.captureId != next.captureId ||
              current.transcript != next.transcript) {
            return;
          }
          _text.text = next.transcript;
          if (next.transcript.trim().isNotEmpty) _preview();
        });
      }
      if (next.stage == VoiceFlowStage.committed &&
          next.commitResult?.isFullSuccess == true) {
        setState(() => _allowPop = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).pop(true);
        });
      }
    });
    final busy =
        _starting ||
        state.stage == VoiceFlowStage.transcribing ||
        state.stage == VoiceFlowStage.committing;
    final reviewing =
        state.stage == VoiceFlowStage.editingTranscript ||
        state.stage == VoiceFlowStage.reviewingCandidates ||
        state.stage == VoiceFlowStage.committing ||
        state.stage == VoiceFlowStage.committed;
    final theme = Theme.of(context);
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: AnimatedPadding(
        duration: MediaQuery.of(context).disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: .92,
          child: Material(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            color: theme.colorScheme.surfaceContainer,
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.startWithText
                                ? 'إضافة بجملة'
                                : 'إضافة بالصوت',
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                        IconButton(
                          tooltip: 'إلغاء',
                          onPressed: busy ? null : _close,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (busy) ...[
                            const LinearProgressIndicator(),
                            const SizedBox(height: 16),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                _starting
                                    ? (widget.startWithText
                                          ? 'جارٍ التجهيز…'
                                          : 'جارٍ فتح الميكروفون…')
                                    : state.stage == VoiceFlowStage.committing
                                    ? 'جارٍ الحفظ…'
                                    : 'جارٍ تجهيز الحركة…',
                              ),
                            ),
                          ],
                          if (state.isRecording) ...[
                            Icon(
                              Icons.mic_rounded,
                              size: 72,
                              color: theme.colorScheme.primary,
                            ),
                            Semantics(
                              liveRegion: true,
                              child: const Text(
                                'التسجيل جارٍ',
                                textAlign: TextAlign.center,
                              ),
                            ),
                            Text(
                              '${state.recordingDuration.inMinutes.toString().padLeft(2, '0')}:${(state.recordingDuration.inSeconds % 60).toString().padLeft(2, '0')}',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineMedium,
                            ),
                            SizedBox(
                              height: 64,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(
                                  15,
                                  (i) => AnimatedContainer(
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : const Duration(milliseconds: 100),
                                    width: 4,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    height:
                                        8 +
                                        48 *
                                            state.amplitude *
                                            (1 - (i - 7).abs() / 10),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: _finish,
                              icon: const Icon(Icons.stop),
                              label: const Text('إنهاء'),
                            ),
                            TextButton(
                              onPressed: _close,
                              child: const Text('إلغاء'),
                            ),
                          ],
                          if (state.errorMessage != null)
                            Text(
                              state.errorMessage!,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          if (!busy &&
                              state.recordedAudio != null &&
                              state.errorMessage != null &&
                              state.commitResult == null) ...[
                            TextButton.icon(
                              onPressed: () => ref
                                  .read(voiceCaptureControllerProvider.notifier)
                                  .transcribeExistingAudio(
                                    state.recordedAudio!,
                                  ),
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('إعادة تفريغ التسجيل'),
                            ),
                            TextButton.icon(
                              onPressed: _close,
                              icon: const Icon(Icons.save_outlined),
                              label: const Text('حفظ التسجيل كمسودة'),
                            ),
                          ],
                          if (reviewing && !busy) ...[
                            if (!widget.startWithText)
                              const Text('راجع النص والمبلغ قبل الحفظ.'),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _text,
                              autofocus: widget.startWithText,
                              minLines: 2,
                              maxLines: 5,
                              decoration: InputDecoration(
                                labelText: widget.startWithText
                                    ? 'اكتب الحركة'
                                    : 'النص القابل للتعديل',
                                hintText: widget.startWithText
                                    ? 'دفعت 2500 مواصلات'
                                    : null,
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (value) {
                                ref
                                    .read(
                                      voiceCaptureControllerProvider.notifier,
                                    )
                                    .updateTranscript(value);
                              },
                            ),
                            const SizedBox(height: 16),
                            if (state.stage ==
                                VoiceFlowStage.reviewingCandidates)
                              const VoiceCandidatesReviewView(embedded: true)
                            else
                              FilledButton(
                                onPressed: state.transcript.trim().isEmpty
                                    ? null
                                    : _preview,
                                child: const Text('عرض الحركات للمراجعة'),
                              ),
                          ],
                          if (!widget.startWithText &&
                              !busy &&
                              !state.isRecording &&
                              (state.recordedAudio == null ||
                                  state.errorMessage == null)) ...[
                            TextButton.icon(
                              onPressed: () async {
                                await ref
                                    .read(
                                      voiceCaptureControllerProvider.notifier,
                                    )
                                    .cancelRecording();
                                if (!mounted) return;
                                setState(() => _starting = true);
                                await ref
                                    .read(
                                      voiceCaptureControllerProvider.notifier,
                                    )
                                    .startRecording();
                                if (mounted) {
                                  setState(() => _starting = false);
                                }
                              },
                              icon: const Icon(Icons.mic),
                              label: const Text('إعادة التسجيل'),
                            ),
                            if (!reviewing)
                              TextButton(
                                onPressed: () {
                                  ref
                                      .read(
                                        voiceCaptureControllerProvider.notifier,
                                      )
                                      .switchToManualTextInput();
                                  _text.clear();
                                },
                                child: const Text('اكتب النص يدوياً'),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
