import 'package:flutter/material.dart';

import '../../../core/format/dates.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/motion/saved_highlight.dart';
import '../../../shared/motion/spring_swipe.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/group_card.dart';
import '../../../shared/widgets/icon_chip.dart';
import '../../../shared/widgets/swipe_background.dart';
import '../models/savings.dart';
import '../screens/policy_screen.dart';
import 'savings_sheets.dart';

IconData kindIcon(RecurringCostKind kind) => switch (kind) {
      RecurringCostKind.subscription => Icons.subscriptions_outlined,
      RecurringCostKind.insurance => Icons.shield_outlined,
      RecurringCostKind.debitOrder => Icons.account_balance_outlined,
      RecurringCostKind.utility => Icons.bolt_outlined,
      RecurringCostKind.other => Icons.autorenew,
    };

/// A detected charge waiting for review. Swipe right or tap Confirm to add
/// it to the plan; swipe left or tap Dismiss and it is never suggested
/// again. Tapping the card opens the sheet to correct it first.
class SuggestionCard extends StatelessWidget {
  const SuggestionCard({required this.cost, required this.onConfirm, required this.onDismiss, super.key});
  final RecurringCost cost;
  final VoidCallback onConfirm;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final seen = cost.lastSeenOn;
    // Follows the finger, ticks once past the threshold and springs back if
    // let go short of it (M19, as Review's M18).
    return SpringSwipe(
      key: ValueKey('dismiss-${cost.id}'),
      background: SwipeBackground(
        color: t.primaryContainer,
        foreground: t.onPrimaryContainer,
        icon: Icons.check,
        label: 'Confirm',
        alignment: Alignment.centerLeft,
        bottomMargin: AppSpace.rowGap,
      ),
      secondaryBackground: SwipeBackground(
        color: t.sunk,
        foreground: t.muted,
        icon: Icons.close,
        label: 'Dismiss',
        alignment: Alignment.centerRight,
        bottomMargin: AppSpace.rowGap,
      ),
      onSwiped: (direction) => direction == DismissDirection.startToEnd ? onConfirm() : onDismiss(),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.rowGap),
        child: AppCard(
          onTap: () => showRecurringCostSheet(context, existing: cost),
          padding: const EdgeInsets.fromLTRB(AppSpace.cardPad, AppSpace.s16, AppSpace.s12, AppSpace.s8),
          child: Column(
            children: [
              Row(
                children: [
                  IconChip(icon: kindIcon(cost.kind), size: 40),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cost.name, style: text.titleSmall, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(
                          [
                            cost.kind.label,
                            if (seen != null) 'last charged ${dayLabel(seen, withYear: false)}',
                          ].join(' · '),
                          style: text.bodySmall?.copyWith(color: t.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Text(
                    formatZAR(cost.monthlyAmount),
                    style: text.titleSmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: onDismiss, child: const Text('Dismiss')),
                  const SizedBox(width: AppSpace.s8),
                  FilledButton.tonal(onPressed: onConfirm, child: const Text('Confirm')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CostRow extends StatelessWidget {
  const CostRow({required this.cost, super.key});
  final RecurringCost cost;

  String get _subtitle {
    final parts = <String>[cost.kind.label];
    if (cost.decision == RecurringCostDecision.cut && cost.savedAmount != null) {
      parts.add('Cut, saves ${formatZAR(cost.savedAmount)}');
    } else if (cost.decision != RecurringCostDecision.undecided) {
      parts.add(cost.decision.label);
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final isCut = cost.decision == RecurringCostDecision.cut;
    final seen = cost.lastSeenOn;
    // Insurance costs carry policy details and the policy check (item 6).
    final isInsurance = cost.kind == RecurringCostKind.insurance;
    final row = Row(
      children: [
        // Red only for money still leaving after a cut (J4); a cut
        // candidate is a decision, not an alarm.
        IconChip(icon: kindIcon(cost.kind), size: 40, danger: cost.stillCharged),
        const SizedBox(width: AppSpace.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(cost.name, style: text.titleSmall, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(_subtitle, style: text.bodySmall?.copyWith(color: isCut ? t.positive : t.muted)),
              if (cost.stillCharged) ...[
                const SizedBox(height: AppSpace.s4),
                _Pill(
                  label: seen == null ? 'Still charged' : 'Still charged · ${dayLabel(seen, withYear: false)}',
                  color: t.onDangerContainer,
                  background: t.dangerContainer,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        Text(
          formatZAR(cost.monthlyAmount),
          style: text.titleSmall?.copyWith(
            decoration: isCut ? TextDecoration.lineThrough : null,
            color: isCut ? t.muted : t.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    return SavedHighlight(
      id: cost.id,
      child: InkWell(
        key: Key('cost-${cost.id}'),
        onTap: () => showRecurringCostSheet(context, existing: cost),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: GroupRow.minHeight),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.cardPad,
              AppSpace.s12,
              AppSpace.s12,
              isInsurance ? AppSpace.s4 : AppSpace.s12,
            ),
            child: isInsurance
                ? Column(
                    children: [
                      row,
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          key: Key('policy-${cost.id}'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => PolicyScreen(cost: cost)),
                          ),
                          icon: Icon(cost.policyId == null ? Icons.add : Icons.fact_check_outlined, size: 18),
                          label: Text(cost.policyId == null ? 'Add policy details' : 'Policy check'),
                        ),
                      ),
                    ],
                  )
                : row,
          ),
        ),
      ),
    );
  }
}

/// A small status pill, styled like the shared `StatusBadge`.
class _Pill extends StatelessWidget {
  const _Pill({required this.label, this.color, this.background});
  final String label;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: AppRadius.pillAll),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, letterSpacing: 0)),
    );
  }
}
