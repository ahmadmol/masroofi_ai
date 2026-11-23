import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/audio/audio_recorder_service.dart';
import '../../../core/audio/microphone_permission_status.dart';
import '../data/local_audio_recorder_service.dart';
import 'voice_drafts.dart';

final quickRecorderProvider = Provider<AudioRecorderService>((ref) {
  final recorder = LocalAudioRecorderService(retainCompletedAudio: true);
  ref.onDispose(() => unawaited(recorder.dispose()));
  return recorder;
});

bool _sheetOpen = false;

Future<void> showQuickVoiceCapture(BuildContext context) async {
  if (_sheetOpen) return;
  _sheetOpen = true;
  try {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => const QuickVoiceCapture(),
    );
  } finally {
    _sheetOpen = false;
  }
}

class QuickVoiceCapture extends ConsumerStatefulWidget {
  const QuickVoiceCapture({super.key});

  @override
  ConsumerState<QuickVoiceCapture> createState() => _QuickVoiceCaptureState();
}

class _QuickVoiceCaptureState extends ConsumerState<QuickVoiceCapture>
    with WidgetsBindingObserver {
  final _elapsed = Stopwatch();
  late final AudioRecorderService _recorder;
  Timer? _clock;
  bool _starting = true,
      _recording = false,
      _finishing = false,
      _closeRequested = false;
  bool _background = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _recorder = ref.read(quickRecorderProvider);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        final permission = await _recorder.requestPermissionOnUserAction();
        if (!mounted || _closeRequested) return;
        if (permission != MicrophonePermissionStatus.granted) {
          setState(() => _error = 'اسمح بالميكروفون لتسجيل إدخال صوتي');
          return;
        }
        if (ref.read(voiceDraftsProvider).value == null) {
          await ref.read(voiceDraftsProvider.future);
        }
        if (!mounted || _closeRequested) return;
        await _recorder.startCapture(captureId: 'quick_${const Uuid().v4()}');
        if (!mounted || _closeRequested || _background) {
          await _recorder.cancelAndDelete();
          if (mounted && !_closeRequested) Navigator.of(context).pop();
          return;
        }
        _elapsed.start();
        setState(() => _recording = true);
        _clock = Timer.periodic(const Duration(seconds: 1), (_) {
          if (_elapsed.elapsed.inSeconds >= 60) {
            unawaited(_finish());
          } else if (mounted) {
            setState(() {});
          }
        });
      } catch (_) {
        if (mounted) setState(() => _error = 'تعذر بدء التسجيل');
      } finally {
        _starting = false;
        if (mounted && _closeRequested) {
          Navigator.of(context).pop();
        } else if (mounted) {
          setState(() {});
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _background = false;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _background = true;
      if (_recording) unawaited(_finish());
    }
  }

  Future<void> _finish() async {
    if (!_recording || _finishing || _closeRequested) return;
    final drafts = ref.read(voiceDraftsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _finishing = true);
    _clock?.cancel();
    _elapsed.stop();
    var closed = false;
    try {
      final audio = await _recorder.stop();
      // Close before transcription. The app-scoped notifier owns the job.
      if (mounted) {
        Navigator.of(context).pop();
        closed = true;
      }
      await drafts.enqueue(audio);
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('جارٍ تجهيز المسودة الصوتية')),
        );
      }
    } catch (_) {
      if (mounted && !closed) {
        await _recorder.cancelAndDelete().catchError((Object _) {});
        if (mounted) Navigator.of(context).pop();
      }
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('تعذر حفظ المسودة الصوتية')),
        );
      }
    }
  }

  Future<void> _cancel() async {
    if (_finishing || _closeRequested) return;
    _closeRequested = true;
    if (_starting) return;
    _clock?.cancel();
    try {
      if (_recording) await _recorder.cancelAndDelete();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      _closeRequested = false;
      if (mounted) setState(() => _error = 'تعذر إلغاء التسجيل');
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (_recording && !_finishing && !_closeRequested) {
      unawaited(_recorder.cancelAndDelete().catchError((Object _) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = _elapsed.elapsed.inSeconds;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_cancel());
      },
      child: Material(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.all(16),
          child: Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'إيقاف التسجيل',
                onPressed: _recording && !_finishing ? _finish : null,
                icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _error != null
                    ? Text(_error!)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _starting
                                ? 'جارٍ فتح الميكروفون'
                                : _finishing
                                ? 'جارٍ إنهاء التسجيل'
                                : 'تسجيل · ${elapsed ~/ 60}:${(elapsed % 60).toString().padLeft(2, '0')}',
                          ),
                          const Text('يُحفظ التسجيل كمسودة في السجل'),
                          StreamBuilder<double>(
                            stream: _recorder.amplitudeStream,
                            builder: (context, snapshot) =>
                                LinearProgressIndicator(
                                  value: (snapshot.data ?? 0)
                                      .clamp(0.0, 1.0)
                                      .toDouble(),
                                  semanticsLabel: 'مستوى الصوت',
                                ),
                          ),
                        ],
                      ),
              ),
              IconButton(
                tooltip: 'إلغاء التسجيل',
                onPressed: _finishing ? null : _cancel,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
