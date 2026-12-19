import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/dates.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/state_views.dart';
import '../models/policy.dart';
import '../providers/savings_provider.dart';
import 'policy_ask_penny.dart';

// ---------------------------------------------------------------------------
// The check
// ---------------------------------------------------------------------------

enum FactTone { neutral, attention }

/// One line of the policy check: a short label, the figure, and one
/// sentence on what it means.
class PolicyFact {
  const PolicyFact({required this.label, required this.value, required this.note, this.tone = FactTone.neutral});
  final String label;
  final String value;
  final String note;
  final FactTone tone;
}

/// "4.2" → "4,2%", in the same South African style as `formatZAR`.
String _pct(Decimal value) => '${value.toString().replaceAll('.', ',')}%';

String _valuedOn(DateTime? date) => date == null ? '' : ' (valued ${dayLabel(date)})';

/// The facts the check could work out, in reading order. A fact the server
/// returned as null is left out, never shown as zero.
List<PolicyFact> policyFacts(PolicyCheck check) {
  final facts = <PolicyFact>[
    PolicyFact(
      label: 'Premium per year',
      value: formatZAR(check.premiumPerYear),
      note: '${formatZAR(check.monthlyPremium)} a month, times 12.',
    ),
  ];

  final pctOfCover = check.premiumPctOfCover;
  if (pctOfCover != null) {
    facts.add(PolicyFact(
      label: 'Share of what it covers',
      value: _pct(pctOfCover),
      note: 'Each year the premium comes to this share of the ${formatZAR(check.coverValue)} the policy covers.',
    ));
  }

  final position = check.coverPosition;
  final diff = check.coverVsAsset;
  if (position != null && diff != null && check.assetValue != null) {
    final cover = formatZAR(check.coverValue);
    final worth = '${formatZAR(check.assetValue)}${_valuedOn(check.assetValuedOn)}';
    final value = switch (position) {
      CoverPosition.inLine => 'In line',
      CoverPosition.overInsured => '${formatZAR(diff.abs())} more',
      CoverPosition.underInsured => '${formatZAR(diff.abs())} less',
    };
    if (check.policyType == PolicyType.building) {
      // A property's value includes the land; building cover is meant to
      // pay for rebuilding. A gap is a fact to know, not a red flag.
      facts.add(PolicyFact(
        label: 'Cover against property value',
        value: value,
        note: 'Insured for $cover; your Assets list values the property at $worth. '
            'Building cover is meant to pay the cost to rebuild, which can differ from what it would sell for.',
      ));
    } else {
      facts.add(PolicyFact(
        label: 'Cover against car value',
        value: value,
        tone: position == CoverPosition.inLine ? FactTone.neutral : FactTone.attention,
        note: switch (position) {
          CoverPosition.inLine => 'Insured for $cover; your Assets list values the car at $worth. Within 10%.',
          CoverPosition.overInsured => 'Insured for $cover, but your Assets list values the car at $worth. '
              'A claim usually pays what the car is worth at the time, so see how your policy settles claims.',
          CoverPosition.underInsured => 'Insured for $cover, but your Assets list values the car at $worth. '
              'A claim could pay out less than the car is worth.',
        },
      ));
    }
  }

  final increase = check.premiumIncreasePct;
  final yearAgo = check.premiumYearAgo;
  if (increase != null && yearAgo != null) {
    final on = check.premiumYearAgoOn;
    facts.add(PolicyFact(
      label: 'Change in a year',
      value: increase > Decimal.zero
          ? 'Up ${_pct(increase)}'
          : (increase < Decimal.zero ? 'Down ${_pct(increase.abs())}' : 'No change'),
      tone: increase > Decimal.zero ? FactTone.attention : FactTone.neutral,
      note: 'Your bank was charged ${formatZAR(yearAgo)}${on == null ? '' : ' on ${dayLabel(on)}'}, '
          'and ${formatZAR(check.premiumNow)} on the latest charge.',
    ));
  }

  final ofIncome = check.premiumPctOfIncome;
  if (ofIncome != null) {
    facts.add(PolicyFact(
      label: 'Share of your income',
      value: _pct(ofIncome),
      note: 'The ${formatZAR(check.monthlyPremium)} premium out of ${formatZAR(check.income)} a month.',
    ));
  }
  return facts;
}

/// What would fill in the facts the check had to leave out.
List<String> missingFactHints(PolicyCheck check) {
  final type = check.policyType;
  return [
    if (type.assetType != null && check.coverPosition == null)
      if (type == PolicyType.car && check.coverValue == null)
        "Add the car's insured value to compare it with what the car is worth."
      else if (check.assetValue == null && type == PolicyType.car)
        'Link the car from your Assets list to compare the cover with what it is worth.'
      else if (check.assetValue == null)
        'Link the property from your Assets list to compare the cover with its value.',
    if (check.premiumIncreasePct == null)
      'The change in a year shows once Piggybank has matched a year of bank charges to this premium.',
    if (check.premiumPctOfIncome == null) 'The share of your income shows once Piggybank knows your income.',
  ];
}

class PolicyCheckCard extends ConsumerWidget {
  const PolicyCheckCard({required this.policyId, super.key});
  final String policyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semantic = Theme.of(context).extension<AppSemanticColors>();
    return SkeletonSwitcher(child: ref.watch(policyCheckProvider(policyId)).when(
          loading: () => const SkeletonBlock(height: 120),
          error: (err, _) => InlineError(
            message: err is ApiError ? err.message : "Couldn't run the policy check",
            onRetry: () => ref.invalidate(policyCheckProvider(policyId)),
          ),
          data: (check) {
            final hints = missingFactHints(check);
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Policy check', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    for (final fact in policyFacts(check)) _FactRow(fact: fact),
                    if (hints.isNotEmpty) ...[
                      const Divider(height: 16),
                      for (final hint in hints)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline, size: 16, color: semantic?.textMuted),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(hint, style: captionStyle(context, color: semantic?.textMuted)),
                              ),
                            ],
                          ),
                        ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'Facts from your own figures, not advice. What to do about them is your call.',
                      style: captionStyle(context, color: semantic?.textMuted)?.copyWith(fontStyle: FontStyle.italic),
                    ),
                    const Divider(height: 32),
                    PolicyAskPenny(policyId: policyId),
                  ],
                ),
              ),
            );
          },
        ));
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({required this.fact});
  final PolicyFact fact;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).extension<AppSemanticColors>();
    final attention = fact.tone == FactTone.attention;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(fact.label, style: Theme.of(context).textTheme.titleSmall)),
              const SizedBox(width: 8),
              Text(
                fact.value,
                style: TextStyle(fontWeight: FontWeight.w600, color: attention ? semantic?.danger : null),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(fact.note, style: captionStyle(context, color: semantic?.textMuted)),
        ],
      ),
    );
  }
}
