import 'package:clock/clock.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/money.dart';
import '../../../core/format/pay_period.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/hero_metric_card.dart';
import '../../../shared/widgets/mascot_moment.dart';
import '../../../shared/widgets/state_views.dart';
import '../../budgets/providers/budgets_provider.dart';
import '../../budgets/screens/budgets_screen.dart';
import '../../plan/screens/plan_screen.dart';
import '../../summaries/providers/summaries_provider.dart';
import '../../transactions/providers/transactions_provider.dart';
import '../providers/left_to_spend_provider.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// At or past this share of the month's budget spent, the tier reads
/// "Near the line" (DEC-016). Matches the 80 % rule in Needs attention. This
/// is a council judgement, not a book figure.
const nearTheLineShare = 0.8;

/// Home's hero (UX rework spec §2.1, decision D1): what's left to spend this
/// month, with today's spend under it. Tapping it opens Plan › Budgets.
///
/// Locked Home rules applied here (Phase 5, PR 1):
/// - DEC-016: a static, non-colour tier word above the figure ("On track",
///   "Near the line", "Over").
/// - DEC-025: if a refresh fails, the last figure stays on screen with a plain
///   status line and one retry button, in a reserved slot, so nothing moves.
/// - DEC-018: Penny's quiet-day line is silent to screen readers by default.
///
/// Red is used only in the over-budget state, its reserved meaning. The copy
/// states the number and never judges it.
class LeftToSpendHero extends ConsumerStatefulWidget {
  const LeftToSpendHero({this.now, super.key});

  /// Fixed in tests; the real clock otherwise.
  final DateTime? now;

  @override
  ConsumerState<LeftToSpendHero> createState() => _LeftToSpendHeroState();
}

class _LeftToSpendHeroState extends ConsumerState<LeftToSpendHero> {
  /// The last figure Home had. Kept on screen while a refresh fails (DEC-025).
  LeftToSpend? _lastShown;

  /// True while the latest load has failed and no newer one has landed.
  bool _lastFailed = false;

  @override
  Widget build(BuildContext context) {
    final today = widget.now ?? clock.now();
    final state = ref.watch(leftToSpendProvider);
    // The pay-cycle month (QA pass 1): with salary day 25, the 26th of
    // September already reads "October", counting down to the 24th.
    final period = widget.now == null
        ? ref.watch(currentPayPeriodProvider)
        : periodContaining(today, ref.watch(salaryDayProvider));
    final month = _months[period.label.month - 1];

    final fresh = state.valueOrNull;
    if (fresh != null) _lastShown = fresh;
    // Only a settled result changes the failed flag: a retry in flight keeps
    // the status line (and its disabled button) on screen.
    if (!state.isLoading && state.hasValue && !state.hasError) _lastFailed = false;
    if (!state.isLoading && state.hasError) _lastFailed = true;
    final shown = _lastShown;

    final Widget child;
    if (shown != null) {
      child = KeyedSubtree(
        key: const ValueKey('data'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Hero(value: shown, month: month, subline: _subline(today, period)),
            _StatusSlot(failed: _lastFailed, refreshing: state.isLoading),
            // Never alongside over budget (spec §3.3).
            if (shown is! OverBudget && ref.watch(todaySpendProvider).valueOrNull == Decimal.zero)
              const _QuietDay(),
          ],
        ),
      );
    } else if (state.hasError) {
      final err = state.error;
      child = InlineError(
        key: const ValueKey('error'),
        message: err is ApiError ? err.message : "Couldn't load this month's budgets",
        onRetry: () => ref.invalidate(currentMonthBudgetProgressProvider),
      );
    } else {
      child = const SkeletonHero(key: ValueKey('loading'), progress: true);
    }

