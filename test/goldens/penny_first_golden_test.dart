// Golden shots of Penny's line above Home's hero, one per tier, at 375×812 and
// 390×844. Regenerate only these with:
//   flutter test --update-goldens test/goldens/penny_first_golden_test.dart
@Tags(['golden'])
library;

import 'dart:math';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/format/pay_period.dart';
import 'package:piggybank/core/theme/app_theme.dart';
import 'package:piggybank/features/dashboard/providers/left_to_spend_provider.dart';
import 'package:piggybank/features/dashboard/providers/penny_provider.dart';
import 'package:piggybank/features/dashboard/widgets/left_to_spend_hero.dart';
import 'package:piggybank/features/dashboard/widgets/penny_line.dart';
import 'package:piggybank/features/transactions/providers/transactions_provider.dart';

import 'screenshot_harness.dart';

final _now = DateTime(2026, 10, 15, 10);

const _sizes = [Size(375, 812), Size(390, 844)];

final _states = <String, LeftToSpend>{
  'onTrack': UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000)),
  'nearTheLine': UnderBudget(Decimal.fromInt(150), budgeted: Decimal.fromInt(1000)),
  'over': OverBudget(Decimal.fromInt(50)),
};

void main() {
  setUpAll(loadRealFonts);

  for (final entry in _states.entries) {
    for (final size in _sizes) {
      final w = size.width.toInt();
      final h = size.height.toInt();
      testShot('penny ${entry.key} ${w}x$h', (tester) async {
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);

        final container = ProviderContainer(
          overrides: [
            leftToSpendProvider.overrideWithValue(AsyncValue.data(entry.value)),
            todaySpendProvider.overrideWith((ref) => Future.value(Decimal.fromInt(120))),
            salaryDayProvider.overrideWithValue(null),
            pennyRandomProvider.overrideWithValue(Random(1)),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const PennyLineStrip(),
                      LeftToSpendHero(now: _now),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await settle(tester);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('penny/${entry.key}_${w}x$h.png'),
        );
        endShot();
      });
    }
  }
}
