import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../chatbot/screens/chatbot_screen.dart' show askPenny;
import '../providers/savings_provider.dart';
import '../widgets/recurring_costs_section.dart';
import '../widgets/savings_target_section.dart';

export '../widgets/recurring_cost_tiles.dart';
export '../widgets/recurring_costs_section.dart';
export '../widgets/savings_sheets.dart';
export '../widgets/savings_target_section.dart';

/// The Savings plan (cost-cutting plan, item 2): what the user needs left
/// over each month, what they actually have, and the recurring costs that
/// could close the gap.
///
/// The Savings segment of the Plan tab (UX rework spec §2.3). The tab owns
/// the app bar and the Add cost button; this is the scrolling body.
class SavingsPlanBody extends ConsumerWidget {
  const SavingsPlanBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppRefresh(
      onRefresh: () async {
        refreshSavings(ref);
        await Future.wait([
          ref.read(savingsOverviewProvider.future),
          ref.read(recurringCostsProvider.future),
        ]).catchError((_) => <Object>[]);
      },
      child: ListView(
        primary: true,
        // The bottom inset clears the Add cost button.
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s8, AppSpace.gutter, AppSpace.s16 + AppSpace.fabInset),
        children: const [
          TargetSection(),
          SizedBox(height: AppSpace.sectionGap),
          CostsSection(),
          SizedBox(height: AppSpace.s8),
          // The way into Penny comes last (spec §4.1).
          _WhereToCut(),
        ],
      ),
    );
  }
}

/// The question Penny answers from the savings block of her snapshot.
const whereToCutQuestion = 'Where should I cut?';

/// Opens Penny with the question waiting in the input box (item 8). The
/// user still sends it, so a free account meets the paywall in chat, as
/// for any other question.
class _WhereToCut extends ConsumerWidget {
  const _WhereToCut();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ActionChip(
        key: const Key('where-to-cut'),
        avatar: const Icon(Icons.chat_bubble_outline, size: 18),
        label: const Text('$whereToCutQuestion Ask Penny'),
        onPressed: () => askPenny(context, ref, whereToCutQuestion),
      ),
    );
  }
}
