import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/app/theme/app_theme.dart';
import 'package:masroofi_ai/core/design_system/components/amount_text.dart';
import 'package:masroofi_ai/core/design_system/components/app_balance_card.dart';
import 'package:masroofi_ai/core/design_system/components/app_buttons.dart';
import 'package:masroofi_ai/core/design_system/components/app_card.dart';
import 'package:masroofi_ai/core/design_system/components/app_empty_state.dart';
import 'package:masroofi_ai/core/design_system/components/app_error_state.dart';
import 'package:masroofi_ai/core/design_system/components/finance_metric_card.dart';
import 'package:masroofi_ai/core/design_system/components/glass_surface.dart';
import 'package:masroofi_ai/core/money/currency_era.dart';
import 'package:masroofi_ai/core/money/money_amount.dart';

void main() {
  testWidgets('tonal button text and background keep contrast in both themes', (
    tester,
  ) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: AppButton.tonal(label: 'أضف الأداة', onPressed: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final background = button.style!.backgroundColor!.resolve({})!;
      final foreground = tester
          .widget<Text>(find.text('أضف الأداة'))
          .style!
          .color!;
      final luminances = [
        background.computeLuminance(),
        foreground.computeLuminance(),
      ]..sort();
      expect(
        (luminances.last + .05) / (luminances.first + .05),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets('monthly cash flow title fits RTL cards at larger text sizes', (
    tester,
  ) async {
    const title = 'صافي تدفق الشهر';
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 1.3, 2.0]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: const Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 174,
                      child: FinanceMetricCard(
                        title: title,
                        iconData: Icons.balance,
                        valueText: '- 153,600 ل.س جديدة',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(title),
        );
        expect(paragraph.maxLines, isNull);
        expect(paragraph.overflow, isNot(TextOverflow.ellipsis));
        expect(paragraph.size.height, greaterThan(0));
        expect(tester.takeException(), isNull, reason: '$brightness / $scale');
      }
    }
  });

  testWidgets('اختبار مكونات نظام التصميم (Design System Components)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const AppCard(child: Text('محتوى بطاقة التصميم')),
                const GlassSurface(child: Text('سطح زجاجي تفاعلي')),
                AmountText(
                  amount: MoneyAmount.fromNewSyp(1250),
                  era: CurrencyEra.newEra,
                ),
                const AppBalanceCard(
                  todayExpenseQirsh: 0,
                  preferredCurrencyEra: CurrencyEra.newEra,
                ),
                FinanceMetricCard(
                  title: 'المصروف التجريبي',
                  iconData: Icons.wallet,
                  valueText: '100',
                ),
                AppButton.filled(label: 'زر تجريبي أساسي', onPressed: () {}),
                const AppEmptyState(
                  title: 'حالة فارغة تجريبية',
                  description: 'وصف الحالة الفارغة',
                ),
                AppErrorState(
                  title: 'حالة خطأ تجريبية',
                  message: 'رسالة الخطأ',
                  onRetry: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.text('محتوى بطاقة التصميم'), findsOneWidget);
    expect(find.text('سطح زجاجي تفاعلي'), findsOneWidget);
    expect(find.text('المصروف التجريبي'), findsOneWidget);
    expect(find.text('زر تجريبي أساسي'), findsOneWidget);
    expect(find.text('حالة فارغة تجريبية'), findsOneWidget);
    expect(find.text('حالة خطأ تجريبية'), findsOneWidget);
  });
}
