import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/observability/home_usage_counters.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/motion/saved_highlight.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/deferred_delete.dart';
import '../../../shared/widgets/state_views.dart';
import '../../accounts/models/account.dart';
import '../../accounts/providers/accounts_provider.dart';
import '../../budgets/providers/budgets_provider.dart';
import '../../categories/models/user_category.dart';
import '../../categories/providers/categories_provider.dart';
import '../../categories/widgets/category_field.dart';
import '../../summaries/providers/summaries_provider.dart';
import '../models/transaction.dart';
import '../providers/quick_add_providers.dart';
import '../providers/transactions_provider.dart';

/// Opens the add/edit sheet — from the Transactions list (its FAB, or a
/// row) and from Home's Add button, which is why it lives outside either
/// screen (UX plan item 2).
/// [haptic] is false only where Home's DEC-024 rules say so (its edits, and the
/// silent control arm); the save buzz is otherwise unchanged.
Future<void> showTransactionSheet(BuildContext context, {Transaction? existing, bool haptic = true}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => TransactionSheet(existing: existing, haptic: haptic),
  );
}

/// How many most-used categories show as one-tap chips; the rest stay in
/// the dropdown underneath.
const _chipCount = 6;

class TransactionSheet extends ConsumerStatefulWidget {
  const TransactionSheet({this.existing, this.haptic = true, super.key});
  final Transaction? existing;

  /// Whether a persisted save buzzes (see [showTransactionSheet]).
  final bool haptic;

  @override
  ConsumerState<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends ConsumerState<TransactionSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _merchantController;
  late final TextEditingController _notesController;
  late String _category;
  late TransactionType _type;
  late DateTime _date;
  String? _accountId;
  bool _submitting = false;
  String? _error;

