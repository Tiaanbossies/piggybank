import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';

import 'package:piggybank/core/api/api_error.dart';
import 'package:piggybank/core/auth/auth_api.dart';
import 'package:piggybank/core/auth/auth_controller.dart';
import 'package:piggybank/core/auth/onboarding_store.dart';
import 'package:piggybank/core/auth/secure_storage.dart';
import 'package:piggybank/core/auth/user.dart';

// F-02: the native notification queue is bound to the signed-in user. Sign-in
// binds that user's id; sign-out and session expiry unbind (null), which wipes it.

class _MockAuthApi extends Mock implements AuthApi {}

class _MockSecureStorage extends Mock implements SecureStorage {}

class _MockLocalAuth extends Mock implements LocalAuthentication {}

class _MockOnboardingStore extends Mock implements OnboardingStore {}

class _FakeUser extends Fake implements User {
  @override
  final String id = 'user-a';

  @override
  final String email = 'a@example.com';

  @override
  final String? fullName = 'A';

  @override
  final bool hasPin = false;
}

class _FakeAuthOptions extends Fake implements AuthenticationOptions {}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late _MockAuthApi api;
  late _MockSecureStorage storage;
  late _MockLocalAuth localAuth;
  late _MockOnboardingStore onboarding;
  late List<String?> bound;

  const tokens = TokenPair(accessToken: 'access-1', refreshToken: 'refresh-1');

  setUpAll(() => registerFallbackValue(_FakeAuthOptions()));

  setUp(() {
    api = _MockAuthApi();
    storage = _MockSecureStorage();
    localAuth = _MockLocalAuth();
    onboarding = _MockOnboardingStore();
    bound = [];

    when(() => storage.readRefreshToken()).thenAnswer((_) async => null);
    when(() => storage.readBiometricRefreshToken()).thenAnswer((_) async => null);
    when(() => storage.clearBiometricRefreshToken()).thenAnswer((_) async {});
    when(() => storage.writeRefreshToken(any())).thenAnswer((_) async {});
    when(() => storage.clearRefreshToken()).thenAnswer((_) async {});
    when(() => localAuth.getAvailableBiometrics()).thenAnswer((_) async => [BiometricType.fingerprint]);
    when(() => api.requiredConsents(any())).thenAnswer((_) async => const []);
    when(() => api.acceptedConsents(any())).thenAnswer((_) async => const []);
    when(() => api.logout(any())).thenAnswer((_) async {});
    when(() => api.me(any())).thenAnswer((_) async => _FakeUser());
    when(() => api.login(email: any(named: 'email'), password: any(named: 'password')))
        .thenAnswer((_) async => tokens);
    when(() => onboarding.isPending(any())).thenReturn(false);
    when(() => onboarding.markPending(any())).thenAnswer((_) async {});
    when(() => onboarding.clearPending(any())).thenAnswer((_) async {});
  });

  AuthController build({Future<void> Function(String?)? bind}) => AuthController(
        authApi: api,
        secureStorage: storage,
        localAuth: localAuth,
        onboardingStore: onboarding,
        bindNotificationOwner: bind ?? (id) async => bound.add(id),
      );

  test('sign-in binds the signed-in user as the queue owner', () async {
    final controller = build();
    await _settle();
    bound.clear();

    await controller.login(email: 'a@example.com', password: 'pw');

    expect(bound, ['user-a']);
  });

  test('a cold start with a kept session binds that user as the owner', () async {
    when(() => storage.readRefreshToken()).thenAnswer((_) async => 'refresh-1');
    when(() => api.refresh('refresh-1')).thenAnswer((_) async => tokens);

    final controller = build();
    await _settle();

    expect(bound.last, 'user-a');
    expect(controller.state.isAuthenticated, true);
  });

  test('sign-out unbinds the queue (null), which wipes it natively', () async {
    final controller = build();
    await _settle();
    await controller.login(email: 'a@example.com', password: 'pw');
    bound.clear();

    await controller.logout();

    expect(bound, [null]);
  });

  test('session expiry unbinds the queue (null)', () async {
    final controller = build();
    await _settle();
    await controller.login(email: 'a@example.com', password: 'pw');
    bound.clear();

    await controller.handleSessionExpired();

    expect(bound, [null]);
  });

  test('a failing native bind does not block sign-in (no native queue on this platform)', () async {
    final controller = build(bind: (_) async => throw const ApiError(statusCode: 0, message: 'no channel'));
    await _settle();

    await controller.login(email: 'a@example.com', password: 'pw');

    expect(controller.state.isAuthenticated, true);
  });
}
