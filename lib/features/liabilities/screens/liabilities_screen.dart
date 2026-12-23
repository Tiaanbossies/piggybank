import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/deferred_delete.dart';
import '../../../shared/widgets/group_card.dart';
import '../../../shared/widgets/hero_metric_card.dart';
import '../../../shared/widgets/icon_chip.dart';
import '../../../shared/widgets/percent_pill.dart';
import '../../calculators/screens/calculators_screen.dart';
import '../../summaries/providers/pending_net_worth.dart';
import '../models/liability.dart';
import '../providers/liabilities_provider.dart';
import 'liability_detail_screen.dart';

/// Completes with true when the liability was deleted.
Future<bool?> showLiabilitySheet(BuildContext context, {Liability? existing}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _LiabilitySheet(existing: existing),
  );
}

const _liabilityTypeIcons = {
  LiabilityType.creditCard: Icons.credit_card_outlined,
  LiabilityType.personalLoan: Icons.request_quote_outlined,
  LiabilityType.vehicleLoan: Icons.directions_car_outlined,
  LiabilityType.mortgage: Icons.home_outlined,
  LiabilityType.tax: Icons.receipt_long_outlined,
  LiabilityType.other: Icons.request_quote_outlined,
};

/// Grouped-list-cells pattern per DESIGN.md's reused component family, plus
/// a "Total liabilities" hero card (client-side sum, same pattern as
/// Accounts' "Total balance") and per-[LiabilityType] icon chips. Each row
/// also shows a small inline payoff-progress indicator ([_PayoffProgress])
/// when [Liability.originalBalance] is set, per `stitch-design-brief.md`
/// §8's "Liabilities additionally show a small amortisation/payoff progress
/// indicator per row where relevant" — full payment-log detail still lives
/// on [LiabilityDetailScreen], not duplicated here.
class LiabilitiesScreen extends ConsumerWidget {
  const LiabilitiesScreen({super.key});

  static const double _kFabClearance = AppSpace.fabInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liabilitiesAsync = ref.watch(liabilitiesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Liabilities'),
        actions: [
          // Where the loans are is where the loan maths belongs (QA D9).
          IconButton(
            icon: const Icon(Icons.calculate_outlined),
            tooltip: 'Loan calculators',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CalculatorsScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: AppRefresh(
          onRefresh: () => ref.refresh(liabilitiesProvider.future),
          child: SkeletonSwitcher(child: liabilitiesAsync.when(
            loading: () => const SkeletonPage(),
            error: (err, _) => Center(child: Text(err is ApiError ? err.message : 'Failed to load liabilities')),
            data: (all) {
              final hidden = ref.watch(pendingDeletesProvider);
              final liabilities = all.where((l) => !hidden.contains(l.id)).toList();
              if (liabilities.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16 + _kFabClearance),
                  children: const [Center(child: Padding(padding: EdgeInsets.only(top: 48), child: Text('No liabilities yet.')))],
                );
              }
              final total = liabilities.fold(Decimal.zero, (sum, l) => sum + l.outstandingAmount);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16 + _kFabClearance),
                children: [
                  HeroMetricCard(label: 'Total liabilities', value: formatZAR(total)),
                  const SizedBox(height: 24),
                  // A deleted row stays while it slides out (M15), and grows back on Undo.
                  GroupCard(
                    children: [for (final liability in all) DeleteExit(id: liability.id, child: _LiabilityRow(liability: liability))],
                  ),
                ],
              );
            },
          )),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showLiabilitySheet(context),
        label: const Text('Add liability'),
        icon: const Icon(Icons.add),
      ),
    );
  }
}

class _LiabilityRow extends StatelessWidget {
  const _LiabilityRow({required this.liability});
  final Liability liability;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).extension<AppSemanticColors>();
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LiabilityDetailScreen(liability: liability)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // A debt is a fact, not an alarm: ink, never red (visual spec §4.1).
                IconChip(icon: _liabilityTypeIcons[liability.liabilityType] ?? Icons.request_quote_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        liability.name,
                        style: Theme.of(context).textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (liabilityTypeLabels[liability.liabilityType] != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          liabilityTypeLabels[liability.liabilityType]!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: semantic?.textMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  formatZAR(liability.outstandingAmount),
                  style: moneyRowStyle(context, color: context.tokens.ink),
                ),
              ],
            ),
            if (liability.originalBalance != null) ...[
              const SizedBox(height: 10),
              _PayoffProgress(liabilityId: liability.id),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small inline payoff-progress indicator for a liability row — reuses
/// [liabilityProgressProvider] (already fetched/cached for
/// [LiabilityDetailScreen]) rather than duplicating the payoff-percent math.
/// Purely decorative, so loading/error states render nothing rather than a
/// spinner or error text, never blocking the row.
class _PayoffProgress extends ConsumerWidget {
  const _PayoffProgress({required this.liabilityId});
  final String liabilityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progressAsync = ref.watch(liabilityProgressProvider(liabilityId));
    final semantic = Theme.of(context).extension<AppSemanticColors>();

    return progressAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (progress) {
        final pct = progress.percentPaid.toDouble() / 100;
        return Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: pct.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: semantic?.accentChipBg,
                ),
              ),
            ),
            const SizedBox(width: 8),
            PercentPill(pct: (pct * 100).round()),
          ],
        );
      },
    );
  }
}

