import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/theme/app_theme.dart';
import 'package:piggybank/core/theme/app_tokens.dart';
import 'package:piggybank/shared/widgets/group_card.dart';

void main() {
  for (final amount in ['R\u00A050,00', 'R\u00A0123\u00A0456\u00A0789,00']) {
    testWidgets('at 200 % text a stacked $amount keeps the right edge, uncut (DEC-019)', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: GroupRow(
            leadingIcon: Icons.savings_outlined,
            title: 'Everyday',
            // The shape Accounts uses: a figure and a chevron.
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [Text(amount), const Icon(Icons.chevron_right)],
            ),
          ),
        ),
      ));

      final row = tester.getRect(find.byType(GroupRow));
      final chevron = tester.getRect(find.byIcon(Icons.chevron_right));
      expect(chevron.right, moreOrLessEquals(row.right - AppSpace.cardPad, epsilon: 0.5));
      expect(tester.getRect(find.text(amount)).left, greaterThanOrEqualTo(row.left));
      expect(tester.takeException(), isNull);
    });
  }
}
