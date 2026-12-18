import 'package:clock/clock.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/dates.dart';
import '../../../shared/widgets/deferred_delete.dart';
import '../models/savings.dart';
import '../providers/savings_provider.dart';

/// "1 200,50" and "1200.50" both mean R1 200.50 to a South African user;
/// the API wants the second. Null when it isn't a positive number. Any
/// whitespace goes, including the no-break spaces in an amount copied from
/// [formatZAR].
Decimal? parseAmount(String text) {
  final cleaned = text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.');
  final value = Decimal.tryParse(cleaned);
  if (value == null || value <= Decimal.zero) return null;
  return value;
}

Future<void> showTargetSheet(BuildContext context, {SavingsTarget? existing}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => TargetSheet(existing: existing),
  );
}

class TargetSheet extends ConsumerStatefulWidget {
  const TargetSheet({this.existing, super.key});
  final SavingsTarget? existing;

  @override
  ConsumerState<TargetSheet> createState() => _TargetSheetState();
}

class _TargetSheetState extends ConsumerState<TargetSheet> {
  late final TextEditingController _label;
  late final TextEditingController _amount;
  late final TextEditingController _income;
  DateTime? _targetDate;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _label = TextEditingController(text: existing?.label ?? '');
    _amount = TextEditingController(text: existing?.monthlyAmount.toString() ?? '');
    _income = TextEditingController(text: existing?.incomeOverride?.toString() ?? '');
    _targetDate = existing?.targetDate;
  }

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _income.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = clock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _targetDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 20),
    );
    if (picked != null) setState(() => _targetDate = picked);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      refreshSavings(ref);
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final amount = parseAmount(_amount.text);
    if (amount == null) {
      setState(() => _error = 'Enter the amount you need each month.');
      return;
    }
    final incomeText = _income.text.trim();
    final income = incomeText.isEmpty ? null : parseAmount(incomeText);
    if (incomeText.isNotEmpty && income == null) {
      setState(() => _error = 'Enter your income as a number, or leave it empty.');
      return;
    }
    final label = _label.text.trim();
    _run(() => ref.read(savingsApiProvider).putTarget(
          monthlyAmount: amount.toString(),
          label: label.isEmpty ? null : label,
          targetDate: _targetDate,
          incomeOverride: income?.toString(),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final date = _targetDate;
    return Padding(
      padding: EdgeInsets.only(left: 24, right: 24, top: 24, bottom: MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.existing == null ? 'Set your target' : 'Edit target',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              key: const Key('target-amount'),
              controller: _amount,
              autofocus: widget.existing == null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Needed each month (R)', hintText: 'e.g. 8000'),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('target-label'),
              controller: _label,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'What is it for? (optional)', hintText: 'e.g. Rent'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('By when? (optional)'),
              subtitle: Text(date == null ? 'No date' : dayLabel(date)),
              trailing: date == null
                  ? const Icon(Icons.calendar_today)
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: 'Clear date',
                      onPressed: () => setState(() => _targetDate = null),
                    ),
              onTap: _pickDate,
            ),
            TextField(
              key: const Key('target-income'),
              controller: _income,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Monthly income (optional)',
                helperText: 'Leave empty to use the income Piggybank has recorded.',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 24),
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
            if (widget.existing != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : () => _run(() => ref.read(savingsApiProvider).deleteTarget()),
                child: Text('Remove target', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> showRecurringCostSheet(BuildContext context, {RecurringCost? existing}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => RecurringCostSheet(existing: existing),
  );
}

class RecurringCostSheet extends ConsumerStatefulWidget {
  const RecurringCostSheet({this.existing, super.key});
  final RecurringCost? existing;

  @override
  ConsumerState<RecurringCostSheet> createState() => _RecurringCostSheetState();
}

class _RecurringCostSheetState extends ConsumerState<RecurringCostSheet> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _saved;
  late RecurringCostKind _kind;
  late RecurringCostDecision _decision;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: existing?.name ?? '');
    _amount = TextEditingController(text: existing?.monthlyAmount.toString() ?? '');
    _saved = TextEditingController(text: existing?.savedAmount?.toString() ?? '');
    _kind = existing?.kind ?? RecurringCostKind.subscription;
    _decision = existing?.decision ?? RecurringCostDecision.undecided;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _saved.dispose();
    super.dispose();
  }

  void _pickDecision(Set<RecurringCostDecision> selection) {
    final next = selection.isEmpty ? RecurringCostDecision.undecided : selection.first;
    setState(() {
      _decision = next;
      // A cut defaults to a cancellation: the whole monthly amount saved.
      if (next == RecurringCostDecision.cut && _saved.text.trim().isEmpty) _saved.text = _amount.text.trim();
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      refreshSavings(ref);
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Undo instead of a confirm (spec §5).
  void _delete(RecurringCost existing) {
    deferDelete(
      context,
      id: existing.id,
      message: '${existing.name} deleted',
      commit: (c) async {
        await c.read(savingsApiProvider).deleteRecurring(existing.id);
        c
          ..invalidate(savingsOverviewProvider)
          ..invalidate(recurringCostsProvider);
      },
    );
    Navigator.of(context).pop();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    final amount = parseAmount(_amount.text);
    if (amount == null) {
      setState(() => _error = 'Enter the monthly amount.');
      return;
    }
    Decimal? saved;
    if (_decision == RecurringCostDecision.cut) {
      saved = parseAmount(_saved.text) ?? amount;
      if (saved > amount) {
        setState(() => _error = "The saving can't be more than the cost.");
        return;
      }
    }
    final api = ref.read(savingsApiProvider);
    final existing = widget.existing;
    _run(() async {
      if (existing == null) {
        await api.createRecurring(
          name: name,
          monthlyAmount: amount.toString(),
          kind: _kind,
          decision: _decision,
          savedAmount: saved?.toString(),
        );
      } else {
        await api.updateRecurring(
          existing.id,
          name: name,
          monthlyAmount: amount.toString(),
          kind: _kind,
          // Correcting a suggestion and saving it accepts it.
          status: existing.isSuggestion ? RecurringCostStatus.confirmed : null,
          decision: _decision,
          savedAmount: saved?.toString(),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return Padding(
      padding: EdgeInsets.only(left: 24, right: 24, top: 24, bottom: MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(existing == null ? 'Add recurring cost' : 'Edit recurring cost',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              key: const Key('cost-name'),
              controller: _name,
              autofocus: existing == null,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Netflix, car insurance'),
            ),
            TextField(
              key: const Key('cost-amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Per month (R)'),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<RecurringCostKind>(
              key: const Key('cost-kind'),
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final kind in RecurringCostKind.values) DropdownMenuItem(value: kind, child: Text(kind.label)),
              ],
              onChanged: (kind) => setState(() => _kind = kind ?? _kind),
            ),
            const SizedBox(height: 20),
            Text('Keep it or cut it?', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<RecurringCostDecision>(
              key: const Key('cost-decision'),
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              segments: [
                for (final d in [
                  RecurringCostDecision.keep,
                  RecurringCostDecision.cutCandidate,
                  RecurringCostDecision.cut,
                ])
                  ButtonSegment(value: d, label: Text(d.label)),
              ],
              selected: _decision == RecurringCostDecision.undecided ? {} : {_decision},
              onSelectionChanged: _pickDecision,
            ),
            if (_decision == RecurringCostDecision.cut) ...[
              const SizedBox(height: 16),
              TextField(
                key: const Key('cost-saved'),
                controller: _saved,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Saving per month (R)',
                  helperText: 'The whole amount if you cancelled it, or what a cheaper plan saves.',
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(existing?.isSuggestion ?? false ? 'Save and confirm' : 'Save'),
            ),
            if (existing != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : () => _delete(existing),
                child: Text('Delete', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
