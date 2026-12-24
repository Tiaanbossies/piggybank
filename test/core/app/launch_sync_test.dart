import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';

import 'package:piggybank/app.dart';
import 'package:piggybank/core/auth/auth_api.dart';
import 'package:piggybank/core/auth/auth_controller.dart';
import 'package:piggybank/core/auth/secure_storage.dart';
import 'package:piggybank/core/auth/user.dart';
import 'package:piggybank/core/theme/shared_preferences_provider.dart';
import 'package:piggybank/features/detection/services/detection_setup_service.dart';
import 'package:piggybank/features/detection/services/notification_capture_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAuthApi extends Mock implements AuthApi {}

class _MockSecureStorage extends Mock implements SecureStorage {}

class _MockLocalAuth extends Mock implements LocalAuthentication {}

class _MockSetup extends Mock implements DetectionSetupService {}

class _MockCapture extends Mock implements NotificationCaptureService {}

class _FakeUser extends Fake implements User {
  @override
  final String id = 'user123';
  @override
  final String email = 'test@example.com';
  @override
  final String? fullName = 'Test User';
  @override
  final bool hasPin = true; // Lands on /lock, so Home and its requests stay out of this test.
}

void main() {
  late _MockAuthApi api;
  late _MockSecureStorage storage;
  late _MockLocalAuth localAuth;
  late _MockSetup setup;
  late _MockCapture capture;

  setUp(() {
    api = _MockAuthApi();
    storage = _MockSecureStorage();
    localAuth = _MockLocalAuth();
    setup = _MockSetup();
    capture = _MockCapture();
    when(() => localAuth.getAvailableBiometrics()).thenAnswer((_) async => const []);
    when(() => localAuth.canCheckBiometrics).thenAnswer((_) async => false);
    when(() => localAuth.isDeviceSupported()).thenAnswer((_) async => false);
    when(() => storage.readBiometricRefreshToken()).thenAnswer((_) async => null);
    when(() => storage.writeRefreshToken(any())).thenAnswer((_) async {});
    when(() => api.requiredConsents(any())).thenAnswer((_) async => const []);
    when(() => api.acceptedConsents(any())).thenAnswer((_) async => const []);
    when(() => setup.syncAllowlist()).thenAnswer((_) async {});
    when(() => capture.flush(signedInUserId: any(named: 'signedInUserId'))).thenAnswer((_) async {});
  });

  Future<void> pumpApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authApiProvider.overrideWithValue(api),
        secureStorageProvider.overrideWithValue(storage),
        localAuthProvider.overrideWithValue(localAuth),
        detectionSetupServiceProvider.overrideWithValue(setup),
        notificationCaptureServiceProvider.overrideWithValue(capture),
      ],
      child: const PiggybankApp(),
    ));
    await tester.pump();
  }

  testWidgets('launch waits for the restored session before syncing the allowlist', (tester) async {
    // Syncing earlier sends a request with no access token; its 401 used to
    // trigger a second refresh that got the session revoked.
    final reply = Completer<TokenPair?>();
    when(() => storage.readRefreshToken()).thenAnswer((_) async => 'stored_token');
    when(() => api.refresh('stored_token')).thenAnswer((_) => reply.future);
    when(() => api.me('access')).thenAnswer((_) async => _FakeUser());

    await pumpApp(tester);
    verifyNever(() => setup.syncAllowlist());

    reply.complete(const TokenPair(accessToken: 'access', refreshToken: 'next'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    verify(() => setup.syncAllowlist()).called(1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a signed-out launch and resume never sync the allowlist', (tester) async {
    when(() => storage.readRefreshToken()).thenAnswer((_) async => null);

    await pumpApp(tester);
    await tester.pump(const Duration(seconds: 1));
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    verifyNever(() => setup.syncAllowlist());
    await tester.pumpWidget(const SizedBox());
  });
}
