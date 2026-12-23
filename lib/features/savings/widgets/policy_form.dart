import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/deferred_delete.dart';
import '../../assets/models/asset.dart';
import '../../assets/providers/assets_provider.dart';
import '../models/policy.dart';
import '../providers/savings_provider.dart';
import 'savings_sheets.dart' show parseAmount;

// ---------------------------------------------------------------------------
// The form
// ---------------------------------------------------------------------------

/// Empty is null; anything else must be a number, at least zero when
/// [allowZero] (an excess can be R0), above zero otherwise.
({Decimal? value, bool ok}) _optionalAmount(String text, {bool allowZero = false}) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return (value: null, ok: true);
  if (allowZero && Decimal.tryParse(trimmed.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.')) == Decimal.zero) {
    return (value: Decimal.zero, ok: true);
  }
  final value = parseAmount(trimmed);
  return (value: value, ok: value != null);
}

String? _text(TextEditingController controller) {
  final trimmed = controller.text.trim();
  return trimmed.isEmpty ? null : trimmed;
}

class PolicyDetailsForm extends ConsumerStatefulWidget {
  const PolicyDetailsForm({required this.costId, required this.existing, required this.onSaved, super.key});
  final String costId;
  final InsurancePolicy? existing;
  final VoidCallback onSaved;

  @override
  ConsumerState<PolicyDetailsForm> createState() => _PolicyFormState();
}

