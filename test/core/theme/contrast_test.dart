// The visual spec's contrast table (docs/visual-rework/04-visual-spec.md
// §1.4) as a test over the real tokens, so a changed hex that breaks WCAG AA
// fails here instead of on someone's phone. Floors: 4.5:1 for text, 3:1 for
// UI parts and large figures (WCAG 1.4.3, 1.4.11).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/theme/app_tokens.dart';

double _channel(double c) => c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) => 0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const _text = 4.5;
const _ui = 3.0;

/// (label, foreground, background, floor) for one theme.
List<(String, Color, Color, double)> pairs(AppTokens t) => [
      ('ink on bg', t.ink, t.bg, _text),
      ('ink on surface', t.ink, t.surface, _text),
      ('muted on bg', t.muted, t.bg, _text),
      ('muted on surface', t.muted, t.surface, _text),
      ('muted on sunk', t.muted, t.sunk, _text),
      ('inkFaint on surface', t.inkFaint, t.surface, _text),
      ('inkFaint on sunk', t.inkFaint, t.sunk, _text),
      ('onPrimary on primary', t.onPrimary, t.primary, _text),
      ('primary on surface', t.primary, t.surface, _text),
      ('primary on bg', t.primary, t.bg, _text),
      ('onPrimaryContainer on primaryContainer', t.onPrimaryContainer, t.primaryContainer, _text),
      ('positive on surface', t.positive, t.surface, _text),
      ('danger on surface', t.danger, t.surface, _text),
      ('danger on bg', t.danger, t.bg, _text),
      ('onDangerContainer on dangerContainer', t.onDangerContainer, t.dangerContainer, _text),
      ('hero figure on hero', t.heroInk, t.hero, _text),
      ('hero secondary on hero', t.heroSecondary, t.hero, _text),
      ('danger on hero', t.danger, t.hero, _text),
      ('positive on hero', t.positive, t.hero, _text),
      ('ink on sunk', t.ink, t.sunk, _text),
      ('ink on surfaceRaised', t.ink, t.surfaceRaised, _text),
      ('muted on surfaceRaised', t.muted, t.surfaceRaised, _text),
      ('inkFaint on bg', t.inkFaint, t.bg, _text),
      ('inkFaint on surfaceRaised', t.inkFaint, t.surfaceRaised, _text),
      ('hero bar on track', t.heroBar, t.heroTrack, _ui),
      ('hero bar on hero', t.heroBar, t.hero, _ui),
      ('outline on surface', t.outline, t.surface, _ui),
      ('outline on sunk', t.outline, t.sunk, _ui),
      ('outline on surfaceRaised', t.outline, t.surfaceRaised, _ui),
      ('primary on primaryContainer', t.primary, t.primaryContainer, _ui),
      ('focus ring on bg', t.primary, t.bg, _ui),
      for (final f in CategoryFamily.values) ('${f.name} icon on tile', t.categoryIcon(f), t.categoryTile(f), _ui),
      for (var i = 0; i < t.chartSeries.length; i++) ('chart series $i on surface', t.chartSeries[i], t.surface, _ui),
    ];

// ---- Colour-vision separation (OKLab delta E) ------------------------------
// Machado, Oliveira & Fernandes (2009), severity 1.0, applied in linear RGB.
const _cvd = <String, List<List<double>>>{
  'deutan': [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]],
  'protan': [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
  'tritan': [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]],
};

double _toLinear(double c) => c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _toSrgb(double c) {
  final v = math.min(math.max(c, 0.0), 1.0);
  return v <= 0.0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4).toDouble() - 0.055;
}

/// What a viewer with a [kind] deficiency sees; `null` is normal vision.
Color _seen(Color c, String? kind) {
  if (kind == null) return c;
  final r = _toLinear(c.r), g = _toLinear(c.g), b = _toLinear(c.b);
  final m = _cvd[kind]!;
  double row(List<double> k) => k[0] * r + k[1] * g + k[2] * b;
  int ch(double v) => (_toSrgb(v) * 255).round();
  return Color.fromARGB(255, ch(row(m[0])), ch(row(m[1])), ch(row(m[2])));
}

/// OKLab (Ottosson, 2020): perceptually uniform, so Euclidean distance is a delta E.
List<double> _oklab(Color c) {
  final r = _toLinear(c.r), g = _toLinear(c.g), b = _toLinear(c.b);
  final l = math.pow(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b, 1 / 3).toDouble();
  final m = math.pow(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b, 1 / 3).toDouble();
  final s = math.pow(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b, 1 / 3).toDouble();
  return [
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

/// The smallest delta E between any two colours in [colors], as seen under [kind].
double _minDe(List<Color> colors, String? kind) {
  final lab = [for (final c in colors) _oklab(_seen(c, kind))];
  var min = double.infinity;
  for (var i = 0; i < lab.length; i++) {
    for (var j = i + 1; j < lab.length; j++) {
      double sq(double x) => x * x;
      final d = math.sqrt(sq(lab[i][0] - lab[j][0]) + sq(lab[i][1] - lab[j][1]) + sq(lab[i][2] - lab[j][2]));
      min = math.min(min, d);
    }
  }
  return min;
}

void main() {
  for (final (name, tokens) in [('light', AppTokens.light), ('dark', AppTokens.dark)]) {
    group('$name theme meets WCAG AA', () {
      for (final (label, fg, bg, floor) in pairs(tokens)) {
        test(label, () {
          final ratio = contrast(fg, bg);
          expect(ratio, greaterThanOrEqualTo(floor), reason: '$label is ${ratio.toStringAsFixed(2)}:1, floor $floor');
        });
      }
    });
  }

  // Regression floors, set just under the shipped palette (DESIGN.md, Colour).
  // Chart series: the old dark sage slot scored 0.021 under deuteranopia and
  // would fail this floor. Tiles: pale light fills separate less by design, so
  // the tile floor covers dark only. Light categories also carry icon and label.
  for (final (name, tokens) in [('light', AppTokens.light), ('dark', AppTokens.dark)]) {
    test('$name chart series stay separable under normal vision and each deficiency', () {
      for (final kind in <String?>[null, 'deutan', 'protan', 'tritan']) {
        expect(_minDe(tokens.chartSeries, kind), greaterThanOrEqualTo(0.04),
            reason: '${kind ?? 'normal'} vision: chart min dE');
      }
    });
  }

  test('dark category tiles stay separable under normal vision and each deficiency', () {
    for (final kind in <String?>[null, 'deutan', 'protan', 'tritan']) {
      expect(_minDe(AppTokens.dark.tiles, kind), greaterThanOrEqualTo(0.015),
          reason: '${kind ?? 'normal'} vision: dark tile min dE');
    }
  });

  test('the formula matches the spec\'s measured values', () {
    // Spec §1.4: white on primary 8.01, hero figure 10.22. Light ink on bg is
    // 15.44 since the warm-charcoal ink (2026-12); the spec's 15.23 was the old olive ink.
    expect(contrast(AppTokens.light.ink, AppTokens.light.bg), closeTo(15.44, 0.02));
    expect(contrast(AppTokens.light.onPrimary, AppTokens.light.primary), closeTo(8.01, 0.02));
    expect(contrast(AppTokens.light.heroInk, AppTokens.light.hero), closeTo(10.22, 0.02));
  });
}
