import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/audio/recording_session.dart';
import 'package:masroofi_ai/core/ledger/ledger_read_model_provider.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';
import 'package:masroofi_ai/features/transactions/data/event_sourced_transactions_repository.dart';
import 'package:masroofi_ai/features/voice_capture/data/voice_draft_store.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_capture_controller.dart';
import 'package:masroofi_ai/features/voice_capture/presentation/voice_drafts.dart';

import 'voice_capture_sheet_test.dart'
    show SheetLedger, SheetRepository, SheetSettings;
import 'voice_session_isolation_test.dart' show DelayedEngine;

void main() {
  late Directory directory;
  late DelayedEngine engine;
  late SheetRepository ledger;
  late ProviderContainer container;
  const id = 'quick_1234';

  ProviderContainer open() => ProviderContainer(
    overrides: [
      voiceDraftDirectoryProvider.overrideWithValue(Future.value(directory)),
      speechTranscriptionEngineProvider.overrideWithValue(engine),
      ledgerReadModelProvider.overrideWith(SheetLedger.new),
      transactionsRepositoryProvider.overrideWithValue(ledger),
      appSettingsRepositoryProvider.overrideWithValue(SheetSettings()),
    ],
  );

  Future<VoiceDraft> status(VoiceDraftStatus expected) async {
    final changed = Completer<VoiceDraft>();
    final subscription = container.listen(voiceDraftsProvider, (_, next) {
      final draft = next.value?.where((d) => d.id == id).firstOrNull;
      if (draft?.status == expected && !changed.isCompleted) {
        changed.complete(draft);
      }
    }, fireImmediately: true);
    try {
      return await changed.future.timeout(const Duration(seconds: 5));
    } finally {
      subscription.close();
    }
  }

  Future<void> waitForDecoder() async {
    for (var i = 0; i < 100 && engine.inputs.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(engine.inputs, hasLength(1));
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('masroofi_week01');
    engine = DelayedEngine();
    ledger = SheetRepository();
    container = open();
  });

  tearDown(() async {
    container.dispose();
    await directory.delete(recursive: true);
  });

  test(
    'deferred WAV and draft survive reopening and retry without ledger writes',
    () async {
      const capture = 'cap_abc123';
      final wav = File('${directory.path}/voice_temp/$capture/recording.wav');
      await wav.parent.create(recursive: true);
      await wav.writeAsBytes([1, 2, 3]);
      final audio = RecordedAudio(
        captureId: capture,
        filePath: wav.path,
        duration: const Duration(seconds: 1),
        fileSizeBytes: 3,
        format: 'wav',
      );
      await container
          .read(voiceDraftsProvider.notifier)
          .saveForLater(audio, needsModel: true);
      container.dispose();
      container = open();
      final draft = (await container.read(voiceDraftsProvider.future)).single;
      expect(draft.status, VoiceDraftStatus.waitingForModel);
      expect(engine.inputs, isEmpty);
      expect(await wav.readAsBytes(), [1, 2, 3]);
      final attempt = container
          .read(voiceDraftsProvider.notifier)
          .retry(capture);
      await waitForDecoder();
      engine.finish(0, '');
      await attempt;
      expect(
        container.read(voiceDraftsProvider).requireValue.single.status,
        VoiceDraftStatus.unclearTranscript,
      );
      expect(await wav.readAsBytes(), [1, 2, 3]);
      expect(ledger.writes, 0);
    },
  );

  test(
    'rapid duplicate enqueue uses one decoder and persists stable identity; only explicit confirmation writes',
    () async {
      await container.read(voiceDraftsProvider.future);
      final service = container.read(voiceDraftsProvider.notifier);
      final audio = RecordedAudio(
        captureId: id,
        filePath: '${directory.path}/recording.wav',
        duration: const Duration(seconds: 1),
        fileSizeBytes: 32044,
        format: 'wav',
      );
      await Future.wait([service.enqueue(audio), service.enqueue(audio)]);
      await waitForDecoder();
      expect(ledger.writes, 0);
      engine.finish(0, 'صرفت عشرين ألف قديمة قهوة');
      final draft = await status(VoiceDraftStatus.readyForReview);
      final key = draft.candidates.single.idempotencyKey;
      expect(ledger.writes, 0);
      container.dispose();
      container = open();
      final reopened = (await container.read(
        voiceDraftsProvider.future,
      )).single;
      expect(reopened.candidates.single.idempotencyKey, key);
      expect(reopened.candidates.single.amountNewSypQirsh, 20000);
      final recovered = container.read(voiceDraftsProvider.notifier);
      final wav = File('${directory.path}/voice_temp/$id/recording.wav');
      await wav.parent.create(recursive: true);
      await wav.writeAsBytes([1, 2, 3]);
      await Future.wait([recovered.confirm(id), recovered.confirm(id)]);
      expect(ledger.writes, 1);
      expect(ledger.key, key);
      expect((await status(VoiceDraftStatus.confirmed)).approved, isTrue);
      expect(await wav.exists(), isFalse);
    },
  );

  test(
    'reopening recovers a recording interrupted before the draft was written',
    () async {
      final wav = File('${directory.path}/voice_temp/$id/recording.wav');
      await wav.parent.create(recursive: true);
      await wav.writeAsBytes([1, 2, 3]);
      expect(
        (await container.read(voiceDraftsProvider.future)).single.status,
        VoiceDraftStatus.processing,
      );
      await waitForDecoder();
      expect(
        File(engine.inputs.single.filePath).absolute.path.replaceAll('\\', '/'),
        wav.absolute.path.replaceAll('\\', '/'),
      );
      engine.finish(0, 'صرفت ثلاثين ألف قهوة');
      final draft = await status(VoiceDraftStatus.incomplete);
      expect(draft.candidates.single.canBeCommitted, isFalse);
      await expectLater(
        container.read(voiceDraftsProvider.notifier).confirm(id),
        throwsStateError,
      );
      expect(ledger.writes, 0);
    },
  );
}
