import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/format/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../features/portfolios/asset_class_style.dart';
import '../../features/portfolios/models/holding.dart';
import '../../features/portfolios/models/investment_overview.dart';
import '../motion/chart_reveal.dart';

/// Horizontal stacked-bar allocation-by-asset-class view with a compact
/// legend beneath it — Portfolio Detail's denser variant per DESIGN.md §9
/// ("a simple allocation block (horizontal stacked bar, not a donut, for
/// mobile-width legibility)"). See `AllocationDonut` for the Invest
/// tab-root's donut variant instead. Renders nothing if [items] is empty —
/// per DESIGN.md §9, no empty-state placeholder is needed here.
class AllocationBar extends StatelessWidget {
  const AllocationBar({required this.items, super.key});
  final List<AllocationItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final t = context.tokens;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The 8 dp pill bar (spec §3) on a sunk track, drawn in left to
        // right (M24).
        ClipRRect(
          borderRadius: AppRadius.pillAll,
          child: Container(
            height: 8,
            color: t.sunk,
            child: ChartReveal(
              child: Row(
                children: [
                  for (final item in items)
                    Expanded(
                      flex: (item.percent.toDouble() * 100).round().clamp(1, 100000),
                      child: Container(color: assetClassColor(t, item.assetClass)),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            for (final item in items)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: assetClassColor(t, item.assetClass), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${assetClassLabels[item.assetClass]} · ${_formatPercent(item.percent)}',
                    style: captionStyle(context, color: t.muted, weight: FontWeight.w600),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

String _formatPercent(Decimal pct) {
  final n = pct.toDouble();
  return formatPercent(n, decimals: n == n.roundToDouble() ? 0 : 1);
}
