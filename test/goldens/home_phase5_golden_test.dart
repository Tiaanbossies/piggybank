// Home at the two phone widths the locked Home decisions name (DEC-019): 360 dp
// and 411 dp, light and dark. Regenerate with:
//   flutter test --update-goldens test/goldens/home_phase5_golden_test.dart
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screenshot_harness.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final width in [360.0, 411.0]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testShot('home ${width.toInt()} dp (${mode.name})', (tester) async {
        await pumpShell(tester, '/', mode: mode, size: Size(width, phoneSize.height));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('home_phase5/home_${width.toInt()}_${mode.name}.png'),
        );
        endShot();
      });
    }
  }
}
