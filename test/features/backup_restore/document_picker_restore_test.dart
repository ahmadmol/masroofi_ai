import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/security/authenticated_cipher.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/features/backup_restore/data/backup_restore_service.dart';
import 'package:masroofi_ai/features/backup_restore/presentation/backup_restore_sheets.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';

class _ExternalOnlyBackupService extends BackupRestoreService {
  _ExternalOnlyBackupService({
    required super.eventStore,
    required super.settingsRepository,
    required super.appDirectories,
  });

  @override
  Future<List<File>> listAvailableBackups({Directory? targetDir}) async => [];
}

void main() {
  testWidgets('a non-backup SAF document is rejected before password entry', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('masroofi-picker-');
    final directories = AppDirectories(overrideBaseDir: directory);
    final store = LocalEventStore(Directory('${directory.path}/ledger'));
    final service = _ExternalOnlyBackupService(
      eventStore: store,
      settingsRepository: LocalAppSettingsRepository(
        appDirectories: directories,
      ),
      appDirectories: directories,
    );
    final openFile = File('${directory.path}/import-document.backup');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('masroofi/documents');
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await store.dispose();
      await directory.delete(recursive: true);
    });

    var canceled = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'openDocument');
      if (canceled) return null;
      return {'path': openFile.path, 'displayName': 'ملف تجريبي'};
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [backupRestoreServiceProvider.overrideWithValue(service)],
        child: const MaterialApp(home: Scaffold(body: RestoreBackupSheet())),
      ),
    );
    await tester.pumpAndSettle();

    final pick = find.text('اختيار ملف نسخة…');
    Future<void> awaitPickerResult() async {
      for (var attempt = 0; attempt < 100; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        final button = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'اختيار ملف نسخة…'),
        );
        if (button.onPressed != null) return;
      }
      fail('The document picker did not finish');
    }

    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('هذا الملف ليس نسخة مصروفي'), findsNothing);

    canceled = false;
    openFile.writeAsStringSync('not a backup');
    await tester.runAsync(() => tester.tap(pick));
    await awaitPickerResult();
    expect(find.text('هذا الملف ليس نسخة مصروفي'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(openFile.existsSync(), isFalse);

    openFile.writeAsStringSync(AuthenticatedCipher.magicHeader);
    await tester.runAsync(() => tester.tap(pick));
    await awaitPickerResult();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('ملف تجريبي'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
  });
}
