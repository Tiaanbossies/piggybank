import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/money.dart';
import '../../../core/format/pay_period.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/deferred_delete.dart';
import '../../../shared/widgets/group_card.dart';
import '../../../shared/widgets/progress_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../../summaries/providers/summaries_provider.dart';
import '../../transactions/models/transaction.dart';
import '../../transactions/providers/transactions_provider.dart';
import '../../transactions/widgets/plain_transaction_row.dart';
import '../models/budget.dart';
import '../providers/budgets_provider.dart';

/// This pay period's expenses in one top-level budget and its sub-budgets,
/// newest first. The "Total" budget (no category) takes every expense.
// shortcut: one page of 200 per category, page it if a month ever holds more.
final envelopeTransactionsProvider =
    FutureProvider.autoDispose.family<List<Transaction>, String>((ref, budgetId) async {
  // The edit sheet invalidates this on every save, so the list follows.
  ref.watch(recentTransactionsProvider.select((recent) => recent.valueOrNull));
  final api = ref.watch(transactionsApiProvider);
  // The budget's own label, as currentMonthBudgetProgressProvider asks for it:
  // the period containing today can be the next one if a boundary moved.
  final period = ref.watch(payPeriodForLabelProvider(labelForDate(clock.now(), ref.watch(salaryDayProvider))));
  final budgets = await ref.watch(currentMonthBudgetProgressProvider.future);
  final budget = budgets.where((b) => b.id == budgetId).firstOrNull;
  if (budget == null) return const [];
  final categories = budget.category == null
      ? <String?>[null]
      : <String?>{budget.category, ...budget.children.map((c) => c.category).nonNulls}.toList();
  final pages = await Future.wait([
    for (final category in categories)
      api.list(
        transactionType: TransactionType.expense,
        category: category,
        dateFrom: period.start,
        dateTo: period.end,
        limit: 200,
      ),
  ]);
  // Match what the budget counts: the server's category filter is a substring
  // match ("Car" finds "Healthcare"), and transfers aren't spending.
  return [
    for (final (i, page) in pages.indexed)
      ...page.items.where(
          (tx) => tx.transferPairId == null && (categories[i] == null || tx.category == categories[i])),
  ]
    ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
});

/// One envelope (DEC-008): its progress, then what was spent from it.
class EnvelopeScreen extends ConsumerWidget {
  const EnvelopeScreen({required this.budgetId, super.key});

  final String budgetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final BudgetProgress? budget = ref
        .watch(currentMonthBudgetProgressProvider)
        .valueOrNull
        ?.where((b) => b.id == budgetId)
        .firstOrNull;
    final spent = ref.watch(envelopeTransactionsProvider(budgetId));
    final hidden = ref.watch(pendingDeletesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(budget == null ? 'Envelope' : budget.category ?? 'Total')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s8, AppSpace.gutter, AppSpace.s24),
          children: [
            if (budget != null)
              ProgressCard(
                title: budget.category ?? 'Total budget',
                pct: budget.pctUsed / 100,
                overBudget: budget.overBudget,
                footnote: budget.overBudget
                    ? 'Over by ${formatZAR(budget.remaining.abs())}'
                    : '${formatZAR(budget.spent)} / ${formatZAR(budget.budgetAmount)}',
              ),
            spent.when(
              skipLoadingOnReload: true,
              loading: () => const SkeletonRows(count: 4),
              error: (err, _) => InlineError(
                message: err is ApiError ? err.message : 'Failed to load transactions',
                onRetry: () => ref
                  ..invalidate(currentMonthBudgetProgressProvider)
                  ..invalidate(envelopeTransactionsProvider(budgetId)),
              ),
              data: (items) => items.every((tx) => hidden.contains(tx.id))
                  ? const EmptyState(icon: Icons.receipt_long_outlined, title: 'Nothing logged here yet.')
                  : GroupCard(
                      // A deleted row slides out, and grows back on Undo.
                      children: [
                        for (final tx in items)
                          DeleteExit(key: ValueKey(tx.id), id: tx.id, child: PlainTransactionRow(tx)),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