  bool get _isAdding => widget.existing == null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _category = existing?.category ?? '';
    _amountController = TextEditingController(text: existing != null ? existing.amount.toString() : '');
    _merchantController = TextEditingController(text: existing?.merchantName ?? '');
    _notesController = TextEditingController(text: existing?.notes ?? '');
    _type = existing?.transactionType ?? TransactionType.expense;
    _date = existing?.transactionDate ?? clock.now();
    _accountId = existing != null ? existing.accountId : ref.read(lastUsedAccountProvider);
  }

  /// Whether anything has been typed or picked since the sheet opened, so
  /// closing it asks first rather than silently dropping the entry.
  bool get _dirty {
    final existing = widget.existing;
    return _amountController.text.trim() != (existing != null ? existing.amount.toString() : '') ||
        _merchantController.text.trim() != (existing?.merchantName ?? '') ||
        _notesController.text.trim() != (existing?.notes ?? '') ||
        _category != (existing?.category ?? '') ||
        _type != (existing?.transactionType ?? TransactionType.expense);
  }

  /// The X and the system back (QA C11: swipe-down alone wasn't an
  /// obvious way out). Clean sheets close at once; a started entry asks.
  Future<void> _close() async {
    if (_dirty) {
      final discard = await confirmDestroy(
        context,
        title: _isAdding ? 'Discard this transaction?' : 'Discard your changes?',
        message: "What you've entered won't be saved.",
        confirmLabel: 'Discard',
      );
      if (!discard) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  /// A remembered or stored account can since have been deactivated; the
  /// dropdown asserts on a value missing from its items, and the backend
  /// rejects it — so it falls back to "No account" rather than either.
  String? _validAccountId(List<Account>? accounts) {
    if (accounts == null || _accountId == null) return null;
    return accounts.any((a) => a.id == _accountId && a.isActive) ? _accountId : null;
  }

  Future<void> _submit() async {
    final amount = _amountController.text.trim();
    if (amount.isEmpty) {
      setState(() => _error = 'Enter an amount.');
      return;
    }
    if (_category.trim().isEmpty) {
      setState(() => _error = 'Pick a category.');
      return;
    }
    final accountId = _validAccountId(ref.read(accountsProvider).valueOrNull);
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final api = ref.read(transactionsApiProvider);
      final merchant = _merchantController.text.trim();
      final notes = _notesController.text.trim();
      if (_isAdding) {
        final created = await api.create(
          accountId: accountId,
          transactionType: _type,
          category: _category.trim(),
          amount: amount,
          transactionDate: _date,
          merchantName: merchant.isEmpty ? null : merchant,
          notes: notes.isEmpty ? null : notes,
        );
        markSaved(ref, created.id, haptic: widget.haptic);
        // DEC-027: counted only after the server acknowledged the create.
        ref.read(homeUsageCountersProvider).logSaved();
        await ref.read(lastUsedAccountProvider.notifier).remember(accountId);
      } else {
        await api.update(
          widget.existing!.id,
          accountId: accountId,
          transactionType: _type,
          category: _category.trim(),
          amount: amount,
          transactionDate: _date,
          merchantName: merchant.isEmpty ? null : merchant,
          notes: notes.isEmpty ? null : notes,
        );
        markSaved(ref, widget.existing!.id, haptic: widget.haptic);
      }
      _refreshAfterWrite();
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Undo instead of a confirm (spec §5): the row hides, the sheet closes,
  /// and the delete is only sent once the Undo snackbar runs out.
  void _delete() {
    final existing = widget.existing;
    if (existing == null) return;
    deferDelete(
      context,
      id: existing.id,
      message: 'Transaction deleted',
      commit: (c) async {
        await c.read(transactionsApiProvider).delete(existing.id);
        c
          ..invalidate(transactionsProvider)
          ..invalidate(recentTransactionsProvider)
          ..invalidate(todaySpendProvider)
          ..invalidate(cashflowProvider)
          ..invalidate(categoryUsageProvider)
          // Left to spend is computed from budget progress, not from spend.
          ..invalidate(currentMonthBudgetProgressProvider);
      },
    );
    Navigator.of(context).pop();
  }

  /// Everything a written transaction shows up in — the list, and Home's
  /// today/month/recent figures now that the sheet also opens from there.
  void _refreshAfterWrite() {
    ref
      ..invalidate(transactionsProvider)
      ..invalidate(recentTransactionsProvider)
      ..invalidate(todaySpendProvider)
      ..invalidate(cashflowProvider)
      ..invalidate(categoryUsageProvider)
      // Left to spend is computed from budget progress, not from spend.
      ..invalidate(currentMonthBudgetProgressProvider);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: clock.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final used = ref.watch(categoryUsageProvider(_type)).valueOrNull ?? const <String>[];
    final busy = _submitting;

    final kind = CategoryKind.of(_type);
    // Chips: what this user actually files things under, most-used first;
    // their own list for this type until they have history.
    final chips = (used.isNotEmpty ? used : categoryChoices(ref.watch(categoriesProvider).valueOrNull, kind: kind))
        .take(_chipCount)
        .toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Padding(
      padding: EdgeInsets.only(left: 24, right: 24, top: 16, bottom: MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Save sits up here, not at the foot of the form: with the
            // keyboard open the foot is off-screen, and reaching it costs a
            // scroll on every add.
            Row(
              children: [
                IconButton(
                  key: const Key('transaction-close'),
                  onPressed: busy ? null : _close,
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _isAdding ? 'Add transaction' : 'Edit transaction',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                // M8: a 16 dp ring while saving, then the sheet closes and
                // the saved row tints in its list.
                ElevatedButton(
                  key: const Key('transaction-save'),
                  onPressed: busy ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          key: Key('transaction-save-ring'),
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SegmentedButton<TransactionType>(
              segments: const [
                ButtonSegment(value: TransactionType.expense, label: Text('Expense')),
                ButtonSegment(value: TransactionType.income, label: Text('Income')),
                ButtonSegment(value: TransactionType.transfer, label: Text('Transfer')),
              ],
              selected: {_type},
              onSelectionChanged: (selection) => setState(() => _type = selection.first),
            ),
            const SizedBox(height: 16),
            // The amount is the point of the sheet (visual spec §4.1): set
            // large, in the display face, with the rand sign in front.
            TextField(
              key: const Key('transaction-amount'),
              controller: _amountController,
              autofocus: _isAdding,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
              decoration: InputDecoration(
                labelText: 'Amount (ZAR)',
                hintText: '0,00',
                prefixText: 'R ',
                prefixStyle: Theme.of(context).textTheme.headlineMedium?.copyWith(color: context.tokens.muted),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s4,
              children: [
                for (final c in chips)
                  ChoiceChip(
                    label: Text(c),
                    selected: _category == c,
                    onSelected: (_) => setState(() => _category = c),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // Everything in the user's list, this type's first, plus
            // "New category" (QA E1: one list for every picker).
            CategoryField(
              value: _category,
              kind: kind,
              onChanged: (value) => setState(() => _category = value ?? ''),
            ),
            const SizedBox(height: 16),
            TextField(controller: _merchantController, decoration: const InputDecoration(labelText: 'Merchant (optional)')),
            const SizedBox(height: 16),
            accountsAsync.when(
              loading: () => const SizedBox.shrink(),
              // Not hidden: a silently missing Account field meant saving
              // with no account and never knowing there should have been one.
              error: (_, _) => InlineError(
                message: "Couldn't load your accounts",
                onRetry: () => ref.invalidate(accountsProvider),
              ),
              data: (accounts) => DropdownButtonFormField<String?>(
                initialValue: _validAccountId(accounts),
                decoration: const InputDecoration(labelText: 'Account (optional)'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('No account')),
                  for (final a in accounts.where((a) => a.isActive)) DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (value) => setState(() => _accountId = value),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Date'),
              subtitle: Text(
                '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
              ),
              trailing: const Icon(Icons.calendar_today),
              onTap: _pickDate,
            ),
            TextField(
              controller: _notesController,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
              maxLines: 2,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: context.tokens.danger)),
            ],
            if (!_isAdding) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: busy ? null : _delete,
                key: const Key('transaction-delete'),
                child: Text('Delete', style: TextStyle(color: context.tokens.danger)),
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}
