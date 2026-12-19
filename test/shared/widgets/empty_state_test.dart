import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/theme/app_theme.dart';
import 'package:piggybank/shared/widgets/state_views.dart';

void main() {
  Future<void> pump(WidgetTester tester, EmptyState state) => tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: Scaffold(body: state)),
      );

  testWidgets('EmptyState renders its primary CTA when given one', (tester) async {
    var taps = 0;
    await pump(
      tester,
      EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: 'No budgets for this month.',
        hint: 'Set one to see how much is left.',
        action: ElevatedButton(onPressed: () => taps++, child: const Text('Add budget')),
      ),
    );
    await tester.tap(find.text('Add budget'));
    expect(taps, 1);
  });

  testWidgets('EmptyState without an action shows no button', (tester) async {
    await pump(tester, const EmptyState(icon: Icons.inbox_outlined, title: 'No imports yet.'));
    expect(find.byType(ElevatedButton), findsNothing);
  });

  testWidgets('a hint longer than two lines is left-aligned; a short one stays centred', (tester) async {
    final long = 'Tap Add transaction below to log one, and Piggybank will keep the running total for you. ' * 6;
    await pump(tester, EmptyState(icon: Icons.inbox_outlined, title: 'No transactions yet.', hint: long));
    expect(tester.widget<Text>(find.text(long)).textAlign, TextAlign.start);

    await pump(tester, const EmptyState(icon: Icons.inbox_outlined, title: 'Nothing yet.', hint: 'Short.'));
    expect(tester.widget<Text>(find.text('Short.')).textAlign, TextAlign.center);
  });
}