    return AnimatedSwitcher(
      duration: context.reducedMotion ? Duration.zero : AppMotion.stateChange,
      switchInCurve: AppMotion.easeOut,
      switchOutCurve: AppMotion.easeOut,
      child: child,
    );
  }

  String _subline(DateTime today, PayPeriod period) {
    final spent = ref.watch(todaySpendProvider).valueOrNull;
    final days = period.daysLeftAfter(today);
    final daysText = switch (days) {
      0 => 'last day of the month',
      1 => '1 day left',
      _ => '$days days left',
    };
    return 'Spent today ${spent == null ? '—' : formatZAR(spent)} · $daysText';
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.value, required this.month, required this.subline});

  final LeftToSpend value;
  final String month;
  final String subline;

  void _openBudgets(BuildContext context, WidgetRef ref) {
    ref.read(planSegmentProvider.notifier).state = PlanSegment.budgets;
    context.go('/plan');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (value) {
      UnderBudget(:final amount, :final spentShare) => HeroMetricCard(
          key: const Key('left-to-spend-hero'),
          label: 'Left to spend · $month',
          tierLabel: (spentShare ?? 0) >= nearTheLineShare ? 'Near the line' : 'On track',
          value: formatZAR(amount),
          amount: amount.toDouble(),
          // Cents, as Net worth shows them: the hero is the figure people check.
          showCents: true,
          progress: spentShare,
          deltaText: subline,
          singleLineDelta: true,
          onTap: () => _openBudgets(context, ref),
        ),
      OverBudget(:final amount) => _OverBudgetCard(
          month: month,
          amount: amount,
          subline: subline,
          onTap: () => _openBudgets(context, ref),
        ),
      NoBudgets(:final spentThisMonth) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HeroMetricCard(
              label: 'Spent this month · $month',
              value: spentThisMonth == null ? '—' : formatZAR(spentThisMonth),
              amount: spentThisMonth?.toDouble(),
              showCents: true,
              deltaText: subline,
              singleLineDelta: true,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('hero-set-budget'),
                onPressed: () => showAddBudgetSheet(context),
                child: const Text('Set a monthly budget ›'),
              ),
            ),
          ],
        ),
    };
  }
}

/// The hero's over-budget form: the one place Home is red, as its reserved
/// meaning (spec §1.1). It keeps the hero's shape and type, on the danger
/// container, and states the number without judging it.
class _OverBudgetCard extends StatelessWidget {
  const _OverBudgetCard({required this.month, required this.amount, required this.subline, required this.onTap});

  final String month;
  final Decimal amount;
  final String subline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final figure = 'Over by ${formatZAR(amount)}';
    return AppCard(
      key: const Key('hero-over-budget'),
      color: t.dangerContainer,
      onTap: onTap,
      semanticLabel: 'Budgets, $month, $figure',
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Budgets · $month', style: text.labelSmall?.copyWith(color: t.onDangerContainer)),
            const SizedBox(height: AppSpace.s4),
            // DEC-016's tier word, in the same fixed slot the other tiers use.
            SizedBox(
              height: 20,
              child: Semantics(
                liveRegion: true,
                child: Text('Over', style: text.labelMedium?.copyWith(color: t.onDangerContainer)),
              ),
            ),
            const SizedBox(height: AppSpace.s8),
            Text(
              figure,
              style: text.displaySmall?.copyWith(
                color: t.onDangerContainer,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: AppSpace.s8),
            SizedBox(
              height: 20,
              child: Text(
                subline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(color: t.onDangerContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The reserved status slot under the hero (DEC-025). Always the same height,
/// so a failed refresh never moves the figure. The retry is one text button.
class _StatusSlot extends ConsumerWidget {
  const _StatusSlot({required this.failed, required this.refreshing});

  final bool failed;
  final bool refreshing;

  /// The layout slot is one line tall, so healthy Home has no dead space
  /// under the hero. The retry button is 48 dp tall and overhangs the slot
  /// by 12 dp on each side, so its touch target stays at the 48 dp minimum
  /// without moving anything below it.
  static const slotHeight = 24.0;
  static const targetHeight = 48.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = context.tokens;
    if (!failed) return const SizedBox(height: slotHeight);
    return SizedBox(
      height: slotHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              liveRegion: true,
              child: Text(
                "Couldn't refresh. Showing the last figure.",
                key: const Key('hero-status'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(color: t.muted),
              ),
            ),
          ),
          Positioned(
            top: -(targetHeight - slotHeight) / 2,
            bottom: -(targetHeight - slotHeight) / 2,
            right: 0,
            child: TextButton(
              key: const Key('hero-retry'),
              // Idempotent: while a retry is in flight the button is disabled, so
              // a second tap cannot start another load.
              onPressed: refreshing ? null : () => ref.invalidate(currentMonthBudgetProgressProvider),
              child: Text(refreshing ? 'Trying again…' : 'Try again'),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Quiet day so far" under Spent today, with Penny asleep (spec §3.3).
/// Static: it's a resting state, and nothing on a resting screen loops.
/// Excluded from semantics: Penny's foot line stays silent by default (DEC-018).
class _QuietDay extends StatelessWidget {
  const _QuietDay();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Padding(
        key: const Key('hero-quiet-day'),
        padding: const EdgeInsets.only(top: AppSpace.s8),
        child: Row(
          children: [
            const MascotMoment(asset: MascotMoment.sleeping, size: 28),
            const SizedBox(width: AppSpace.s8),
            Text('Quiet day so far', style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
