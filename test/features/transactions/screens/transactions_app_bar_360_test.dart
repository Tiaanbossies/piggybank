import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:piggybank/features/detection/widgets/review_banner.dart';
import 'package:piggybank/features/transactions/data/transactions_api.dart';
import 'package:piggybank/features/transactions/providers/transactions_provider.dart';
import 'package:piggybank/features/transactions/screens/transactions_screen.dart';

import '../../../goldens/screenshot_harness.dart';
import '../../../test_helpers/mocktail_setup.dart';
import '../../../test_helpers/pump_app.dart';

class _MockTransactionsApi extends Mock implements TransactionsApi {}

void main() {
  setUpAll(() async {
    registerCommonFallbackValues();
    // Real fonts: the default test font is Ahem, which is far wider than the
    // app's, so widths measured with it say nothing about a phone.
    await loadRealFonts();
  });

  testWidgets('Transactions title is not truncated at 360 dp with the review badge showing', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final mockApi = _MockTransactionsApi();
    when(() => mockApi.list(
          accountId: any(named: 'accountId'),
          transactionType: any(named: 'transactionType'),
          dateFrom: any(named: 'dateFrom'),
          dateTo: any(named: 'dateTo'),
          category: any(named: 'category'),
          offset: any(named: 'offset'),
        )).thenAnswer((_) async => const TransactionsPage(total: 0, items: []));

    await pumpApp(
      tester,
      const TransactionsScreen(),
      useAppTheme: true,
      overrides: [
        transactionsApiProvider.overrideWithValue(mockApi),
        pendingReviewCountProvider.overrideWithValue(3),
      ],
    );
    await tester.pumpAndSettle();

    final titleFinder = find.text('Transactions');
    expect(titleFinder, findsOneWidget);
    final style = DefaultTextStyle.of(tester.element(titleFinder)).style;
    final natural = TextPainter(
      text: TextSpan(text: 'Transactions', style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    // A truncated title is laid out in the space left beside the actions, so
    // it measures narrower than its full text.
    expect(tester.getSize(titleFinder).width, greaterThanOrEqualTo(natural.width - 0.5));
  });
}
