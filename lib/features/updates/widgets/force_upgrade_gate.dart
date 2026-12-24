import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/force_upgrade_provider.dart';
import '../screens/force_upgrade_screen.dart';

/// Shows [child] (the app) unless this build is below the backend's
/// `min_supported_build`. Then the app is replaced outright by
/// [ForceUpgradeScreen], so no route is left to go back to.
class ForceUpgradeGate extends ConsumerWidget {
  const ForceUpgradeGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(forceUpgradeProvider).valueOrNull;
    if (blocked != null) return ForceUpgradeScreen(installed: blocked);
    return child;
  }
}
