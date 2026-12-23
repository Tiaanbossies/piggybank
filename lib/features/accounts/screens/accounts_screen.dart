import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/motion/container_transform.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/group_card.dart';
import '../../../shared/widgets/hero_metric_card.dart';
import '../../../shared/widgets/paywall_dialog.dart';
import '../models/account.dart';
import '../providers/accounts_provider.dart';
import 'account_detail_screen.dart';
import 'accounts_context_menu.dart';

/// Grouped-card pattern per DESIGN.md § Accounts: a "Total balance" hero card
/// (client-side sum of active balances, no new API call), then active
/// accounts as rows sharing one [GroupCard], then a separate [GroupCard] for
/// soft-deleted "Inactive" accounts.
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  static const double _kFabClearance = AppSpace.fabInset;

  bool _inactiveExpanded = false;

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long_outlined),
            tooltip: 'Transactions',
            onPressed: () => context.go('/transactions'),
          ),
        ],
      ),
      body: SafeArea(
        child: AppRefresh(
          onRefresh: () => ref.refresh(accountsProvider.future),
          child: SkeletonSwitcher(child: accountsAsync.when(
            loading: () => const SkeletonPage(hero: true),
            error: (err, _) => Center(child: Text(err is ApiError ? err.message : 'Failed to load accounts')),
            data: (accounts) {
              final active = accounts.where((a) => a.isActive).toList();
              final inactive = accounts.where((a) => !a.isActive).toList();
              final totalBalance = active.fold(Decimal.zero, (sum, a) => sum + a.balance);
              return LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16 + _kFabClearance),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          HeroMetricCard(
                            label: 'Total balance',
                            value: formatZAR(totalBalance),
                            amount: totalBalance.toDouble(),
                          ),
                          const SizedBox(height: 24),
                          Text('Active accounts', style: Theme.of(context).textTheme.labelMedium),
                          const SizedBox(height: 12),
                          if (active.isEmpty)
                            const Text('No accounts yet.')
                          else
                            GroupCard(children: [for (final account in active) _AccountRow(account: account)]),
                          if (inactive.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: () => setState(() => _inactiveExpanded = !_inactiveExpanded),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Text('Inactive accounts', style: Theme.of(context).textTheme.labelMedium),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '${inactive.length}',
                                            style: Theme.of(context).textTheme.labelSmall,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Icon(_inactiveExpanded ? Icons.expand_less : Icons.expand_more, size: 20),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_inactiveExpanded)
                              GroupCard(children: [for (final account in inactive) _AccountRow(account: account)]),
                          ],
                          if (active.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            _AccountsOverviewStrip(active: active, totalBalance: totalBalance),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          )),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddAccountSheet(context, ref),
        label: const Text('Add account'),
        icon: const Icon(Icons.add),
      ),
    );
  }

  void _showAddAccountSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddAccountSheet(),
    );
  }
}

class _AccountRow extends ConsumerWidget {
  const _AccountRow({required this.account});
  final Account account;

  // Per the Stitch Accounts mockup: each account type gets a distinct icon,
  // not one icon for all. Mirrors backend `AccountType` (see models.py).
  IconData get _icon {
    switch (account.accountType) {
      case 'savings':
        return Icons.savings_outlined;
      case 'cash':
        return Icons.account_balance_wallet_outlined;
      case 'investment':
        return Icons.trending_up;
      case 'credit_card':
        return Icons.credit_card_outlined;
      case 'loan':
        return Icons.request_quote_outlined;
      default:
        return Icons.account_balance_outlined;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semantic = Theme.of(context).extension<AppSemanticColors>();
    return ContainerTransform(
      radius: AppRadius.card,
      openBuilder: (_) => AccountDetailScreen(account: account),
      closedBuilder: (context, open) => GestureDetector(
        onTap: open,
        onLongPress: () => showModalBottomSheet(
          context: context,
          builder: (_) => AccountContextMenu(account: account),
        ),
        child: GroupRow(
          leadingIcon: _icon,
          muted: !account.isActive,
          title: account.name,
          subtitle: account.institutionName,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatZAR(account.balance),
                style: moneyTextStyle(context, fontSize: 15, color: account.isActive ? context.tokens.ink : semantic?.textMuted),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: semantic?.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Secondary module below the active-accounts list, per L1 (dead space on
/// short-content screens) — a compact stat strip in the same shell/spacing
/// language as the Dashboard's `_CashflowStatStrip`, computed client-side
/// from the already-fetched [active] list (no new API call).
class _AccountsOverviewStrip extends StatelessWidget {
  const _AccountsOverviewStrip({required this.active, required this.totalBalance});

  final List<Account> active;
  final Decimal totalBalance;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).extension<AppSemanticColors>();
    final largest = active.reduce((a, b) => a.balance > b.balance ? a : b);
    final average = active.isEmpty ? 0.0 : totalBalance.toDouble() / active.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Accounts overview', style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatBlock(
                    label: 'Accounts',
                    value: '${active.length}',
                  ),
                ),
                Expanded(
                  child: _StatBlock(
                    label: 'Average balance',
                    value: formatZAR(average),
                  ),
                ),
                Expanded(
                  child: _StatBlock(
                    label: 'Largest',
                    value: largest.name,
                    valueColor: semantic?.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatBlock extends StatelessWidget {
  const _StatBlock({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).extension<AppSemanticColors>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: semantic?.textMuted, fontSize: 12)),
        const SizedBox(height: 4),
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(color: valueColor),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _AddAccountSheet extends ConsumerStatefulWidget {
  const _AddAccountSheet();

  @override
  ConsumerState<_AddAccountSheet> createState() => _AddAccountSheetState();
}

class _AddAccountSheetState extends ConsumerState<_AddAccountSheet> {
  final _nameController = TextEditingController();
  String _accountType = 'bank';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(accountsApiProvider).create(
            name: _nameController.text.trim(),
            accountType: _accountType,
            currency: 'ZAR',
          );
      ref.invalidate(accountsProvider);
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (e.isPaywall) {
        if (mounted) {
          Navigator.of(context).pop();
          unawaited(showPaywallPrompt(context, message: e.message));
        }
      } else {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add account', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(controller: _nameController, decoration: const InputDecoration(labelText: 'Account name')),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _accountType,
            decoration: const InputDecoration(labelText: 'Type'),
            items: const [
              DropdownMenuItem(value: 'bank', child: Text('Bank account')),
              DropdownMenuItem(value: 'savings', child: Text('Savings account')),
              DropdownMenuItem(value: 'cash', child: Text('Cash')),
            ],
            onChanged: (value) => setState(() => _accountType = value ?? _accountType),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
          ),
        ],
      ),
    );
  }
}