class _PolicyFormState extends ConsumerState<PolicyDetailsForm> {
  final _insurer = TextEditingController();
  final _make = TextEditingController();
  final _model = TextEditingController();
  final _year = TextEditingController();
  final _vehicleValue = TextEditingController();
  final _excess = TextEditingController();
  final _insuredValue = TextEditingController();
  final _coverAmount = TextEditingController();
  final _planName = TextEditingController();
  PolicyType? _type;
  Province? _province;
  CarCoverType? _coverType;
  String? _assetId;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final d = widget.existing?.details;
    if (d == null) return;
    _type = d.type;
    _province = d.province;
    _coverType = d.coverType;
    _assetId = d.assetId;
    _insurer.text = d.insurer ?? '';
    _make.text = d.make ?? '';
    _model.text = d.model ?? '';
    _year.text = d.year?.toString() ?? '';
    _vehicleValue.text = d.vehicleValue?.toString() ?? '';
    _excess.text = d.excess?.toString() ?? '';
    _insuredValue.text = d.insuredValue?.toString() ?? '';
    _coverAmount.text = d.coverAmount?.toString() ?? '';
    _planName.text = d.planName ?? '';
  }

  @override
  void dispose() {
    for (final c in [_insurer, _make, _model, _year, _vehicleValue, _excess, _insuredValue, _coverAmount, _planName]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pickType(PolicyType? type) {
    setState(() {
      // A vehicle can't stay linked to building cover, and so on.
      if (type?.assetType != _type?.assetType) _assetId = null;
      _type = type;
      _error = null;
    });
  }

  /// Linking an asset fills in the insured value when it's still empty; the
  /// user corrects it to the figure on their schedule.
  void _pickAsset(Asset? asset) {
    setState(() {
      _assetId = asset?.id;
      if (asset == null) return;
      final field = _type == PolicyType.car ? _vehicleValue : _insuredValue;
      if (field.text.trim().isEmpty) field.text = asset.currentValue.toString();
    });
  }

  /// Reads the form into details the server accepts, or sets [_error].
  PolicyDetails? _read(PolicyType type) {
    final vehicleValue = _optionalAmount(_vehicleValue.text);
    final excess = _optionalAmount(_excess.text, allowZero: true);
    final insuredValue = _optionalAmount(_insuredValue.text);
    final coverAmount = _optionalAmount(_coverAmount.text);
    final String? bad = switch (type.form) {
      PolicyForm.car when !vehicleValue.ok => 'Enter the insured value as a number, or leave it empty.',
      PolicyForm.car when !excess.ok => 'Enter the excess as a number, or leave it empty.',
      PolicyForm.property when !insuredValue.ok => "Enter the amount it's insured for as a number.",
      PolicyForm.cover when !coverAmount.ok => 'Enter the cover amount as a number.',
      _ => null,
    };
    final yearText = _year.text.trim();
    final year = int.tryParse(yearText);
    final details = PolicyDetails(
      type: type,
      insurer: _text(_insurer),
      province: _province,
      assetId: type.assetType == null ? null : _assetId,
      make: _text(_make),
      model: _text(_model),
      year: year,
      vehicleValue: vehicleValue.value,
      coverType: _coverType,
      excess: excess.value,
      insuredValue: insuredValue.value,
      coverAmount: coverAmount.value,
      planName: _text(_planName),
    );
    final problem = bad ?? details.problem;
    if (problem != null) {
      setState(() => _error = problem);
      return null;
    }
    return details;
  }

  Future<void> _run(Future<void> Function() action, {required String done}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      // The cost list shows whether a policy is attached; the check reads
      // the new details.
      ref.invalidate(recurringCostsProvider);
      if (widget.existing case final InsurancePolicy p) ref.invalidate(policyCheckProvider(p.id));
      ref.invalidate(policyProvider(widget.costId));
      messenger.showSnackBar(SnackBar(content: Text(done)));
      widget.onSaved();
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final type = _type;
    if (type == null) {
      setState(() => _error = 'Choose what the policy covers.');
      return;
    }
    final details = _read(type);
    if (details == null) return;
    final api = ref.read(savingsApiProvider);
    _run(() => api.putPolicy(widget.costId, details), done: 'Policy details saved.');
  }

  void _remove() {
    final api = ref.read(savingsApiProvider);
    _run(() => api.deletePolicy(widget.costId), done: 'Policy details removed.');
  }

  @override
  Widget build(BuildContext context) {
    final type = _type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        DropdownButtonFormField<PolicyType>(
          key: const Key('policy-type'),
          initialValue: type,
          decoration: const InputDecoration(labelText: 'What does it cover?'),
          items: [for (final t in PolicyType.values) DropdownMenuItem(value: t, child: Text(t.label))],
          onChanged: _busy ? null : _pickType,
        ),
        if (type != null) ...[
          const SizedBox(height: 16),
          ..._fieldsFor(type),
          const SizedBox(height: 16),
          TextField(
            key: const Key('policy-insurer'),
            controller: _insurer,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Insurer (optional)'),
          ),
          DropdownButtonFormField<Province?>(
            key: const Key('policy-province'),
            initialValue: _province,
            decoration: const InputDecoration(
              labelText: 'Province (optional)',
              helperText: 'Premiums differ from area to area.',
            ),
            items: [
              const DropdownMenuItem<Province?>(value: null, child: Text('Not set')),
              for (final p in Province.values) DropdownMenuItem<Province?>(value: p, child: Text(p.label)),
            ],
            onChanged: _busy ? null : (p) => setState(() => _province = p),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 24),
        FilledButton(
          key: const Key('policy-save'),
          onPressed: _busy ? null : _save,
          child: Text(widget.existing == null ? 'Save and check' : 'Save changes'),
        ),
        if (widget.existing != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : _remove,
            child: Text('Remove policy details', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      ],
    );
  }

  List<Widget> _fieldsFor(PolicyType type) {
    const money = TextInputType.numberWithOptions(decimal: true);
    final assetType = type.assetType;
    return switch (type.form) {
      PolicyForm.car => [
          if (assetType != null) _AssetPicker(assetType: assetType, selectedId: _assetId, onChanged: _pickAsset),
          TextField(
            key: const Key('policy-make'),
            controller: _make,
            maxLength: 60,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Make', hintText: 'e.g. Toyota'),
          ),
          TextField(
            key: const Key('policy-model'),
            controller: _model,
            maxLength: 60,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Model', hintText: 'e.g. Corolla 1.8'),
          ),
          TextField(
            key: const Key('policy-year'),
            controller: _year,
            keyboardType: TextInputType.number,
            maxLength: 4,
            decoration: const InputDecoration(labelText: 'Year', counterText: ''),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<CarCoverType>(
            key: const Key('policy-cover-type'),
            initialValue: _coverType,
            decoration: const InputDecoration(labelText: 'Type of cover'),
            items: [for (final c in CarCoverType.values) DropdownMenuItem(value: c, child: Text(c.label))],
            onChanged: _busy ? null : (c) => setState(() => _coverType = c),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('policy-vehicle-value'),
            controller: _vehicleValue,
            keyboardType: money,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Insured value (R, optional)',
              helperText: 'The value on your policy schedule.',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('policy-excess'),
            controller: _excess,
            keyboardType: money,
            decoration: const InputDecoration(labelText: 'Basic excess (R, optional)'),
          ),
        ],
      PolicyForm.property => [
          if (assetType != null) _AssetPicker(assetType: assetType, selectedId: _assetId, onChanged: _pickAsset),
          TextField(
            key: const Key('policy-insured-value'),
            controller: _insuredValue,
            keyboardType: money,
            decoration: InputDecoration(
              labelText: 'Sum insured (R)',
              helperText: type == PolicyType.building
                  ? 'What the policy covers the building for, on your schedule.'
                  : 'What the policy covers your belongings for, on your schedule.',
            ),
          ),
        ],
      PolicyForm.cover => [
          TextField(
            key: const Key('policy-cover-amount'),
            controller: _coverAmount,
            keyboardType: money,
            decoration: const InputDecoration(labelText: 'Cover amount (R)', helperText: 'What the policy pays out.'),
          ),
        ],
      PolicyForm.plan => [
          TextField(
            key: const Key('policy-plan'),
            controller: _planName,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Plan name',
              helperText: 'As it shows on your statement, without your membership number.',
            ),
          ),
        ],
    };
  }
}

/// Links a vehicle (car cover) or property (building cover) from the
/// user's Assets list. A failed or empty asset load never blocks the form:
/// the link is optional.
class _AssetPicker extends ConsumerWidget {
  const _AssetPicker({required this.assetType, required this.selectedId, required this.onChanged});
  final AssetType assetType;
  final String? selectedId;
  final ValueChanged<Asset?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCar = assetType == AssetType.vehicle;
    final assets = ref.watch(assetsProvider).valueOrNull;
    if (assets == null) return const SizedBox.shrink();
    final hidden = ref.watch(pendingDeletesProvider);
    final matching = assets.where((a) => a.assetType == assetType && !hidden.contains(a.id)).toList();
    if (matching.isEmpty) {
      final tokens = context.tokens;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          isCar
              ? 'Add your car to your Assets list to compare the cover with what it is worth.'
              : 'Add the property to your Assets list to compare the cover with its value.',
          style: captionStyle(context, color: tokens.muted),
        ),
      );
    }
    // A linked asset that has since been deleted shows as not linked.
    final selected = matching.any((a) => a.id == selectedId) ? selectedId : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DropdownButtonFormField<String?>(
        key: const Key('policy-asset'),
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: isCar ? 'Which car? (optional)' : 'Which property? (optional)',
          helperText: 'From your Assets list, to compare the cover with its value.',
        ),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('Not linked')),
          for (final a in matching)
            DropdownMenuItem<String?>(
              value: a.id,
              child: Text('${a.name} · ${formatZAR(a.currentValue)}', overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (id) => onChanged(id == null ? null : matching.firstWhere((a) => a.id == id)),
      ),
    );
  }
}
