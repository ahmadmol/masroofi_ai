import 'package:masroofi_ai/features/voice_capture/data/voice_draft_store.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/audio/microphone_permission_status.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/quick_voice_capture.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_controller.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_drafts.dart';

import 'voice_capture_controller_test.dart'
    show MockAudioRecorderService, MockTranscriptionEngine;
import 'voice_capture_sheet_test.dart' show SheetLedger;

void main() {
  for (final action in ['stop', 'background', 'cancel']) {
    testWidgets('compact capture handles $action with one recording', (
      tester,
    ) async {
      final directory = Directory.systemTemp.createTempSync(
        'quick_voice_widget',
      );
      final recorder = MockAudioRecorderService()
        ..permStatus = MicrophonePermissionStatus.granted;
      final container = ProviderContainer(
        overrides: [
          voiceDraftDirectoryProvider.overrideWithValue(
            Future.value(directory),
          ),
          quickRecorderProvider.overrideWithValue(recorder),
          speechTranscriptionEngineProvider.overrideWithValue(
            MockTranscriptionEngine(),
          ),
          ledgerReadModelProvider.overrideWith(SheetLedger.new),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await directory.delete(recursive: true);
      });
      await tester.runAsync(() => container.read(voiceDraftsProvider.future));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    showQuickVoiceCapture(context);
                    showQuickVoiceCapture(context);
                  },
                  child: const Text('فتح'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      expect(find.byType(QuickVoiceCapture), findsOneWidget);
      expect(recorder.starts, 1);
      switch (action) {
        case 'stop':
          await tester.tap(find.byTooltip('إيقاف التسجيل'));
        case 'background':
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        case 'cancel':
          await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
      expect(find.byType(QuickVoiceCapture), findsNothing);
      expect(recorder.isRecording, isFalse);
      expect(recorder.stops, action == 'cancel' ? 0 : 1);
      if (action != 'cancel') {
        for (var i = 0; i < 100; i++) {
          final draft = container.read(voiceDraftsProvider).value?.singleOrNull;
          if (draft?.status == VoiceDraftStatus.unclearTranscript) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(
          container.read(voiceDraftsProvider).value?.singleOrNull?.status,
          VoiceDraftStatus.unclearTranscript,
        );
      } else {
        expect(container.read(voiceDraftsProvider).value, isEmpty);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
