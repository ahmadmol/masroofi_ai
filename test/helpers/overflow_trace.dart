import 'package:flutter/foundation.dart';

/// يطبع سلسلة الودجت المسببة لأي خطأ تخطيط لحظة حدوثه (للتشخيص).
void traceLayoutErrors() {
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    debugPrint('OVF ${d.exceptionAsString().split('\n').first}');
    for (final l in d.toString().split('\n')) {
      if (l.contains('creator') || l.contains('←') || l.contains('file:///')) {
        debugPrint('   $l');
      }
    }
    prev?.call(d);
  };
}
