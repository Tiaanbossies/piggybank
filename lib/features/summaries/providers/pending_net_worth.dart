import 'package:decimal/decimal.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/deferred_delete.dart';
import '../models/summaries.dart';
import 'summaries_provider.dart';

/// [stale] is null until the delete is sent; then it's the summary fetched
/// before that, the only one still counting the row.
typedef _PendingAmount = ({Decimal assets, Decimal liabilities, NetWorthSummary? stale});

final _pendingAmountsProvider = StateProvider<Map<String, _PendingAmount>>((ref) => const {});

/// [deferDelete] for an asset or a liability, whose value also leaves the
/// server-computed net worth figures while Undo is open (see
/// [withoutPendingDeletes]).
Future<void> deferNetWorthDelete(
  BuildContext context, {
  required String id,
  required String name,
  required Future<void> Function(ProviderContainer container) commit,
  Decimal? asset,
  Decimal? liability,
}) {
  final amounts = ProviderScope.containerOf(context).read(_pendingAmountsProvider.notifier);
  final _PendingAmount amount = (assets: asset ?? Decimal.zero, liabilities: liability ?? Decimal.zero, stale: null);
  amounts.state = {...amounts.state, id: amount};
  return deferDelete(
    context,
    id: id,
    message: '$name deleted',
    commit: (c) async {
      await commit(c);
      final shown = c.exists(netWorthProvider) ? c.read(netWorthProvider).valueOrNull : null;
      final next = {...amounts.state}..remove(id);
      if (shown != null) next[id] = (assets: amount.assets, liabilities: amount.liabilities, stale: shown);
      amounts.state = next;
      c
        ..invalidate(netWorthProvider)
        ..invalidate(netWorthHistoryProvider);
    },
  );
}

/// [summary] less every asset and liability whose delete can still be undone
/// or is not in the server's figures yet. Undo, or a failed delete, puts the
/// value back by taking the id out of [pendingDeletesProvider].
NetWorthSummary withoutPendingDeletes(WidgetRef ref, NetWorthSummary summary) {
  final hidden = ref.watch(pendingDeletesProvider);
  var assets = Decimal.zero;
  var liabilities = Decimal.zero;
  ref.watch(_pendingAmountsProvider).forEach((id, amount) {
    if (!hidden.contains(id) || (amount.stale != null && !identical(amount.stale, summary))) return;
    assets += amount.assets;
    liabilities += amount.liabilities;
  });
  return NetWorthSummary(
    totalAssets: summary.totalAssets - assets,
    liabilitiesTotal: summary.liabilitiesTotal - liabilities,
    netWorth: summary.netWorth - assets + liabilities,
  );
}
