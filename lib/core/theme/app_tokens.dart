/// "Ledger Pocket" design tokens: colour, space, radius and depth, per
/// `docs/visual-rework/04-visual-spec.md` §1. Widgets read colours from here
/// (or from the [ColorScheme] built on them), never raw hex.
library;

import 'package:flutter/material.dart';

/// Category families for row tiles and chart series (spec §1.3). Identity is
/// carried by the icon and label too, never by colour alone.
enum CategoryFamily { forest, ochre, clay, sage, neutral }

/// Every colour role in spec §1.1 (light) and §1.2 (dark).
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.bg,
    required this.surface,
    required this.surfaceRaised,
    required this.sunk,
    required this.ink,
    required this.muted,
    required this.inkFaint,
    required this.outline,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.positive,
    required this.danger,
    required this.dangerContainer,
    required this.onDangerContainer,
    required this.hero,
    required this.heroInk,
    required this.heroSecondary,
    required this.heroBar,
    required this.heroTrack,
    required this.tiles,
    required this.tileIcons,
    required this.chartSeries,
  });

  final Color bg;
  final Color surface;

  /// The tonal lift in dark mode: AppCard fills, sheets, menus and dialogs,
  /// where depth is tonal instead of a shadow. Equals [surface] in light mode.
  final Color surfaceRaised;
  final Color sunk;
  final Color ink;
  final Color muted;

  /// Tertiary text: timestamps, footnotes and other metadata that sits below
  /// [muted]. Checked at 4.5:1 on both [surface] and [sunk] (contrast_test).
  final Color inkFaint;

  /// Lines and UI boundaries only, never text.
  final Color outline;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color positive;

  /// Over budget, delete and log out only.
  final Color danger;
  final Color dangerContainer;
  final Color onDangerContainer;
  final Color hero;
  final Color heroInk;
  final Color heroSecondary;
  final Color heroBar;
  final Color heroTrack;

  /// Tile fill and icon colour per [CategoryFamily], in enum order.
  final List<Color> tiles;
  final List<Color> tileIcons;

  /// Chart series in order: forest, ochre, clay, sage, violet. The first four
  /// are the category ramp; violet (index 4) is only for the comparison chart.
  final List<Color> chartSeries;

  Color categoryTile(CategoryFamily f) => tiles[f.index];
  Color categoryIcon(CategoryFamily f) => tileIcons[f.index];

  static const light = AppTokens(
    bg: Color(0xFFF7F4EC),
    surface: Color(0xFFFFFDF8),
    surfaceRaised: Color(0xFFFFFDF8),
    sunk: Color(0xFFEFEADF),
    // Warm charcoal and stone (90% warm neutrals). outline is #857E72, not
    // #8E877B: the warmer value falls to 2.97:1 on sunk, under the 3:1 floor.
    ink: Color(0xFF1F1C18),
    muted: Color(0xFF5C574F),
    inkFaint: Color(0xFF6B655C),
    outline: Color(0xFF857E72),
    primary: Color(0xFF1E5B3E),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFDCEBDD),
    onPrimaryContainer: Color(0xFF123A27),
    positive: Color(0xFF1E6B44),
    danger: Color(0xFFA8322D),
    dangerContainer: Color(0xFFF6E1DC),
    onDangerContainer: Color(0xFF7A1F1B),
    hero: Color(0xFFDCEBDD),
    heroInk: Color(0xFF123A27),
    heroSecondary: Color(0xFF3D6150),
    heroBar: Color(0xFF1E5B3E),
    heroTrack: Color(0xFFC4DCC8),
    tiles: [Color(0xFFDCEBDD), Color(0xFFF3E6CC), Color(0xFFF2DED3), Color(0xFFE2ECE5), Color(0xFFEFEADF)],
    tileIcons: [Color(0xFF1E5B3E), Color(0xFF8A5E14), Color(0xFF8A4A2E), Color(0xFF3F6B4E), Color(0xFF595E54)],
    chartSeries: [Color(0xFF1E5B3E), Color(0xFFB9822E), Color(0xFF9A5B3F), Color(0xFF6E9579), Color(0xFF7A5C99)],
  );

  static const dark = AppTokens(
    // Matte warm charcoal, three steps (bg, surface, surfaceRaised). Cards sit
    // on surfaceRaised so they lift off bg (1.25:1, up from 1.09:1 flat).
    bg: Color(0xFF141311),
    surface: Color(0xFF1F1D1A),
    surfaceRaised: Color(0xFF2A2723),
    sunk: Color(0xFF0F0E0C),
    ink: Color(0xFFEFECE4),
    muted: Color(0xFFACA79D),
    // Tuned from #918B80: that fails 4.5:1 on surfaceRaised (4.39:1).
    inkFaint: Color(0xFF958F84),
    // Tuned from #736E65: that fails 3:1 on surfaceRaised (2.94:1).
    outline: Color(0xFF7A7568),
    primary: Color(0xFF8FCBA4),
    onPrimary: Color(0xFF0E2A1C),
    primaryContainer: Color(0xFF24402F),
    onPrimaryContainer: Color(0xFFC6E6CF),
    positive: Color(0xFF8FCBA4),
    danger: Color(0xFFF2A49B),
    dangerContainer: Color(0xFF4A2421),
    onDangerContainer: Color(0xFFF8D5CF),
    hero: Color(0xFF1F3A2A),
    heroInk: Color(0xFFECEAE2),
    heroSecondary: Color(0xFFA9C9B4),
    heroBar: Color(0xFF8FCBA4),
    heroTrack: Color(0xFF2C4A38),
    // Slot [3] was sage (#A9C9B4 / #26332B), which collapsed into forest under
    // deuteranopia (OKLab dE 0.021). Now mineral teal, which keeps dE 0.04+.
    tiles: [Color(0xFF24402F), Color(0xFF3D3220), Color(0xFF3E2A22), Color(0xFF1C3136), Color(0xFF262A26)],
    tileIcons: [Color(0xFF8FCBA4), Color(0xFFE3B866), Color(0xFFE0A283), Color(0xFF6CA6B0), Color(0xFFA7ACA2)],
    chartSeries: [Color(0xFF8FCBA4), Color(0xFFE3B866), Color(0xFFE0A283), Color(0xFF6CA6B0), Color(0xFFB7A3E8)],
  );

  @override
  AppTokens copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceRaised,
    Color? sunk,
    Color? ink,
    Color? muted,
    Color? inkFaint,
    Color? outline,
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? positive,
    Color? danger,
    Color? dangerContainer,
    Color? onDangerContainer,
    Color? hero,
    Color? heroInk,
    Color? heroSecondary,
    Color? heroBar,
    Color? heroTrack,
    List<Color>? tiles,
    List<Color>? tileIcons,
    List<Color>? chartSeries,
  }) {
    return AppTokens(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      sunk: sunk ?? this.sunk,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      inkFaint: inkFaint ?? this.inkFaint,
      outline: outline ?? this.outline,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      positive: positive ?? this.positive,
      danger: danger ?? this.danger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      onDangerContainer: onDangerContainer ?? this.onDangerContainer,
      hero: hero ?? this.hero,
      heroInk: heroInk ?? this.heroInk,
      heroSecondary: heroSecondary ?? this.heroSecondary,
      heroBar: heroBar ?? this.heroBar,
      heroTrack: heroTrack ?? this.heroTrack,
      tiles: tiles ?? this.tiles,
      tileIcons: tileIcons ?? this.tileIcons,
      chartSeries: chartSeries ?? this.chartSeries,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    List<Color> l(List<Color> a, List<Color> b) => [for (var i = 0; i < a.length; i++) c(a[i], b[i])];
    return AppTokens(
      bg: c(bg, other.bg),
      surface: c(surface, other.surface),
      surfaceRaised: c(surfaceRaised, other.surfaceRaised),
      sunk: c(sunk, other.sunk),
      ink: c(ink, other.ink),
      muted: c(muted, other.muted),
      inkFaint: c(inkFaint, other.inkFaint),
      outline: c(outline, other.outline),
      primary: c(primary, other.primary),
      onPrimary: c(onPrimary, other.onPrimary),
      primaryContainer: c(primaryContainer, other.primaryContainer),
      onPrimaryContainer: c(onPrimaryContainer, other.onPrimaryContainer),
      positive: c(positive, other.positive),
      danger: c(danger, other.danger),
      dangerContainer: c(dangerContainer, other.dangerContainer),
      onDangerContainer: c(onDangerContainer, other.onDangerContainer),
      hero: c(hero, other.hero),
      heroInk: c(heroInk, other.heroInk),
      heroSecondary: c(heroSecondary, other.heroSecondary),
      heroBar: c(heroBar, other.heroBar),
      heroTrack: c(heroTrack, other.heroTrack),
      tiles: l(tiles, other.tiles),
      tileIcons: l(tileIcons, other.tileIcons),
      chartSeries: l(chartSeries, other.chartSeries),
    );
  }
}

