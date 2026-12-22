import 'package:flutter_riverpod/flutter_riverpod.dart';

/// DEC-024's silent-control flag. On by default: a persisted log-spend from
/// Home buzzes once. The control arm overrides it to false, so the same flow
/// runs without the haptic.
final homeLogHapticProvider = Provider<bool>((ref) => true);
