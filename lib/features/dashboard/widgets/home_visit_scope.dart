import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/observability/home_usage_counters.dart';

/// Counts one DEC-027 Home visit while [child] is mounted. Wrapped around
/// the Home tab in the router, so the screen itself stays unchanged.
class HomeVisitScope extends ConsumerStatefulWidget {
  const HomeVisitScope({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<HomeVisitScope> createState() => _HomeVisitScopeState();
}

class _HomeVisitScopeState extends ConsumerState<HomeVisitScope> {
  late final HomeUsageCounters _usage;

  @override
  void initState() {
    super.initState();
    _usage = ref.read(homeUsageCountersProvider)..homeOpened();
  }

  @override
  void dispose() {
    _usage.homeClosed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