extension AppTokensContext on BuildContext {
  /// The current theme's [AppTokens]. Every [ThemeData] built by `AppTheme`
  /// carries one; outside it (a bare test harness) this falls back to light.
  AppTokens get tokens => Theme.of(this).extension<AppTokens>() ?? AppTokens.light;
}

/// The 4 pt spacing scale (spec §1.6).
abstract final class AppSpace {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s40 = 40;

  static const double gutter = 16;
  static const double cardPad = 20;
  static const double rowGap = 12;

  /// Always larger than any gap inside a section (S5).
  static const double sectionGap = 24;

  /// Bottom padding for every scrollable under a FAB (S11). 96 dp: the FAB
  /// (56 dp, 16 dp off the bottom) plus a 24 dp margin, so the last row's
  /// amount and a chip on it never sit under the button.
  static const double fabInset = 96;
}

/// Corner radii (spec §1.6). Inputs, chips, buttons, the FAB and banners are
/// full pills: use [StadiumBorder].
abstract final class AppRadius {
  static const double card = 24;
  static const double sheet = 28;
  static const double tile = 14;

  static const cardAll = BorderRadius.all(Radius.circular(card));
  static const sheetTop = BorderRadius.vertical(top: Radius.circular(sheet));
  static const tileAll = BorderRadius.all(Radius.circular(tile));

