import 'dart:math';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/format/money.dart';
import 'package:piggybank/core/format/pay_period.dart';
import 'package:piggybank/core/theme/app_theme.dart';
import 'package:piggybank/core/theme/app_tokens.dart';
import 'package:piggybank/features/dashboard/providers/left_to_spend_provider.dart';
import 'package:piggybank/features/dashboard/providers/penny_provider.dart';
import 'package:piggybank/features/dashboard/widgets/left_to_spend_hero.dart';
import 'package:piggybank/features/dashboard/widgets/penny_line.dart';
import 'package:piggybank/features/transactions/providers/transactions_provider.dart';
import 'package:piggybank/shared/widgets/hero_metric_card.dart';

final _source = StateProvider<AsyncValue<LeftToSpend>>(
  (ref) => AsyncValue.data(UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000))),
);

final _now = DateTime(2026, 10, 15, 10);
const _t = AppTokens.light;

/// A fresh container per "app launch": the dismiss state and the pinned line
/// both live in it, so a new one is a cold start.
ProviderContainer _container({LeftToSpend? start, int seed = 1}) {
  final c = ProviderContainer(
    overrides: [
      leftToSpendProvider.overrideWith((ref) => ref.watch(_source)),
      todaySpendProvider.overrideWith((ref) => Future.value(Decimal.fromInt(120))),
      salaryDayProvider.overrideWithValue(null),
      pennyRandomProvider.overrideWithValue(Random(seed)),
    ],
  );
  if (start != null) c.read(_source.notifier).state = AsyncValue.data(start);
  return c;
}

/// The app's root for these tests. Built the same way each time, so
/// re-pumping it rebuilds the tree within the same container.
/// [reduceMotion] sets the OS reduced-motion flag below MaterialApp, where
/// widgets read it (MaterialApp rebuilds its own MediaQuery above).
Widget _app(ProviderContainer c, {bool reduceMotion = false}) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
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

String _line(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('penny-line-text'))).data!;

Color? _valueColor(WidgetTester tester, String text) => tester.widget<Text>(find.text(text)).style?.color;

String _figure(Decimal amount) => HeroMetricCard.wholeRand(formatZAR(amount));

void main() {
  group('pennyTierFor', () {
    test('no budget line means no tier', () {
      expect(pennyTierFor(null), isNull);
      expect(pennyTierFor(const NoBudgets(null)), isNull);
    });

    test('over the line is over', () {
      expect(pennyTierFor(OverBudget(Decimal.fromInt(1))), PennyTier.over);
    });

    test('20% or less left is near the line, more is on track', () {
      PennyTier? at(int remaining) =>
          pennyTierFor(UnderBudget(Decimal.fromInt(remaining), budgeted: Decimal.fromInt(1000)));
      expect(at(500), PennyTier.onTrack);
      expect(at(201), PennyTier.onTrack);
      expect(at(200), PennyTier.nearTheLine);
      expect(at(1), PennyTier.nearTheLine);
    });

    test('an unknown budget total stays on track', () {
      expect(pennyTierFor(UnderBudget(Decimal.fromInt(10))), PennyTier.onTrack);
    });
  });

  group('one state per tier', () {
    testWidgets('on track: on-track copy, accent number, accent bar', (tester) async {
      final c = _container(start: UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();

      expect(pennyLines[PennyTier.onTrack], contains(_line(tester)));
      expect(_valueColor(tester, _figure(Decimal.fromInt(500))), _t.heroInk);
      final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      expect(bar.color, _t.heroBar);
    });

    testWidgets('near the line: near copy, accent number, accent bar', (tester) async {
      final c = _container(start: UnderBudget(Decimal.fromInt(150), budgeted: Decimal.fromInt(1000)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();

      expect(pennyLines[PennyTier.nearTheLine], contains(_line(tester)));
      expect(_valueColor(tester, _figure(Decimal.fromInt(150))), _t.heroInk);
      final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      expect(bar.color, _t.heroBar);
    });

    testWidgets('over: over copy and scarlet number; no bar, because the over card has none', (tester) async {
      final c = _container(start: OverBudget(Decimal.fromInt(50)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();

      expect(pennyLines[PennyTier.over], contains(_line(tester)));
      expect(_valueColor(tester, 'Over by ${_figure(Decimal.fromInt(50))}'), _t.danger);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });
  });

  group('pinning (DEC-015)', () {
    testWidgets('copy stays byte-identical across rebuilds, then changes with the tier in one pump', (tester) async {
      final c = _container(start: UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();
      final first = _line(tester);
      expect(pennyLines[PennyTier.onTrack], contains(first));

      for (var i = 0; i < 3; i++) {
        await tester.pumpWidget(_app(c));
        await tester.pumpAndSettle();
        expect(_line(tester), first);
      }

      // Move the balance across the line: one pump, copy and colour together.
      c.read(_source.notifier).state = AsyncValue.data(OverBudget(Decimal.fromInt(50)));
      await tester.pump();
      await tester.pumpAndSettle();
      final second = _line(tester);
      expect(pennyLines[PennyTier.over], contains(second));
      expect(second, isNot(first));
      expect(_valueColor(tester, 'Over by ${_figure(Decimal.fromInt(50))}'), _t.danger);

      // The new copy then stays fixed on further rebuilds.
      for (var i = 0; i < 3; i++) {
        await tester.pumpWidget(_app(c));
        await tester.pumpAndSettle();
        expect(_line(tester), second);
      }
    });

    testWidgets('colour and copy never disagree: over never shows the on-track line', (tester) async {
      final c = _container(start: OverBudget(Decimal.fromInt(50)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();
      expect(pennyLines[PennyTier.onTrack], isNot(contains(_line(tester))));
    });
  });

  group('dismiss', () {
    testWidgets('hidden for the session, and back on a cold start', (tester) async {
      final c = _container(start: UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('penny-line')), findsOneWidget);

      await tester.tap(find.byKey(const Key('penny-dismiss')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('penny-line')), findsNothing);

      // A rebuild does not bring it back in the same session.
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('penny-line')), findsNothing);

      // A cold start (a new container, nothing persisted) shows Penny again.
      await tester.pumpWidget(const SizedBox());
      final cold = _container(start: UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000)));
      addTearDown(cold.dispose);
      await tester.pumpWidget(_app(cold));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('penny-line')), findsOneWidget);
    });
  });

  group('semantics', () {
    testWidgets('the line is announced once and the illustration contributes no node', (tester) async {
      final handle = tester.ensureSemantics();
      final c = _container(start: UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel(_line(tester)), findsOneWidget);
      final image = tester.widget<Image>(
        find.descendant(of: find.byKey(const Key('penny-line')), matching: find.byType(Image)),
      );
      expect(image.excludeFromSemantics, isTrue);
      handle.dispose();
    });
  });

  group('motion', () {
    testWidgets('reduced motion skips the entrance and paints the final state', (tester) async {
      final c = _container(start: UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c, reduceMotion: true));
      await tester.pump();
      expect(
        find.descendant(of: find.byKey(const Key('penny-line')), matching: find.byType(Opacity)),
        findsNothing,
      );
    });

    testWidgets('normal motion runs the one entrance (control for the test above)', (tester) async {
      final c = _container(start: UnderBudget(Decimal.fromInt(500), budgeted: Decimal.fromInt(1000)));
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pump();
      expect(
        find.descendant(of: find.byKey(const Key('penny-line')), matching: find.byType(Opacity)),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    });
  });
}
