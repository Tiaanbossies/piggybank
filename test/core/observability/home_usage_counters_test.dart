import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/observability/home_usage_counters.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late HomeUsageCounters counters;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    counters = HomeUsageCounters(prefs);
  });

  // 14 Oct 2026 is a Wednesday, so its week runs Mon 12 Oct to Sun 18 Oct.
  final wednesday = DateTime(2026, 10, 14, 10);
  final nextWeek = DateTime(2026, 10, 21, 10);

  HomeUsageWeek thisWeekAt(DateTime at) => withClock(Clock.fixed(at), counters.thisWeek);

  test('a visit that logs counts one open and one open with a log', () {
    withClock(Clock.fixed(wednesday), () {
      counters.homeOpened();
      counters.logSaved();
      counters.homeClosed();
    });

    final week = thisWeekAt(wednesday);
    expect(week.opens, 1);
    expect(week.opensWithLog, 1);
    expect(week.opensWithoutLog, 0);
    expect(week.logs, 1);
  });

  test('a visit that ends without a log is an open without a log', () {
    withClock(Clock.fixed(wednesday), () {
      counters.homeOpened();
      counters.homeClosed();
    });

    final week = thisWeekAt(wednesday);
    expect(week.opens, 1);
    expect(week.opensWithLog, 0);
    expect(week.opensWithoutLog, 1);
    expect(week.logs, 0);
  });

  test('several logs in one visit count every log, but the visit once', () {
    withClock(Clock.fixed(wednesday), () {
      counters.homeOpened();
      counters.logSaved();
      counters.logSaved();
      counters.logSaved();
    });

    final week = thisWeekAt(wednesday);
    expect(week.logs, 3);
    expect(week.opens, 1);
    expect(week.opensWithLog, 1);
  });

  test('a log with no Home visit on screen counts a log, not an open with a log', () {
    withClock(Clock.fixed(wednesday), counters.logSaved);

    final week = thisWeekAt(wednesday);
    expect(week.logs, 1);
    expect(week.opens, 0);
    expect(week.opensWithLog, 0);
  });

  test('each new visit starts unlogged', () {
    withClock(Clock.fixed(wednesday), () {
      counters.homeOpened();
      counters.logSaved();
      counters.homeClosed();
      counters.homeOpened();
      counters.homeClosed();
    });

    final week = thisWeekAt(wednesday);
    expect(week.opens, 2);
    expect(week.opensWithLog, 1);
    expect(week.opensWithoutLog, 1);
  });

  test('counts are kept per calendar week, so a new week starts at zero', () {
    withClock(Clock.fixed(wednesday), () {
      counters.homeOpened();
      counters.logSaved();
    });

    final fresh = thisWeekAt(nextWeek);
    expect(fresh.logs, 0);
    expect(fresh.opens, 0);
    expect(thisWeekAt(wednesday).logs, 1, reason: 'the earlier week is kept');
  });

  test('stores only counts under usage_ keys: no user, amount or category', () {
    withClock(Clock.fixed(wednesday), () {
      counters.homeOpened();
      counters.logSaved();
    });

    expect(prefs.getKeys(), isNotEmpty);
    for (final key in prefs.getKeys()) {
      expect(key, startsWith('usage_'));
      expect(prefs.get(key), isA<int>());
    }
  });
}
