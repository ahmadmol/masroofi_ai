import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _fingerprint = MethodChannel('masroofi/fingerprint');

Future<bool> verifyDashboardFingerprint(BuildContext context) async {
  String? message;
  try {
    switch (await _fingerprint.invokeMethod<String>('authenticate')) {
      case 'verified':
        return true;
      case 'unavailable':
        message = 'أضف بصمة إصبع في إعدادات الهاتف لعرض الأرقام.';
      case 'failed':
        message = 'تعذّر التحقق من البصمة. حاول مرة أخرى.';
    }
  } on PlatformException {
    message = 'تعذّر التحقق من البصمة. حاول مرة أخرى.';
  } on MissingPluginException {
    message = 'التحقق ببصمة الإصبع غير متاح على هذا الجهاز.';
  }
  if (message != null && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
  return false;
}
