import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/observability/home_usage_counters.dart';
import 'package:piggybank/core/theme/shared_preferences_provider.dart';
import 'package:piggybank/features/dashboard/widgets/home_visit_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Widget host(Widget home) => ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(home: home),
      );

  int opens() => HomeUsageCounters(prefs).thisWeek().opens;

  testWidgets('mounting Home counts one open, and rebuilding the child counts nothing more', (tester) async {
    await tester.pumpWidget(host(const HomeVisitScope(child: Text('home'))));
    expect(opens(), 1);

    await tester.pumpWidget(host(const HomeVisitScope(child: Text('home again'))));
    expect(opens(), 1, reason: 'a rebuild is not a new visit');
  });

  testWidgets('leaving and returning to Home counts a second open', (tester) async {
    await tester.pumpWidget(host(const HomeVisitScope(child: Text('home'))));
    await tester.pumpWidget(host(const SizedBox()));
    await tester.pumpWidget(host(const HomeVisitScope(child: Text('home'))));

    expect(opens(), 2);
  });

  testWidgets('leaving Home without a log leaves an open without a log', (tester) async {
    await tester.pumpWidget(host(const HomeVisitScope(child: Text('home'))));
    await tester.pumpWidget(host(const SizedBox()));

    final week = HomeUsageCounters(prefs).thisWeek();
    expect(week.opens, 1);
    expect(week.opensWithoutLog, 1);
  });
}
