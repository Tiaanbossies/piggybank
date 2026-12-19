import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/format/money.dart';
import 'package:piggybank/core/theme/app_theme.dart';
import 'package:piggybank/shared/widgets/money_text.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: Scaffold(body: child)),
      );

  testWidgets('MoneyText is right-aligned, tabular ZAR at the row size', (tester) async {
    await pump(tester, const MoneyText(1200));
    final text = tester.widget<Text>(find.text(formatZAR(1200)));
    expect(text.textAlign, TextAlign.end);
    expect(text.style!.fontSize, 16);
    expect(text.style!.fontFeatures, contains(const FontFeature.tabularFigures()));
  });

  testWidgets('MoneyText dense drops to 14 px for DataTable and two-column cells', (tester) async {
    await pump(tester, const MoneyText(-89.5, size: MoneySize.dense));
    final text = tester.widget<Text>(find.text(formatZAR(-89.5)));
    expect(text.style!.fontSize, 14);
    expect(text.style!.fontFeatures, contains(const FontFeature.tabularFigures()));
  });
}
