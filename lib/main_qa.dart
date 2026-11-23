import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appFlavor;
import 'package:path/path.dart' as p;

import 'app/bootstrap.dart';
import 'core/platform/installed_app_info.dart';
import 'core/storage/app_directories.dart';
import 'core/storage/local_event_store_provider.dart';
import 'features/obligations/data/obligations_repository.dart';
import 'features/settings/presentation/settings_controller.dart';
import 'features/voice_capture/data/local_audio_recorder_service.dart';
import 'features/voice_capture/presentation/voice_capture_controller.dart';
import 'features/voice_capture/presentation/voice_drafts.dart';
import 'qa/qa_fixtures.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final info = await InstalledAppInfo.read();
  if (appFlavor != 'qa' ||
      info?.applicationId != 'com.masroofi.masroofi_ai.qa') {
    throw StateError('The QA entry point requires the Android QA package.');
  }
  final scenario = QaFixture.values.byName(
    const String.fromEnvironment('QA_FIXTURE', defaultValue: 'small'),
  );
  final appDirectories = AppDirectories();
  final support = await appDirectories.getSupportDirectory();
  final directories = scenario == QaFixture.small
      ? appDirectories
      : AppDirectories(
          overrideBaseDir: Directory(p.join(support.path, 'qa', scenario.name)),
        );
  await bootstrap(
    directories: directories,
    overrides: [
      appDirectoriesProvider.overrideWithValue(directories),
      if (scenario == QaFixture.obligations &&
          const bool.fromEnvironment('QA_INTERRUPT_OBLIGATION_MARK'))
        obligationsRepositoryProvider.overrideWith(
          (ref) => _InterruptFirstObligationMark(
            ref.watch(localEventStoreProvider),
            File(
              p.join(directories.overrideBaseDir!.path, 'payment_interrupted'),
            ),
          ),
        ),
      voiceDraftDirectoryProvider.overrideWith(
        (_) => directories.getSupportDirectory(),
      ),
      audioRecorderServiceProvider.overrideWith((ref) {
        final service = LocalAudioRecorderService(
          supportDirectory: directories.getSupportDirectory,
          retainCompletedAudio: true,
        );
        ref.onDispose(service.dispose);
        return service;
      }),
    ],
    prepare: (directories, store) =>
        seedQaFixture(scenario, directories, store),
  );
}

class _InterruptFirstObligationMark extends EventSourcedObligationsRepository {
  const _InterruptFirstObligationMark(super.eventStore, this.marker);

  final File marker;

  @override
  Future<void> markObligationPaid({
    required String obligationId,
    required DateTime paidDateUtc,
    String? idempotencyKey,
    String? requiredExpenseId,
  }) async {
    if (requiredExpenseId != null && !await marker.exists()) {
      await marker.writeAsString('86', flush: true);
      exit(86);
    }
    await super.markObligationPaid(
      obligationId: obligationId,
      paidDateUtc: paidDateUtc,
      idempotencyKey: idempotencyKey,
      requiredExpenseId: requiredExpenseId,
    );
  }
}
