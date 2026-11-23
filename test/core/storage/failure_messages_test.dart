import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/audio/audio_capture_failure.dart';
import 'package:masroofi_ai/core/design_system/components/app_error_state.dart';
import 'package:masroofi_ai/core/security/authenticated_cipher.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';

void main() {
  const internal = 'internal-fixture-value';
  final failures = <(Object, String, bool)>[
    (const StorageFailure(internal), 'تعذّر الوصول إلى البيانات', true),
    (CorruptDataFailure(internal), 'تعذّر التحقق من سلامة البيانات', true),
    (
      UnsupportedSchemaVersionFailure(storedVersion: 2, supportedVersion: 1),
      'تتطلب هذه البيانات إصداراً أحدث',
      false,
    ),
    (
      const BackupAuthenticationFailure(internal),
      'تعذّر فتح النسخة المشفرة',
      true,
    ),
    (const AudioStorageFailure(internal), 'تعذّر حفظ التسجيل', true),
    (const SocketException(internal), 'تعذّر الاتصال', true),
    (StateError(internal), 'أعد المحاولة لتحميل البيانات', true),
  ];

  for (final (failure, expected, canRetry) in failures) {
    testWidgets('shows a safe message for ${failure.runtimeType}', (
      tester,
    ) async {
      var retries = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppErrorState.readFailure(
              error: failure,
              onRetry: () => retries++,
            ),
          ),
        ),
      );

      expect(find.textContaining(expected), findsOneWidget);
      expect(find.textContaining(internal), findsNothing);
      final retry = find.text('إعادة المحاولة');
      expect(retry, canRetry ? findsOneWidget : findsNothing);
      if (canRetry) {
        await tester.tap(retry);
        expect(retries, 1);
      }
    });
  }
}
