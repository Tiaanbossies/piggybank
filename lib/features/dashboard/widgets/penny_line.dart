import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/mascot_moment.dart';
import '../providers/penny_provider.dart';

/// Penny's one line above Home's hero (Penny First). It shows the copy pinned
/// for the current tier, beside the illustration. The illustration is
/// decorative, so it is excluded from semantics and the line is read once.
///
/// It enters once (a fade, skipped under reduced motion), never loops, and
/// hides for the session when dismissed. It takes no button and no accent.
class PennyLineStrip extends ConsumerWidget {
  const PennyLineStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final penny = ref.watch(pennyProvider);
    if (penny == null || ref.watch(pennyDismissedProvider)) return const SizedBox.shrink();

    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Padding(
      key: const Key('penny-line'),
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Row(
        children: [
          // No key on purpose: a tier change swaps the pose without replaying
          // the one entrance.
          MascotMoment(
            asset: pennyAssets[penny.tier]!,
            size: 44,
            motion: MascotMotion.fadeIn,
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Text(
              penny.text,
              key: const Key('penny-line-text'),
              style: text.bodyMedium?.copyWith(color: t.ink),
            ),
          ),
          IconButton(
            key: const Key('penny-dismiss'),
            tooltip: 'Hide Penny for this session',
            icon: Icon(Icons.close, color: t.muted),
            onPressed: () => ref.read(pennyDismissedProvider.notifier).state = true,
          ),
        ],
      ),
    );
  }
}