  /// Inputs, chips, buttons, banners, progress bars (spec §1.6: full pill).
  static const pillAll = BorderRadius.all(Radius.circular(999));
}

/// Forest-tinted shadows in light mode; none in dark, where depth is tonal
/// (spec §1.6).
abstract final class AppShadows {
  /// The forest tint shadows are drawn in; also the ColorScheme's shadow.
  static const tint = Color(0xFF1E5B3E);

  /// Cards and the hero.
  static List<BoxShadow> level1(Brightness b) => b == Brightness.dark
      ? const []
      : [BoxShadow(color: tint.withValues(alpha: 0.08), offset: const Offset(0, 4), blurRadius: 16)];

  /// The M2 tab-retap flash: [k] is 0 at rest and 1 at the peak of the pulse.
  static List<BoxShadow> flash(double k) =>
      [BoxShadow(color: tint.withValues(alpha: 0.16 * k), offset: const Offset(0, 2), blurRadius: 6)];

  /// Sheets, menus and the floating CTA. The FAB itself draws Material
  /// elevation (see app_theme.dart), which Flutter cannot give a custom shadow.
  static List<BoxShadow> level2(Brightness b) => b == Brightness.dark
      ? const []
      : [BoxShadow(color: tint.withValues(alpha: 0.12), offset: const Offset(0, 8), blurRadius: 24)];
}
