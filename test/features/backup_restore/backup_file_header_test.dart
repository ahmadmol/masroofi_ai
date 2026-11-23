import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/security/authenticated_cipher.dart';
import 'package:masroofi_ai/features/backup_restore/data/backup_restore_service.dart';

void main() {
  test('recognizes a v1 backup header before requesting a password', () async {
    final directory = await Directory.systemTemp.createTemp('masroofi-header-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/selected.backup');

    await file.writeAsString(AuthenticatedCipher.magicHeader);
    expect(await BackupRestoreService.hasBackupHeader(file), isTrue);

    await file.writeAsString('MASROOFI_BAK_V');
    expect(await BackupRestoreService.hasBackupHeader(file), isFalse);

    await file.writeAsString('Unrelated document contents');
    expect(await BackupRestoreService.hasBackupHeader(file), isFalse);
  });
}
