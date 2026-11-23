import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/app/safe_mode_app.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';

void main() {
  testWidgets('a newer ledger asks for an update with no recovery action', (
    tester,
  ) async {
    var retryAttempts = 0;
    await tester.pumpWidget(
      SafeModeApp(
        failure: const RequiresNewerAppVersionFailure(),
        retry: () async {
          retryAttempts++;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('إصداراً أحدث من مصروفي'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsNothing);
    expect(retryAttempts, 0);
  });

  testWidgets(
    'a storage failure offers explicit retry without exposing paths',
    (tester) async {
      var retryAttempts = 0;
      await tester.pumpWidget(
        SafeModeApp(
          failure: CorruptDataFailure('synthetic-private-path'),
          retry: () async {
            retryAttempts++;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('synthetic-private-path'), findsNothing);
      expect(
        Directionality.of(tester.element(find.text('إعادة المحاولة'))),
        TextDirection.rtl,
      );
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();
      expect(retryAttempts, 1);
    },
  );
}
