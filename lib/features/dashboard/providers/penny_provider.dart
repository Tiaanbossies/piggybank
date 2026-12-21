import 'dart:math';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'left_to_spend_provider.dart';

/// How this month's budget line looks to Penny (Home, Penny First).
enum PennyTier { onTrack, nearTheLine, over }

/// Penny's one line and the tier it was picked for, held as one value so the
/// copy, the number colour and the bar colour cannot disagree (DEC-015).
@immutable
class PennyLine {
  const PennyLine(this.tier, this.text);

  final PennyTier tier;
  final String text;

  @override
  bool operator ==(Object other) => other is PennyLine && other.tier == tier && other.text == text;

  @override
  int get hashCode => Object.hash(tier, text);

  @override
  String toString() => 'PennyLine($tier, "$text")';
}

/// Copy per tier. One sentence, at most 90 characters, no exclamation marks.
/// One is picked when the tier is entered and stays until the tier changes.
const pennyLines = <PennyTier, List<String>>{
  PennyTier.onTrack: [
    "You're on track this month, with room to spare.",
    "You're on track so far. Keep it steady.",
  ],
  PennyTier.nearTheLine: [
    "You're close to the line now, so go gently for the rest of the month.",
    'The line is getting close. A quieter few days will help.',
  ],
  PennyTier.over: [
    "You've gone past this month's line. Let's look at where it went.",
    "This month has gone past its line. Let's see where the money went.",
  ],
};

/// Penny's pose per tier. Penny is never animated in a loop (Penny First spec).
const pennyAssets = <PennyTier, String>{
  PennyTier.onTrack: 'assets/penny/welcoming.png',
  PennyTier.nearTheLine: 'assets/penny/welcoming.png',
  PennyTier.over: 'assets/penny/thinking.png',
};

/// The tier for [value], or null when there is no budget line to measure
/// against (no budgets this month, or the figures are still loading).
///
/// Near the line means 20% or less of the month's budget is left, which is the
/// same 80%-spent point the Needs attention card uses.
PennyTier? pennyTierFor(LeftToSpend? value) {
  return switch (value) {
    null || NoBudgets() => null,
    OverBudget() => PennyTier.over,
    UnderBudget(:final amount, :final budgeted) =>
      budgeted == null || budgeted <= Decimal.zero
          ? PennyTier.onTrack
          // amount / budgeted <= 0.2, written without division.
          : (amount * Decimal.fromInt(5) <= budgeted ? PennyTier.nearTheLine : PennyTier.onTrack),
  };
}

/// Randomness for picking a line. Tests override it with a seeded [Random].
final pennyRandomProvider = Provider<Random>((ref) => Random());

/// Penny's pinned (tier, line). Not auto-disposed, so it survives navigation
/// and rebuilds for the whole app session. Nothing is persisted, so a cold
/// start picks again.
final pennyProvider = NotifierProvider<PennyController, PennyLine?>(PennyController.new);

class PennyController extends Notifier<PennyLine?> {
  @override
  PennyLine? build() {
    // Follow the same source the Home hero reads, so both show one value.
    ref.listen<AsyncValue<LeftToSpend>>(leftToSpendProvider, (_, next) => _sync(next.valueOrNull));
    return _pick(ref.read(leftToSpendProvider).valueOrNull);
  }

  void _sync(LeftToSpend? value) {
    // Still loading: keep the line already on screen rather than blanking it.
    if (value == null) return;
    final current = state;
    final tier = pennyTierFor(value);
    if (tier == null) {
      state = null;
      return;
    }
    // Same tier: the copy stays pinned, whatever else has rebuilt.
    if (current?.tier == tier) return;
    state = _line(tier);
  }

  PennyLine? _pick(LeftToSpend? value) {
    final tier = pennyTierFor(value);
    return tier == null ? null : _line(tier);
  }

  PennyLine _line(PennyTier tier) {
    final lines = pennyLines[tier]!;
    return PennyLine(tier, lines[ref.read(pennyRandomProvider).nextInt(lines.length)]);
  }
}

/// Penny dismissed for this session only (Penny First spec). In memory, never
/// written to disk, so a cold start brings Penny back.
final pennyDismissedProvider = StateProvider<bool>((ref) => false);
