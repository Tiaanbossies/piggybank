import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/state_views.dart';
import '../models/savings.dart';
import '../providers/savings_provider.dart';
import '../widgets/policy_check.dart';
import '../widgets/policy_form.dart';

export '../widgets/policy_ask_penny.dart';
export '../widgets/policy_check.dart';
export '../widgets/policy_form.dart';

/// One insurance cost's policy details and the facts-only check on them
/// (cost-cutting plan, item 6). Opens from the policy button on an
/// insurance cost in the Savings plan.
///
/// The check never says a premium is too high. It lays out what the
/// premium is against what it covers, against the asset's value, against a
/// year ago and against income, each in plain words, and the user decides
/// (FAIS: information, not advice).
class PolicyScreen extends ConsumerStatefulWidget {
  const PolicyScreen({required this.cost, super.key});
  final RecurringCost cost;

  @override
  ConsumerState<PolicyScreen> createState() => _PolicyScreenState();
}

class _PolicyScreenState extends ConsumerState<PolicyScreen> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// After a save the check card appears (or changes) at the top, while the
  /// user is at the Save button at the bottom.
  void _showCheck() {
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: AppMotion.pageTransition, curve: AppMotion.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cost = widget.cost;
    return Scaffold(
      appBar: AppBar(title: Text(cost.name, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        child: SkeletonSwitcher(child: ref.watch(policyProvider(cost.id)).when(
              loading: () => const SkeletonPage(rows: 4),
              error: (err, _) => Center(
                child: InlineError(
                  message: err is ApiError ? err.message : "Couldn't load the policy details",
                  onRetry: () => ref.invalidate(policyProvider(cost.id)),
                ),
              ),
              data: (policy) => ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  if (policy != null) ...[
                    PolicyCheckCard(policyId: policy.id),
                    const SizedBox(height: 24),
                    Text('Policy details', style: Theme.of(context).textTheme.titleMedium),
                  ] else
                    _Intro(premium: cost.monthlyAmount),
                  const SizedBox(height: 8),
                  PolicyDetailsForm(
                    // A fresh form after the first save, so its fields start
                    // from what the server stored.
                    key: ValueKey(policy?.id ?? 'new'),
                    costId: cost.id,
                    existing: policy,
                    onSaved: _showCheck,
                  ),
                ],
              ),
            )),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.premium});
  final Decimal premium;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).extension<AppSemanticColors>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Add the policy details', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Tell Piggybank what this ${formatZAR(premium)} a month covers, and it lays out the facts: '
          'what you pay a year, how that compares with what it covers, and how much it went up. '
          "Leave out policy and ID numbers; they aren't needed.",
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: semantic?.textMuted),
        ),
      ],
    );
  }
}
