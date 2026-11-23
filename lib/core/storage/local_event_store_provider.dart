import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../ledger/ledger_event_types.dart';
import 'local_event_store.dart';

final localEventStoreDirProvider = FutureProvider<Directory>((ref) async {
  final directories = ref.watch(appDirectoriesProvider);
  return directories.getEventLogDir();
}, retry: (_, _) => null);

final localEventStoreProvider = Provider<LocalEventStore>((ref) {
  final directories = ref.watch(appDirectoriesProvider);
  if (directories.overrideBaseDir != null) {
    return LocalEventStore(
      Directory('${directories.overrideBaseDir!.path}/event-log'),
      supportedEventTypes: LedgerEventTypes.supportedV1,
    );
  }
  return _globalLocalEventStore ??= LocalEventStore(
    Directory(_globalStoragePath ?? Directory.systemTemp.path),
    supportedEventTypes: LedgerEventTypes.supportedV1,
  );
}, retry: (_, _) => null);

LocalEventStore? _globalLocalEventStore;
String? _globalStoragePath;

void configureGlobalEventStore(LocalEventStore store) {
  _globalLocalEventStore = store;
}

void setGlobalStoragePath(String path) {
  _globalStoragePath = path;
  _globalLocalEventStore = null;
}
