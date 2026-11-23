import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/features/settings/presentation/installed_version_label.dart';

void main() {
  const channel = MethodChannel('masroofi/app_info');
  testWidgets('shows the full installed Android version', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'installedVersion');
      return {'versionName': '2.7.5', 'versionCode': 123};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: InstalledVersionLabel())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('الإصدار 2.7.5+123'), findsOneWidget);
  });

  testWidgets('does not invent a version when package data is unavailable', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: InstalledVersionLabel())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('رقم الإصدار غير متاح'), findsOneWidget);
  });
}
