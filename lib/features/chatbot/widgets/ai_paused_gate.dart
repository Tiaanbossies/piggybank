import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/remote_config.dart';
import '../../../core/config/remote_config_repository.dart';

/// Shows [child] while the backend's `ai_features_enabled` flag is on.
///
/// Loading, offline or a failed config read counts as on (see
/// [RemoteConfig.defaults]), so a flaky network never hides Penny. The backend
/// refuses model calls while AI is paused either way. This only changes what
/// is shown. It never reads or changes the subscription tier.
class AiPausedGate extends ConsumerWidget {
  const AiPausedGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(remoteConfigProvider).valueOrNull?.aiFeaturesEnabled ??
        RemoteConfig.defaults.aiFeaturesEnabled;
    if (enabled) return child;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Penny is taking a break right now. Your budgets, transactions and goals all still work.',
          key: const Key('ai-paused-message'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}
