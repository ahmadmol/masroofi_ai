import 'package:flutter/widgets.dart';

import 'app/bootstrap.dart';
import 'features/cloud_backup/cloud_backup.dart';
import 'features/cloud_backup/cloud_session.dart';

void main() async {
  await bootstrap();
}

@pragma('vm:entry-point')
Future<void> cloudBackupTask() async {
  WidgetsFlutterBinding.ensureInitialized();
  final success = await runDailyBackup();
  await CloudSession.channel.invokeMethod<void>('finish', success);
}
