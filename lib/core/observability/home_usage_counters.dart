import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/shared_preferences_provider.dart';

/// Local-only usage counters for DEC-027: `logs-per-week` and
/// `opens-without-log`.
///
/// POPIA-safe by construction: these are plain integers per calendar week,
/// stored on this device only. No user id, no amount, no category and no
/// third-party SDK, and nothing is sent anywhere. The numbers are read on the
/// device and never collected, so they are not visible centrally.
///
/// `opens-without-log` is `opens - opensWithLog`: a Home visit that ended
/// without a persisted log. Storage is a few integers per week.
class HomeUsageCounters {
  HomeUsageCounters(this._prefs);

  final SharedPreferences _prefs;

  // Whether a Home visit is on screen, and whether it has already logged.
  // In memory only.
  bool _visitActive = false;
  bool _visitLogged = false;

  /// Home came on screen. Each visit counts once as an open.
  void homeOpened() {
    _visitActive = true;
    _visitLogged = false;
    _bump('opens');
  }

  /// Home left the screen.
  void homeClosed() => _visitActive = false;

  /// A log persisted (called only after the server acknowledged the write).
  /// Counts toward `logs-per-week`, and marks the current Home visit as one
  /// that logged, at most once per visit.
  void logSaved() {
    _bump('logs');
    if (_visitActive && !_visitLogged) {
      _visitLogged = true;
      _bump('opens_with_log');
    }
  }

  /// The counts for the calendar week that contains today.
  HomeUsageWeek thisWeek() => HomeUsageWeek(
        logs: _read('logs'),
        opens: _read('opens'),
        opensWithLog: _read('opens_with_log'),
      );

  String _key(String name) => 'usage_${name}_${_weekKey(clock.now())}';

  int _read(String name) => _prefs.getInt(_key(name)) ?? 0;

  void _bump(String name) => _prefs.setInt(_key(name), _read(name) + 1);

  /// Monday of the week containing [date], as `yyyy-MM-dd`.
  static String _weekKey(DateTime date) {
    final monday = DateTime(date.year, date.month, date.day).subtract(Duration(days: date.weekday - 1));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${monday.year}-${two(monday.month)}-${two(monday.day)}';
  }
}

/// One week of DEC-027 counts.
class HomeUsageWeek {
  const HomeUsageWeek({required this.logs, required this.opens, required this.opensWithLog});

  final int logs;
  final int opens;
  final int opensWithLog;

  int get opensWithoutLog => opens - opensWithLog;
}

final homeUsageCountersProvider = Provider<HomeUsageCounters>((ref) {
  return HomeUsageCounters(ref.watch(sharedPreferencesProvider));
});
