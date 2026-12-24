import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/auth/auth_controller.dart';
import 'core/auth/auth_state.dart';
import 'core/auth/background_lock_timer.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_provider.dart';
import 'features/detection/services/detection_setup_service.dart';
import 'features/detection/services/notification_capture_service.dart';

class PiggybankApp extends ConsumerStatefulWidget {
  const PiggybankApp({super.key});

  @override
  ConsumerState<PiggybankApp> createState() => _PiggybankAppState();
}

class _PiggybankAppState extends ConsumerState<PiggybankApp> with WidgetsBindingObserver {
  Timer? _detectionFlushTimer;
  final _backgroundLockTimer = BackgroundLockTimer();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Notification/email detection (plan §3, Phase D): flush the native
    // notification queue on launch, on every resume, and on a 15-minute
    // foreground timer — see NotificationCaptureService's doc comment for
    // why this isn't a true background WorkManager task.
    _flushDetectionQueue();
    _detectionFlushTimer = Timer.periodic(const Duration(minutes: 15), (_) => _flushDetectionQueue());
  }

  @override
  void dispose() {
    _detectionFlushTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _flushDetectionQueue();
      _syncDetectionAllowlist();
      // Access is granted in system settings, so re-check Home's banner on return.
      ref.invalidate(captureProblemProvider);
      if (_backgroundLockTimer.onResumed()) {
        unawaited(ref.read(authControllerProvider.notifier).lockApp());
      }
    } else if (state == AppLifecycleState.paused) {
      _backgroundLockTimer.onPaused();
    }
  }

  void _flushDetectionQueue() {
    // Only for a signed-in user with current consents: the native queue is
    // owner-bound (F-02), so a stale or other-user queue never uploads.
    // Fire-and-forget: a failed upload leaves items queued natively for the
    // next attempt (NotificationCaptureService.flush treats ApiError this way).
    final auth = ref.read(authControllerProvider);
    final userId = auth.user?.id;
    if (!auth.isAuthenticated || auth.consentsRequired || userId == null) return;
    unawaited(ref.read(notificationCaptureServiceProvider).flush(signedInUserId: userId));
  }

  void _syncDetectionAllowlist() {
    // Only once signed in: on launch the session is still being restored, and
    // a request without an access token would trigger a second token refresh.
    // The auth listener in [build] syncs as soon as the session is ready.
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated || auth.consentsRequired) return;
    // A reinstall wipes the native allowlist; without this it only came
    // back when the Detection settings screen was opened.
    unawaited(ref.read(detectionSetupServiceProvider).syncAllowlist());
  }

  @override
  Widget build(BuildContext context) {
    // Sign-in (or consent accepted) is the moment queued items become
    // uploadable under the new owner, so flush then, not only on resume.
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next.isAuthenticated && !next.consentsRequired && next.user?.id != previous?.user?.id) {
        // The owner change wiped the native allowlist (F-02), so re-sync it too.
        _syncDetectionAllowlist();
        _flushDetectionQueue();
      }
    });
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'Piggybank',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final clampedScaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 2.0);
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: clampedScaler),
          child: child!,
        );
      },
    );
  }
}
