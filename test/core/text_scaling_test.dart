// Home and the other tab roots at 360 dp and 200 % text. A RenderFlex overflow
// fails the test by itself; scrolling builds the lazy rows too.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/screenshot_harness.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final route in tabRoots) {
    testShot('$route fits 360 dp at 200 % text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpShell(tester, route, mode: ThemeMode.light, size: const Size(360, 740));

      for (var i = 0; i < 8; i++) {
        final lists = find.byType(Scrollable).hitTestable();
        if (lists.evaluate().isEmpty) break;
        await tester.drag(lists.first, const Offset(0, -500), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
      }

      endShot();
    });
  }
}
