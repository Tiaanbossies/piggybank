import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/deferred_delete.dart';
import '../../../shared/widgets/group_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../models/savings.dart';
import '../providers/savings_provider.dart';
import 'recurring_cost_tiles.dart';

/// What a "Find costs" run tells the user. A run that finds nothing says
/// why it might have, since thin bank history is the usual cause.
String detectMessage(DetectResult result) {
  if (result.suggested > 0) {
    return result.suggested == 1
        ? 'Found 1 new recurring cost to review.'
        : 'Found ${result.suggested} new recurring costs to review.';
  }
  if (result.linked > 0) {
    return result.linked == 1
        ? 'Matched 1 of your costs to its bank charges.'
        : 'Matched ${result.linked} of your costs to their bank charges.';
  }
  return 'Nothing new found. Finding costs needs at least two months of bank history.';
}

/// The recurring-costs list (cost-cutting plan, item 4). Detected
/// suggestions sit on top for a one-tap Confirm or Dismiss, the same as
/// pending review: the change waits behind an Undo snackbar and is only
/// sent once it closes. Below them, the confirmed costs in the server's
/// order — cut candidates first, then by amount.
class CostsSection extends ConsumerStatefulWidget {
  const CostsSection({super.key});

  @override
  ConsumerState<CostsSection> createState() => _CostsSectionState();
}

class _CostsSectionState extends ConsumerState<CostsSection> {
  /// Suggestions hidden while their Undo window is open or their request
  /// is in flight. Only suggestion rows are filtered by it: a confirmed
  /// cost comes back from the refetch as confirmed and shows in the main
  /// list, and a dismissed one doesn't come back at all.
  final Set<String> _settling = {};
  bool _detecting = false;

  Future<void> _settle(RecurringCost cost, RecurringCostStatus status) async {
    // Captured up front: the snackbar outlives this screen if the user backs
    // out during the Undo window, and the change must still be sent then.
    final api = ref.read(savingsApiProvider);
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final verb = status == RecurringCostStatus.confirmed ? 'Confirmed' : 'Dismissed';

    setState(() => _settling.add(cost.id));
    messenger.hideCurrentSnackBar();
    final reason = await messenger
        .showSnackBar(SnackBar(
          content: Text('$verb · ${cost.name}'),
          duration: const Duration(seconds: 4),
          // Without this an action snackbar persists (Flutter 3.29+) and the
          // last item reviewed would never be sent.
          persist: false,
          action: SnackBarAction(label: 'Undo', onPressed: () {}),
        ))
        .closed;

    if (reason == SnackBarClosedReason.action) {
      if (mounted) setState(() => _settling.remove(cost.id));
      return;
    }

    try {
      await api.updateRecurring(cost.id, status: status);
    } on ApiError catch (e) {
      if (mounted) setState(() => _settling.remove(cost.id));
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    // Confirming adds to fixed costs, so the overview moves too.
    container.invalidate(savingsOverviewProvider);
    container.invalidate(recurringCostsProvider);
  }

  Future<void> _detect() async {
    final api = ref.read(savingsApiProvider);
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _detecting = true);
    try {
      final result = await api.detectRecurring();
      container.invalidate(savingsOverviewProvider);
      container.invalidate(recurringCostsProvider);
      messenger.showSnackBar(SnackBar(content: Text(detectMessage(result))));
    } on ApiError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Recurring costs', style: Theme.of(context).textTheme.titleMedium)),
            TextButton.icon(
              key: const Key('find-costs'),
              onPressed: _detecting ? null : _detect,
              icon: _detecting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.manage_search),
              label: const Text('Find costs'),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        SkeletonSwitcher(child: ref.watch(recurringCostsProvider).when(
              loading: () => const SkeletonRows(count: 3),
              error: (err, _) => InlineError(
                message: err is ApiError ? err.message : "Couldn't load your recurring costs",
                onRetry: () => ref.invalidate(recurringCostsProvider),
              ),
              data: (all) {
                final suggestions = all.where((c) => c.isSuggestion && !_settling.contains(c.id)).toList();
                final hidden = ref.watch(pendingDeletesProvider);
                // Deleted costs stay while they slide out (M15).
                final costs = all.where((c) => !c.isSuggestion).toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (suggestions.isNotEmpty) ...[
                      _SuggestionsHeader(count: suggestions.length),
                      for (final cost in suggestions)
                        SuggestionCard(
                          key: ValueKey(cost.id),
                          cost: cost,
                          onConfirm: () => _settle(cost, RecurringCostStatus.confirmed),
                          onDismiss: () => _settle(cost, RecurringCostStatus.dismissed),
                        ),
                      if (costs.isNotEmpty) const SizedBox(height: AppSpace.s16),
                    ],
                    if (all.where((c) => !c.isSuggestion).every((c) => hidden.contains(c.id)) && suggestions.isEmpty)
                      const EmptyState(
                        icon: Icons.autorenew,
                        title: 'No recurring costs yet.',
                        mascot: true,
                        hint: 'Tap "Find costs" to spot them in your bank history, '
                            'or add subscriptions, debit orders and premiums with "Add cost".',
                        topPadding: 16,
                      )
                    else
                      // One group card for the confirmed costs (spec §4.1).
                      GroupCard(
                        key: const Key('recurring-costs'),
                        children: [for (final cost in costs) DeleteExit(id: cost.id, child: CostRow(cost: cost))],
                      ),
                  ],
                );
              },
            )),
      ],
    );
  }
}

class _SuggestionsHeader extends StatelessWidget {
  const _SuggestionsHeader({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            count == 1 ? 'Found 1 recurring cost' : 'Found $count recurring costs',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 2),
          Text(
            'These charged you every month. Confirm the real ones, dismiss the rest.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.muted),
          ),
        ],
      ),
    );
  }
}
