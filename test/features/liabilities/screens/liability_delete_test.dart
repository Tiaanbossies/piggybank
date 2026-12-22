import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:piggybank/core/api/api_error.dart';
import 'package:piggybank/core/format/money.dart';
import 'package:piggybank/features/liabilities/data/liabilities_api.dart';
import 'package:piggybank/features/liabilities/models/liability.dart';
import 'package:piggybank/features/liabilities/providers/liabilities_provider.dart';
import 'package:piggybank/features/liabilities/screens/liabilities_screen.dart';
import 'package:piggybank/features/liabilities/screens/liability_detail_screen.dart';
import 'package:piggybank/shared/widgets/hero_metric_card.dart';

import '../../../test_helpers/pump_app.dart';

class _MockLiabilitiesApi extends Mock implements LiabilitiesApi {}

Liability _liability(String id, String name, int amount, {bool needsReview = false}) => Liability(
      id: id,
      liabilityType: LiabilityType.personalLoan,
      name: name,
      outstandingAmount: Decimal.fromInt(amount),
      originalBalance: null,
      interestRate: null,
      termMonths: null,
      startDate: null,
      needsReview: needsReview,
    );

/// Undo instead of a confirm (DESIGN.md, Motion, "Deletes"). A liability is
/// deleted from the edit sheet, which opens over its own detail screen.
void main() {
  late _MockLiabilitiesApi api;

  setUp(() {
    api = _MockLiabilitiesApi();
    when(api.list).thenAnswer((_) async => [
          _liability('l1', 'Car loan', 80000, needsReview: true),
          _liability('l2', 'Card', 5000),
        ]);
    when(() => api.listPayments(any())).thenAnswer((_) async => []);
    when(() => api.delete(any())).thenAnswer((_) async {});
  });

  Finder total(int value) => find.text(HeroMetricCard.wholeRand(formatZAR(Decimal.fromInt(value))));

  Future<void> deleteCarLoan(WidgetTester tester, {Finder? edit}) async {
    await pumpApp(
      tester,
      const LiabilitiesScreen(),
      overrides: [liabilitiesApiProvider.overrideWithValue(api)],
      useAppTheme: true,
    );
    await tester.pumpAndSettle();
    expect(total(85000), findsOneWidget);
    await tester.tap(find.text('Car loan'));
    await tester.pumpAndSettle();
    await tester.tap(edit ?? find.byTooltip('Edit liability'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
  }

  testWidgets('returns to the list without the row, then Undo restores it and sends nothing', (tester) async {
    await deleteCarLoan(tester);

    expect(find.byType(LiabilityDetailScreen), findsNothing);
    expect(find.text('Car loan deleted'), findsOneWidget);
    expect(find.text('Car loan'), findsNothing);
    expect(total(5000), findsOneWidget);
    verifyNever(() => api.delete(any()));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));

    expect(find.text('Car loan'), findsOneWidget);
    expect(total(85000), findsOneWidget);
    verifyNever(() => api.delete(any()));
  });

  testWidgets('letting the snackbar run out sends one delete', (tester) async {
    await deleteCarLoan(tester);
    verifyNever(() => api.delete(any()));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    verify(() => api.delete('l1')).called(1);
  });

  testWidgets('a failed delete brings the row back and shows the error', (tester) async {
    when(() => api.delete(any())).thenThrow(const ApiError(statusCode: 500, message: 'Server said no'));
    await deleteCarLoan(tester);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.text('Server said no'), findsOneWidget);
    expect(find.text('Car loan'), findsOneWidget);
    expect(total(85000), findsOneWidget);
  });

  testWidgets('deleting from "Update balance" leaves the detail screen too', (tester) async {
    await deleteCarLoan(tester, edit: find.text('Update balance'));

    expect(find.byType(LiabilityDetailScreen), findsNothing);
    expect(find.text('Car loan deleted'), findsOneWidget);
  });

  testWidgets('deleting the last liability shows the empty state', (tester) async {
    when(api.list).thenAnswer((_) async => [_liability('l1', 'Car loan', 85000)]);
    await deleteCarLoan(tester);

    expect(find.text('No liabilities yet.'), findsOneWidget);
    expect(find.byType(HeroMetricCard), findsNothing);
  });
}
