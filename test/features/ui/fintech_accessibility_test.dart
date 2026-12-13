import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/app/theme/app_theme.dart';
import 'package:masroofi_ai/core/design_system/components/app_balance_card.dart';
import 'package:masroofi_ai/core/design_system/components/app_navigation_bar.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';
import 'package:masroofi_ai/core/money/money_formatter.dart';

Widget _screen(Brightness brightness, Widget child, {bool reduced = true}) =>
    MaterialApp(
      theme: brightness == Brightness.dark
          ? AppTheme.darkTheme
          : AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          disableAnimations: reduced,
          textScaler: const TextScaler.linear(1.3),
        ),
        child: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('masking excludes amounts on the first frame in $brightness', (
      tester,
    ) async {
      const amounts = [987654321, 123456, 45678, 9801];
      var masked = false;
      await tester.pumpWidget(
        _screen(
          brightness,
          Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: StatefulBuilder(
                  builder: (context, update) => AppBalanceCard(
                    preferredCurrencyEra: CurrencyEra.newEra,
                    totalKnownBalanceQirsh: amounts[0],
                    monthIncomeQirsh: amounts[1],
                    monthExpenseQirsh: amounts[2],
                    todayExpenseQirsh: amounts[3],
                    isMasked: masked,
                    onToggleMask: () => update(() => masked = !masked),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      void checkAmounts(bool visible) {
        for (final value in amounts) {
          final money = MoneyAmount.fromQirsh(value);
          final display = MoneyFormatter.format(
            amount: money,
            era: CurrencyEra.newEra,
            abbreviateCurrency: true,
          );
          final spoken = MoneyFormatter.format(
            amount: money,
            era: CurrencyEra.newEra,
            spellOutCurrency: true,
          );
          expect(find.text(display), visible ? findsOneWidget : findsNothing);
          expect(
            find.bySemanticsLabel(RegExp(RegExp.escape(spoken))),
            visible ? findsWidgets : findsNothing,
          );
        }
      }

      checkAmounts(true);
      await tester.tap(find.byTooltip('إخفاء المبالغ'));
      await tester.pump();
      checkAmounts(false);
      await tester.pumpAndSettle();
      checkAmounts(false);
      await tester.tap(find.byTooltip('إظهار المبالغ'));
      await tester.pumpAndSettle();
      checkAmounts(true);
      expect(tester.takeException(), isNull);
    });

    testWidgets('RTL tabs and voice gestures stay distinct in $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final selected = <int>[];
      final actions = <String>[];
      await tester.pumpWidget(
        _screen(
          brightness,
          Scaffold(
            bottomNavigationBar: AppNavigationBar(
              currentIndex: 0,
              onTabSelected: selected.add,
              onVoiceTap: () => actions.add('record'),
              onVoiceLongPress: () => actions.add('type'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tester.binding.hasScheduledFrame, isFalse);
      final mic = find.byType(VoiceOrbButton);
      final center = tester.getCenter(mic);
      expect(center.dx, closeTo(160, 1));
      const labels = ['الرئيسية', 'السجل', 'التقارير', 'أموالي'];
      for (final (index, label) in labels.indexed) {
        final destination = find.text(label);
        final position = tester.getCenter(destination);
        expect(position.dx > center.dx, index < 2);
        expect(tester.getRect(mic).contains(position), isFalse);
        await tester.tap(destination);
      }
      await tester.tap(mic);
      await tester.longPress(mic);
      await tester.pumpAndSettle();
      expect(selected, [0, 1, 2, 3]);
      expect(actions, ['record', 'type']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('balance stays exact for accessibility during count-up', (
    tester,
  ) async {
    final balance = ValueNotifier(100000);
    addTearDown(balance.dispose);
    final card = Scaffold(
      body: Center(
        child: SizedBox(
          width: 320,
          child: ValueListenableBuilder(
            valueListenable: balance,
            builder: (context, value, _) => AppBalanceCard(
              preferredCurrencyEra: CurrencyEra.newEra,
              totalKnownBalanceQirsh: value,
            ),
          ),
        ),
      ),
    );
    String format(int value, {bool spoken = false}) => MoneyFormatter.format(
      amount: MoneyAmount.fromQirsh(value),
      abbreviateCurrency: !spoken,
      spellOutCurrency: spoken,
    );
    await tester.pumpWidget(_screen(Brightness.light, card, reduced: false));
    balance.value = 200000;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(find.text(format(100000)), findsNothing);
    expect(find.text(format(200000)), findsNothing);
    expect(find.bySemanticsLabel(format(200000, spoken: true)), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text(format(200000)), findsOneWidget);

    await tester.pumpWidget(_screen(Brightness.light, card));
    balance.value = 450000;
    await tester.pump();
    expect(find.text(format(450000)), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 90));
    expect(find.text(format(450000)), findsOneWidget);
  });
}
