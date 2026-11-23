import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:intl/date_symbol_data_local.dart';
import '../core/ledger/ledger_event_types.dart';
import '../features/backup_restore/data/backup_restore_service.dart';
import '../features/settings/data/app_settings_repository.dart';
import '../core/storage/app_directories.dart';
import '../core/storage/local_event_store.dart';
import '../core/storage/local_event_store_provider.dart';
import '../core/storage/storage_failure.dart';
import 'masroofi_app.dart';
import 'safe_mode_app.dart';

/// دالة تهيئة التطبيق وتشغيله
Future<void> bootstrap({
  AppDirectories? directories,
  List<Override> overrides = const [],
  Future<void> Function(AppDirectories, LocalEventStore)? prepare,
}) async {
  WidgetsFlutterBinding.ensureInitialized();

  // تهيئة تنسيق التواريخ باللغة العربية
  try {
    await initializeDateFormatting('ar', null);
  } catch (_) {}

  // تهيئة مجلد التخزين المحلي الآمن
  final appDirs = directories ?? AppDirectories();
  late final LocalEventStore globalStore;
  LocalEventStore? openingStore;
  try {
    final eventLogDir = await appDirs.getEventLogDir();
    openingStore = LocalEventStore(
      eventLogDir,
      supportedEventTypes: LedgerEventTypes.supportedV1,
    );
    await openingStore.init();
    globalStore = openingStore;
  } catch (error) {
    await openingStore?.dispose();
    if (error is! StorageFailure &&
        error is! FileSystemException &&
        error is! PlatformException &&
        error is! FormatException) {
      rethrow;
    }
    runApp(
      ProviderScope(
        key: UniqueKey(),
        child: SafeModeApp(
          failure: error,
          recoveryService: error is CorruptDataFailure && openingStore != null
              ? BackupRestoreService(
                  eventStore: LocalEventStore(
                    openingStore.storageDir,
                    supportedEventTypes: LedgerEventTypes.supportedV1,
                  ),
                  settingsRepository: LocalAppSettingsRepository(
                    appDirectories: appDirs,
                  ),
                  appDirectories: appDirs,
                )
              : null,
          retry: () => bootstrap(
            directories: appDirs,
            overrides: overrides,
            prepare: prepare,
          ),
        ),
      ),
    );
    return;
  }
  if (prepare != null) await prepare(appDirs, globalStore);
  configureGlobalEventStore(globalStore);

  runApp(
    ProviderScope(
      overrides: [
        localEventStoreProvider.overrideWithValue(globalStore),
        ...overrides,
      ],
      child: const MasroofiApp(),
    ),
  );
}