String _formatYmd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class _LiabilitySheet extends ConsumerStatefulWidget {
  const _LiabilitySheet({this.existing});
  final Liability? existing;

  @override
  ConsumerState<_LiabilitySheet> createState() => _LiabilitySheetState();
}

class _LiabilitySheetState extends ConsumerState<_LiabilitySheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _originalBalanceController;
  late final TextEditingController _interestRateController;
  late final TextEditingController _termMonthsController;
  late LiabilityType _liabilityType;
  late DateTime _startDate;
  DateTime _statementDate = DateTime.now();
  bool _useLoanParams = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _amountController = TextEditingController(text: existing != null ? existing.outstandingAmount.toString() : '');
    _originalBalanceController = TextEditingController(text: existing?.originalBalance?.toString() ?? '');
    _interestRateController = TextEditingController(text: existing?.interestRate?.toString() ?? '');
    _termMonthsController = TextEditingController(text: existing?.termMonths?.toString() ?? '');
    _liabilityType = existing?.liabilityType ?? LiabilityType.personalLoan;
    _startDate = existing?.startDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _originalBalanceController.dispose();
    _interestRateController.dispose();
    _termMonthsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final api = ref.read(liabilitiesApiProvider);
      final name = _nameController.text.trim();
      if (widget.existing == null) {
        if (_useLoanParams) {
          await api.create(
            liabilityType: _liabilityType,
            name: name,
            originalBalance: _originalBalanceController.text.trim(),
            interestRate: _interestRateController.text.trim(),
            termMonths: int.tryParse(_termMonthsController.text.trim()),
            startDate: _startDate,
          );
        } else {
          await api.create(liabilityType: _liabilityType, name: name, outstandingAmount: _amountController.text.trim());
        }
      } else {
        // Only a changed balance is sent: it resets the balance's anchor, so
        // a rename must not pass the old figure back as a new statement.
        final typed = Decimal.tryParse(_amountController.text.trim());
        final balanceChanged = typed != widget.existing!.outstandingAmount;
        await api.update(
          widget.existing!.id,
          liabilityType: _liabilityType,
          name: name,
          outstandingAmount: balanceChanged ? _amountController.text.trim() : null,
          balanceAsOf: balanceChanged ? _statementDate : null,
        );
      }
      ref.invalidate(liabilitiesProvider);
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Undo instead of a confirm (DESIGN.md, Motion).
  void _delete() {
    final existing = widget.existing;
    if (existing == null) return;
    deferNetWorthDelete(
      context,
      id: existing.id,
      name: existing.name,
      liability: existing.outstandingAmount,
      commit: (c) async {
        await c.read(liabilitiesApiProvider).delete(existing.id);
        c.invalidate(liabilitiesProvider);
      },
    );
    Navigator.of(context).pop(true);
  }

  Future<void> _pickStatementDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _statementDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _statementDate = picked);
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _startDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Padding(
      padding: EdgeInsets.only(left: 24, right: 24, top: 24, bottom: MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(isEdit ? 'Edit liability' : 'Add liability', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownButtonFormField<LiabilityType>(
              initialValue: _liabilityType,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final t in LiabilityType.values) DropdownMenuItem(value: t, child: Text(liabilityTypeLabels[t]!))],
              onChanged: (value) => setState(() => _liabilityType = value ?? _liabilityType),
            ),
            const SizedBox(height: 16),
            TextField(controller: _nameController, decoration: const InputDecoration(labelText: 'Liability name')),
            const SizedBox(height: 16),
            if (!isEdit)
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Amount owed')),
                  ButtonSegment(value: true, label: Text('Loan details')),
                ],
                selected: {_useLoanParams},
                onSelectionChanged: (selection) => setState(() => _useLoanParams = selection.first),
              ),
            const SizedBox(height: 16),
            if (isEdit) ...[
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Balance on your latest statement (ZAR)',
                  helperText: widget.existing!.isAmortising
                      ? 'Moves down with each instalment by itself. Change it only to match a statement.'
                      : null,
                  helperMaxLines: 2,
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Statement date'),
                subtitle: Text(_formatYmd(_statementDate)),
                trailing: const Icon(Icons.calendar_today),
                onTap: _pickStatementDate,
              ),
            ] else if (!_useLoanParams)
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Outstanding amount (ZAR)'),
              )
            else ...[
              TextField(
                controller: _originalBalanceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Original loan amount (ZAR)'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _interestRateController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Annual interest rate (%)'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _termMonthsController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Term (months)'),
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Start date'),
                subtitle: Text('${_startDate.year}-${_startDate.month.toString().padLeft(2, '0')}-${_startDate.day.toString().padLeft(2, '0')}'),
                trailing: const Icon(Icons.calendar_today),
                onTap: _pickStartDate,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
            ),
            if (isEdit) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: _submitting ? null : _delete,
                child: Text('Delete', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
