import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/features/budgets/models/budget.dart';
import 'package:piggybank/features/budgets/providers/budgets_provider.dart';
import 'package:piggybank/features/imports/screens/imports_screen.dart';

import '../../../test_helpers/pump_app.dart';

/// Watches Home's "Left to spend" source and exposes a button that runs the
/// same refresh the import and receipt-save paths run.
class _Probe extends ConsumerWidget {
  const _Probe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(currentMonthBudgetProgressProvider);
    return ElevatedButton(
      onPressed: () => refreshAfterTransactionWrite(ref),
      child: const Text('refresh'),
    );
  }
}

void main() {
  testWidgets('a transaction write rebuilds Home budget progress', (tester) async {
    var builds = 0;
    await pumpApp(
      tester,
      const _Probe(),
      overrides: [
        currentMonthBudgetProgressProvider.overrideWith((ref) {
          builds++;
          return const <BudgetProgress>[];
        }),
      ],
    );
    await tester.pumpAndSettle();
    expect(builds, 1);

    await tester.tap(find.text('refresh'));
    await tester.pumpAndSettle();
    expect(builds, 2);
  });
}
