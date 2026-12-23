// The tab roots, Accounts and Liabilities at 360 dp and 200 % text. A RenderFlex overflow
// fails the test by itself; scrolling builds the lazy rows too.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/features/accounts/screens/accounts_screen.dart';
import 'package:piggybank/features/liabilities/screens/liabilities_screen.dart';

import '../goldens/screenshot_harness.dart';

void main() {
  setUpAll(loadRealFonts);

  void fitsAtDoubleText(String name, Future<void> Function(WidgetTester) pump) {
    testShot('$name fits 360 dp at 200 % text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester);

      for (var i = 0; i < 8; i++) {
        final lists = find.byType(Scrollable).hitTestable();
        if (lists.evaluate().isEmpty) break;
        await tester.drag(lists.first, const Offset(0, -500), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
      }

      endShot();
    });
  }

  const size = Size(360, 740);
  for (final route in tabRoots) {
    fitsAtDoubleText(route, (tester) => pumpShell(tester, route, mode: ThemeMode.light, size: size));
  }
  for (final MapEntry(key: name, value: screen) in const {
    'Accounts': AccountsScreen(),
    'Liabilities': LiabilitiesScreen(),
  }.entries) {
    fitsAtDoubleText(name, (tester) => pumpScreen(tester, screen, mode: ThemeMode.light, size: size));
  }
}
