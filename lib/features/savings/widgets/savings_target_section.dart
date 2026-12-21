import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/dates.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/hero_metric_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../models/savings.dart';
import '../providers/savings_provider.dart';
import 'savings_sheets.dart';

class TargetSection extends ConsumerWidget {
  const TargetSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SkeletonSwitcher(child: ref.watch(savingsOverviewProvider).when(
          loading: () => const SkeletonBlock(height: 160),
          error: (err, _) => InlineError(
            message: err is ApiError ? err.message : "Couldn't load your savings plan",
            onRetry: () => ref.invalidate(savingsOverviewProvider),
          ),
          data: (overview) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The target uses the hero palette (spec §4.1).
              AppCard(
                key: const Key('savings-target'),
                color: context.tokens.hero,
                child: switch (overview.target) {
                  final SavingsTarget target => _TargetHeader(overview: overview, target: target),
                  null => const _NoTargetHeader(),
                },
              ),
              const SizedBox(height: AppSpace.rowGap),
              AppCard(child: _Breakdown(overview: overview)),
            ],
          ),
        ));
  }
}

class _NoTargetHeader extends StatelessWidget {
  const _NoTargetHeader();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Set a monthly target', style: text.titleMedium?.copyWith(color: t.heroInk)),
        const SizedBox(height: AppSpace.s8),
        Text(
          'Tell Piggybank what you need left over each month, rent for example, '
          'and it shows how far you are from it.',
          style: text.bodySmall?.copyWith(color: t.heroSecondary),
        ),
        const SizedBox(height: AppSpace.s12),
        FilledButton(onPressed: () => showTargetSheet(context), child: const Text('Set target')),
      ],
    );
  }
}

class _TargetHeader extends StatelessWidget {
  const _TargetHeader({required this.overview, required this.target});
  final SavingsOverview overview;
  final SavingsTarget target;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final date = target.targetDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(target.displayLabel, style: text.labelSmall?.copyWith(color: t.heroInk))),
            IconButton(
              icon: Icon(Icons.edit_outlined, color: t.heroInk),
              tooltip: 'Edit target',
              onPressed: () => showTargetSheet(context, existing: target),
            ),
          ],
        ),
        Text(
          overview.targetMet ? 'Target met' : 'Gap ${HeroMetricCard.wholeRand(formatZAR(overview.gap))}',
          style: text.headlineMedium?.copyWith(
            color: t.heroInk,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: AppSpace.s12),
        PillBar(
          value: overview.progress,
          color: t.heroBar,
          track: t.heroTrack,
          // Read out as "Progress to Rent, 87%" rather than a bare "87".
          semanticsLabel: 'Progress to ${target.displayLabel}',
          semanticsValue: '${(overview.progress * 100).round()}%',
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          'Target ${formatZAR(target.monthlyAmount)} a month'
          '${date == null ? '' : ' · by ${dayLabel(date)}'}',
          style: text.bodySmall?.copyWith(color: t.heroSecondary),
        ),
      ],
    );
  }
}

/// Income − fixed − everyday = left over, as the server computed it.
class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.overview});
  final SavingsOverview overview;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final negative = overview.leftOver < Decimal.zero;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BreakdownRow(
          label: overview.incomeIsOverride ? 'Income (your figure)' : 'Income',
          value: formatZAR(overview.income),
        ),
        _BreakdownRow(label: 'Fixed costs', value: '−${formatZAR(overview.fixedCosts)}'),
        _BreakdownRow(label: 'Everyday spending', value: '−${formatZAR(overview.everydaySpending)}'),
        Divider(height: AppSpace.s16, color: t.outline.withValues(alpha: 0.3)),
        _BreakdownRow(
          label: 'Left over each month',
          value: formatZAR(overview.leftOver),
          bold: true,
          // Spending more than comes in is the one over-budget case here (J4).
          color: negative ? t.danger : null,
        ),
        if (overview.savingsFound > Decimal.zero)
          _BreakdownRow(
            label: 'Savings found so far',
            value: '${formatZAR(overview.savingsFound)} a month',
            color: t.positive,
          ),
        const SizedBox(height: AppSpace.s8),
        Text(basisNote(overview), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.muted)),
      ],
    );
  }
}

/// How much history the averages stand on, in plain words. With under a
/// month of data the figures are a rough first look, and the user should
/// know that before acting on them.
String basisNote(SavingsOverview overview) {
  if (overview.basis == OverviewBasis.monthToDate) {
    return 'Based on this month so far: a first look until a full month is in.';
  }
  if (overview.monthsOfData == 1) {
    return "Based on last month's transactions. More history gives a steadier number.";
  }
  return 'Averaged over your last ${overview.monthsOfData} months of transactions.';
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({required this.label, required this.value, this.bold = false, this.color});
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = (bold ? text.titleSmall : text.bodyMedium)?.copyWith(color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}
