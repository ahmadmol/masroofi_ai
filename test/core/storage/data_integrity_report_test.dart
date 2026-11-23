import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/platform/installed_app_info.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/data_integrity_report.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:path/path.dart' as p;

void main() {
  test(
    'reports counts and ordered checksums without financial values',
    () async {
      final support = await Directory.systemTemp.createTemp(
        'masroofi-integrity-',
      );
      final directories = AppDirectories(overrideBaseDir: support);
      final store = LocalEventStore(await directories.getEventLogDir());
      addTearDown(() async {
        await store.dispose();
        await support.delete(recursive: true);
      });

      final account = await store.append(
        eventType: LedgerEventTypes.accountCreated,
        payload: {
          'accountId': 'private-account-id',
          'name': 'اسم خاص تجريبي',
          'openingBalanceQirsh': 813912345,
        },
      );
      final renamed = await store.append(
        eventType: LedgerEventTypes.accountRenamed,
        payload: {'accountId': 'private-account-id', 'newName': 'اسم آخر خاص'},
      );
      final draft = File(
        p.join(support.path, 'voice_drafts_v1', 'private.json'),
      );
      await draft.create(recursive: true);
      await draft.writeAsString('نص خاص تجريبي');
      await File('${draft.path}.bak').writeAsString('نسخة');
      final service = DataIntegrityReport(
        store: store,
        directories: directories,
      );

      final report = await service.read(
        version: const InstalledAppInfo(versionName: '1.1.0', versionCode: 14),
      );

      expect(report['eventCount'], 2);
      expect(report['accountCount'], 1);
      expect(report['draftCount'], 1);
      expect(report['lastSequence'], 2);
      expect(report['versionCode'], 14);
      expect(
        report['eventChecksumsSha256'],
        sha256
            .convert(utf8.encode('${account.checksum}\n${renamed.checksum}'))
            .toString(),
      );
      final text = jsonEncode(report);
      for (final value in [
        '813912345',
        'اسم خاص تجريبي',
        'اسم آخر خاص',
        'private-account-id',
        'نص خاص تجريبي',
        'private.json',
      ]) {
        expect(text, isNot(contains(value)));
      }
    },
  );
}
