import 'package:flutter/services.dart';

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.versionName,
    required this.versionCode,
    this.applicationId,
  });

  final String versionName;
  final int versionCode;
  final String? applicationId;

  static Future<InstalledAppInfo?> read() async {
    const channel = MethodChannel('masroofi/app_info');
    try {
      final info = await channel.invokeMapMethod<String, Object?>(
        'installedVersion',
      );
      final name = info?['versionName'];
      final code = info?['versionCode'];
      if (name is String && name.isNotEmpty && code is int) {
        return InstalledAppInfo(
          versionName: name,
          versionCode: code,
          applicationId: info?['applicationId'] as String?,
        );
      }
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    return null;
  }
}
