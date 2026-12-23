import 'package:flutter/material.dart';

import '../../core/format/money.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_tokens.dart';
import '../motion/count_up_text.dart';
import 'app_card.dart';

/// A hero figure never wraps: it shrinks to fit, and its own text scale stops
/// at 1.4, since it is already the largest thing on screen.
class HeroFigure extends StatelessWidget {
  const HeroFigure({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: child),
      );
}

/// The light hero panel (visual spec §1.1, §3): one per screen, at the top,
/// for the screen's main figure. Light mode is the pale `hero` green with
/// dark ink; dark mode is the tonal deep green, never the brightest thing on
/// screen. Never repeated as a pattern for lesser numbers.
///
/// An `overline` label, a `display` figure in whole rand (the hero shows no
/// cents unless [showCents] is set), an optional 8 dp pill bar and a
/// `bodySmall` line. With [onTap] the whole card is the button.
class HeroMetricCard extends StatelessWidget {
  const HeroMetricCard({
    required this.label,
    required this.value,
    this.amount,
    this.deltaText,
    this.progress,
    this.onTap,
    this.showCents = false,
    this.tierLabel,
    this.singleLineDelta = false,
    super.key,
  });

  /// Draws [deltaText] as one fixed-height, ellipsised line (DEC-023's
  /// second-line slot). Other callers keep their wrapping line.
  final bool singleLineDelta;

  final String label;
  final String value;

  /// DEC-016's non-colour tier word ("On track", "Near the line", "Over"),
  /// drawn in a fixed-height slot above the figure so the number never moves
  /// when the tier changes. It is announced as the tier changes.
  final String? tierLabel;

  /// Keeps the cents in [value], as Net worth shows them, instead of
  /// rounding to whole rand.
  final bool showCents;

  /// [value] as a number. When given, a change counts to the new figure
  /// (M21) instead of snapping.
  final double? amount;

  /// The line under the figure.
  final String? deltaText;

  /// 0–1 for the pill bar (clamped); no bar when null.
  final double? progress;
  final VoidCallback? onTap;

  /// "R 4 210,60" → "R 4 211": the hero reads at a glance, cents add noise.
  /// Rounds to the nearest rand; text that isn't a formatted amount ("—")
  /// passes through.
  static String wholeRand(String formatted) {
    final match = RegExp('^(\u2212?)R\\s*([\\d\\s]+),(\\d{2})\$').firstMatch(formatted.trim());
    if (match == null) return formatted;
    final rand = double.parse('${match[2]!.replaceAll(RegExp(r'\s'), '')}.${match[3]}');
    final whole = formatZAR((match[1]!.isEmpty ? rand : -rand).roundToDouble());
    return whole.replaceFirst(RegExp(r',00$'), '');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    // Tabular figures (DEC-019): the figure keeps its digit widths as it counts.
    final valueStyle = text.displaySmall?.copyWith(
      color: t.heroInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final shown = showCents ? value : wholeRand(value);
    return AppCard(
      color: t.hero,
      onTap: onTap,
      semanticLabel: onTap == null ? null : '$label, $shown',
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.labelSmall?.copyWith(color: t.heroInk)),
            if (tierLabel != null) ...[
              const SizedBox(height: AppSpace.s4),
              // Fixed height: the figure below never moves when the tier changes.
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(20),
                child: Semantics(
                  liveRegion: true,
                  child: Text(tierLabel!, style: text.labelMedium?.copyWith(color: t.heroInk)),
                ),
              ),
            ],
            const SizedBox(height: AppSpace.s8),
            HeroFigure(
              child: amount == null
                  ? Text(shown, style: valueStyle)
                  : CountUpText(
                      text: shown,
                      amount: amount!,
                      style: valueStyle,
                      format: (v) => showCents ? formatZAR(v) : wholeRand(formatZAR(v)),
                    ),
            ),
            if (progress != null) ...[
              const SizedBox(height: AppSpace.s12),
              PillBar(value: progress!, color: t.heroBar, track: t.heroTrack),
            ],
            if (deltaText != null) ...[
              const SizedBox(height: AppSpace.s8),
              if (singleLineDelta)
                // DEC-023: one fixed-height, ellipsised line, so the second line never reflows.
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(context.largeText ? 40 : 20),
                  child: Text(
                    deltaText!,
                    maxLines: context.largeText ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: t.heroSecondary),
                  ),
                )
              else
                Text(deltaText!, style: text.bodySmall?.copyWith(color: t.heroSecondary)),
            ],
          ],
        ),
      ),
    );
  }
}

/// The 8 dp pill progress bar (visual spec §3, M23): the fill animates to
/// its new value over 400 ms ease-out, instantly under reduced motion.
/// [onReached] fires once the fill lands on 100 % (a goal's pulse hook).
class PillBar extends StatefulWidget {
  const PillBar({
    required this.value,
    required this.color,
    required this.track,
    this.onReached,
    this.semanticsLabel,
    this.semanticsValue,
    super.key,
  });

  /// 0–1+; clamped for drawing.
  final double value;
  final Color color;
  final Color track;
  final VoidCallback? onReached;

  /// What the bar measures, read to a screen reader ("Progress to Rent").
  final String? semanticsLabel;
  final String? semanticsValue;

  static const height = 8.0;

  @override
  State<PillBar> createState() => _PillBarState();
}

class _PillBarState extends State<PillBar> {
  late double _from = widget.value;

  @override
  void didUpdateWidget(PillBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _from = oldWidget.value;
  }

  void _landed() {
    _from = widget.value;
    if (widget.value >= 1) widget.onReached?.call();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: AppRadius.pillAll,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: _from, end: widget.value),
        duration: context.reducedMotion ? Duration.zero : AppMotion.valueTransition,
        curve: AppMotion.easeOut,
        onEnd: _landed,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v.clamp(0.0, 1.0),
          minHeight: PillBar.height,
          color: widget.color,
          backgroundColor: widget.track,
          borderRadius: AppRadius.pillAll,
          semanticsLabel: widget.semanticsLabel,
          semanticsValue: widget.semanticsValue,
        ),
      ),
    );
  }
}
