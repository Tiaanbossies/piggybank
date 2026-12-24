import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';

import 'package:piggybank/core/api/api_error.dart';
import 'package:piggybank/core/auth/auth_api.dart';
import 'package:piggybank/core/auth/auth_controller.dart';
import 'package:piggybank/core/auth/onboarding_store.dart';
import 'package:piggybank/core/auth/secure_storage.dart';
import 'package:piggybank/core/auth/user.dart';
import 'package:piggybank/core/consents/consent_models.dart';
import 'package:piggybank/features/settings/data/security_api.dart';

class MockAuthApi extends Mock implements AuthApi {}

class MockSecureStorage extends Mock implements SecureStorage {}

class MockLocalAuthentication extends Mock implements LocalAuthentication {}

class MockSecurityApi extends Mock implements SecurityApi {}

class MockOnboardingStore extends Mock implements OnboardingStore {}

class FakeUser extends Fake implements User {
  @override
  final String id = 'user123';

  @override
  final String email = 'test@example.com';

  @override
  final String? fullName = 'Test User';

  @override
  final bool hasPin = false;
}

class FakeUserWithPin extends Fake implements User {
  @override
  final String id = 'user123';

  @override
  final String email = 'test@example.com';

  @override
  final String? fullName = 'Test User';

  @override
  final bool hasPin = true;
}

class FakeAuthenticationOptions extends Fake implements AuthenticationOptions {}

void main() {
  group('AuthController', () {
    late MockAuthApi mockAuthApi;
    late MockSecureStorage mockSecureStorage;
    late MockLocalAuthentication mockLocalAuth;
    late MockOnboardingStore mockOnboardingStore;
    late AuthController authController;

    setUpAll(() {
      registerFallbackValue(FakeAuthenticationOptions());
    });

    setUp(() {
      mockAuthApi = MockAuthApi();
      mockSecureStorage = MockSecureStorage();
      mockLocalAuth = MockLocalAuthentication();
      mockOnboardingStore = MockOnboardingStore();

      // Set default mock behavior for restoreSession to return null (no stored token)
      when(() => mockSecureStorage.readRefreshToken())
          .thenAnswer((_) async => null);
      // No kept fingerprint session unless a test says so (QA A5).
      when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => null);
      when(() => mockSecureStorage.clearBiometricRefreshToken()).thenAnswer((_) async {});
      when(() => mockSecureStorage.writeBiometricRefreshToken(any())).thenAnswer((_) async {});
      // Default: one fingerprint enrolled, so the existing lock tests still lock.
      when(() => mockLocalAuth.getAvailableBiometrics()).thenAnswer((_) async => [BiometricType.fingerprint]);

      // Default: nothing required, so existing login/register/restore tests
      // (which don't assert on consentsRequired) keep passing unchanged.
      when(() => mockAuthApi.requiredConsents(any())).thenAnswer((_) async => const []);
      when(() => mockAuthApi.acceptedConsents(any())).thenAnswer((_) async => const []);

      // Default: no pending onboarding flag, so existing login/register/restore
      // tests (which don't assert on onboardingRequired) keep passing unchanged.
      when(() => mockOnboardingStore.isPending(any())).thenReturn(false);
      when(() => mockOnboardingStore.markPending(any())).thenAnswer((_) async {});
      when(() => mockOnboardingStore.clearPending(any())).thenAnswer((_) async {});

      authController = AuthController(
        authApi: mockAuthApi,
        secureStorage: mockSecureStorage,
        localAuth: mockLocalAuth,
        onboardingStore: mockOnboardingStore,
      );
    });

    group('login', () {
      test('successful login stores refresh token and updates state', () async {
        const email = 'test@example.com';
        const password = 'password123';
        const tokenPair = TokenPair(
          accessToken: 'access_token_123',
          refreshToken: 'refresh_token_456',
        );
        final user = FakeUser();

        when(() => mockAuthApi.login(email: email, password: password))
            .thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken('refresh_token_456'))
            .thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123'))
            .thenAnswer((_) async => user);

        await authController.login(email: email, password: password);

        verify(() => mockAuthApi.login(email: email, password: password)).called(1);
        verify(() => mockSecureStorage.writeRefreshToken('refresh_token_456')).called(1);
        verify(() => mockAuthApi.me('access_token_123')).called(1);
        expect(authController.state.isAuthenticated, true);
        expect(authController.state.locked, false);
        expect(authController.state.accessToken, 'access_token_123');
      });

      test('login with invalid credentials throws ApiError', () async {
        const email = 'bad@example.com';
        const password = 'wrong';

        when(() => mockAuthApi.login(email: email, password: password))
            .thenThrow(const ApiError(statusCode: 401, message: 'Invalid credentials'));

        expect(
          () => authController.login(email: email, password: password),
          throwsA(isA<ApiError>()),
        );
        expect(authController.state.isAuthenticated, false);
      });
    });

    group('refresh token', () {
      test('successful refresh updates access token', () async {
        const newTokenPair = TokenPair(
          accessToken: 'new_access_token',
          refreshToken: 'new_refresh_token',
        );

        when(() => mockSecureStorage.readRefreshToken())
            .thenAnswer((_) async => 'old_refresh_token');
        when(() => mockAuthApi.refresh('old_refresh_token'))
            .thenAnswer((_) async => newTokenPair);
        when(() => mockSecureStorage.writeRefreshToken('new_refresh_token'))
            .thenAnswer((_) async {});

        final result = await authController.refreshAccessToken();

        expect(result, true);
        expect(authController.state.accessToken, 'new_access_token');
      });

      test('refresh with null response clears session', () async {
        when(() => mockSecureStorage.readRefreshToken())
            .thenAnswer((_) async => 'expired_token');
        when(() => mockAuthApi.refresh('expired_token'))
            .thenAnswer((_) async => null);
        when(() => mockSecureStorage.clearRefreshToken())
            .thenAnswer((_) async {});

        final result = await authController.refreshAccessToken();

        expect(result, false);
        expect(authController.state.isAuthenticated, false);
      });

      test('refresh with no refresh token returns false', () async {
        when(() => mockSecureStorage.readRefreshToken())
            .thenAnswer((_) async => null);

        final result = await authController.refreshAccessToken();

        expect(result, false);
      });
    });

    group('session restore', () {
      test('restoreSession with valid refresh token authenticates', () async {
        const tokenPair = TokenPair(
          accessToken: 'restored_access_token',
          refreshToken: 'restored_refresh_token',
        );
        final user = FakeUser();

        when(() => mockSecureStorage.readRefreshToken())
            .thenAnswer((_) async => 'valid_refresh_token');
        when(() => mockAuthApi.refresh('valid_refresh_token'))
            .thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken('restored_refresh_token'))
            .thenAnswer((_) async {});
        when(() => mockAuthApi.me('restored_access_token'))
            .thenAnswer((_) async => user);

        final controller = AuthController(
          authApi: mockAuthApi,
          secureStorage: mockSecureStorage,
          localAuth: mockLocalAuth,
          onboardingStore: mockOnboardingStore,
        );

        await Future.delayed(const Duration(milliseconds: 100));

        expect(controller.state.isAuthenticated, true);
        expect(controller.state.locked, true);
      });

      test('restoreSession with no signal keeps the stored refresh token (F9)', () async {
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'valid_refresh_token');
        when(() => mockAuthApi.refresh('valid_refresh_token'))
            .thenThrow(const ApiError(statusCode: 0, message: 'Network error'));

        final controller = AuthController(
          authApi: mockAuthApi,
          secureStorage: mockSecureStorage,
          localAuth: mockLocalAuth,
          onboardingStore: mockOnboardingStore,
        );

        await Future.delayed(const Duration(milliseconds: 100));

        expect(controller.state.isAuthenticated, false);
        verifyNever(() => mockSecureStorage.clearRefreshToken());
      });

      test('a refresh during restoreSession shares its request, so the token is never sent twice', () async {
        // Rotation is single use: the server revokes the whole session when it
        // sees the same refresh token again.
        final reply = Completer<TokenPair?>();
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'stored_token');
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.refresh('stored_token')).thenAnswer((_) => reply.future);
        when(() => mockAuthApi.me('new_access')).thenAnswer((_) async => FakeUser());

        final controller = AuthController(
          authApi: mockAuthApi,
          secureStorage: mockSecureStorage,
          localAuth: mockLocalAuth,
          onboardingStore: mockOnboardingStore,
        );
        await pumpEventQueue();
        final early = controller.refreshAccessToken();
        await pumpEventQueue();
        reply.complete(const TokenPair(accessToken: 'new_access', refreshToken: 'new_refresh'));

        expect(await early, true);
        await pumpEventQueue();
        verify(() => mockAuthApi.refresh('stored_token')).called(1);
        verify(() => mockSecureStorage.writeRefreshToken('new_refresh')).called(1);
        expect(controller.state.isAuthenticated, true);
        expect(controller.state.accessToken, 'new_access');
      });

      test('a finished refresh is not reused by the next one', () async {
        var stored = 'token_1';
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => stored);
        when(() => mockSecureStorage.writeRefreshToken(any()))
            .thenAnswer((i) async => stored = i.positionalArguments.single as String);
        when(() => mockAuthApi.refresh('token_1'))
            .thenAnswer((_) async => const TokenPair(accessToken: 'access_2', refreshToken: 'token_2'));
        when(() => mockAuthApi.refresh('token_2'))
            .thenAnswer((_) async => const TokenPair(accessToken: 'access_3', refreshToken: 'token_3'));

        expect(await authController.refreshAccessToken(), true);
        expect(await authController.refreshAccessToken(), true);
        expect(stored, 'token_3');
        expect(authController.state.accessToken, 'access_3');
      });

      test('a failed refresh does not block the next one', () async {
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'token_1');
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.refresh('token_1'))
            .thenAnswer((_) async => throw const ApiError(statusCode: 0, message: 'Network error'));
        await expectLater(authController.refreshAccessToken(), throwsA(isA<ApiError>()));

        when(() => mockAuthApi.refresh('token_1'))
            .thenAnswer((_) async => const TokenPair(accessToken: 'access_2', refreshToken: 'token_2'));
        expect(await authController.refreshAccessToken(), true);
      });

      test('restoreSession with no refresh token remains unauthenticated', () async {
        when(() => mockSecureStorage.readRefreshToken())
            .thenAnswer((_) async => null);

        final controller = AuthController(
          authApi: mockAuthApi,
          secureStorage: mockSecureStorage,
          localAuth: mockLocalAuth,
          onboardingStore: mockOnboardingStore,
        );

        await Future.delayed(const Duration(milliseconds: 100));

        expect(controller.state.isAuthenticated, false);
      });
    });

    group('biometric authentication', () {
      test('unlockWithBiometrics succeeds and clears lock flag', () async {
        authController.state = authController.state.copyWith(locked: true);
        expect(authController.state.locked, true);

        when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => true);
        when(() => mockLocalAuth.authenticate(
          localizedReason: 'Open Piggybank',
          options: any(named: 'options'),
        )).thenAnswer((_) async => true);

        final result = await authController.unlockWithBiometrics();

        expect(result, true);
        expect(authController.state.locked, false);
      });

      test('unlockWithBiometrics does NOT silently unlock when no biometric hardware exists', () async {
        // Regression test: this previously auto-unlocked with no auth check at
        // all whenever canCheckBiometrics/isDeviceSupported were both false —
        // any device without biometric hardware was unlockable by anyone.
        authController.state = authController.state.copyWith(locked: true);

        when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => false);
        when(() => mockLocalAuth.isDeviceSupported()).thenAnswer((_) async => false);

        final result = await authController.unlockWithBiometrics();

        expect(result, false);
        expect(authController.state.locked, true);
      });
    });

    group('unlockWithPin', () {
      late MockSecurityApi mockSecurityApi;

      setUp(() {
        mockSecurityApi = MockSecurityApi();
      });

      test('a correct PIN clears the lock flag', () async {
        authController.state = authController.state.copyWith(locked: true);
        when(() => mockSecurityApi.verifyPin('1234')).thenAnswer((_) async {});

        final result = await authController.unlockWithPin('1234', verifyPin: mockSecurityApi.verifyPin);

        expect(result, true);
        expect(authController.state.locked, false);
      });

      test('a wrong PIN (401) leaves the app locked and returns false', () async {
        authController.state = authController.state.copyWith(locked: true);
        when(() => mockSecurityApi.verifyPin('0000'))
            .thenThrow(const ApiError(statusCode: 401, message: 'invalid pin'));

        final result = await authController.unlockWithPin('0000', verifyPin: mockSecurityApi.verifyPin);

        expect(result, false);
        expect(authController.state.locked, true);
      });
    });

    group('refreshUser', () {
      test('re-fetches /me and replaces state.user', () async {
        const email = 'test@example.com';
        const password = 'password123';
        const tokenPair = TokenPair(accessToken: 'access_token_123', refreshToken: 'refresh_token_456');
        when(() => mockAuthApi.login(email: email, password: password)).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUser());
        await authController.login(email: email, password: password);
        expect(authController.state.user?.hasPin, false);

        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUserWithPin());

        await authController.refreshUser();

        expect(authController.state.user?.hasPin, true);
      });

      test('is a no-op when there is no access token', () async {
        await authController.refreshUser();

        verifyNever(() => mockAuthApi.me(any()));
      });
    });

    group('lock on relaunch', () {
      const tokenPair = TokenPair(accessToken: 'access', refreshToken: 'refresh');

      /// Restores a stored session for [user] and waits for the controller to settle.
      Future<AuthController> restoredWith({required User user, required bool biometricPreferred}) async {
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'refresh');
        when(() => mockAuthApi.refresh('refresh')).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access')).thenAnswer((_) async => user);
        final controller = AuthController(
          authApi: mockAuthApi,
          secureStorage: mockSecureStorage,
          localAuth: mockLocalAuth,
          onboardingStore: mockOnboardingStore,
          biometricPreferred: () => biometricPreferred,
        );
        for (var i = 0; i < 20 && !controller.state.isAuthenticated; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        return controller;
      }

      test('no biometric enrolled and no PIN: opens unlocked instead of a dead-end lock', () async {
        when(() => mockLocalAuth.getAvailableBiometrics()).thenAnswer((_) async => []);

        final controller = await restoredWith(user: FakeUser(), biometricPreferred: true);

        expect(controller.state.isAuthenticated, true);
        expect(controller.state.locked, false);
      });

      test('no biometric enrolled but a PIN is set: locked, so the PIN can unlock it', () async {
        when(() => mockLocalAuth.getAvailableBiometrics()).thenAnswer((_) async => []);

        final controller = await restoredWith(user: FakeUserWithPin(), biometricPreferred: true);

        expect(controller.state.locked, true);
      });

      test('biometric enrolled and switched on: locked', () async {
        final controller = await restoredWith(user: FakeUser(), biometricPreferred: true);

        expect(controller.state.locked, true);
      });

      test('biometric enrolled but switched off, no PIN: opens unlocked', () async {
        final controller = await restoredWith(user: FakeUser(), biometricPreferred: false);

        expect(controller.state.locked, false);
      });

      test('unlockWithBiometrics does not prompt when nothing is enrolled', () async {
        when(() => mockLocalAuth.getAvailableBiometrics()).thenAnswer((_) async => []);

        final result = await authController.unlockWithBiometrics();

        expect(result, false);
        verifyNever(() => mockLocalAuth.authenticate(
              localizedReason: any(named: 'localizedReason'),
              options: any(named: 'options'),
            ));
      });
    });

    group('lockApp', () {
      test('sets the lock flag when authenticated', () async {
        const email = 'test@example.com';
        const password = 'password123';
        const tokenPair = TokenPair(accessToken: 'token', refreshToken: 'refresh');
        when(() => mockAuthApi.login(email: email, password: password)).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('token')).thenAnswer((_) async => FakeUser());
        await authController.login(email: email, password: password);
        expect(authController.state.locked, false);

        await authController.lockApp();

        expect(authController.state.locked, true);
      });

      test('is a no-op when not authenticated', () async {
        expect(authController.state.isAuthenticated, false);

        await authController.lockApp();

        expect(authController.state.locked, false);
      });
    });

    group('logout', () {
      test('logout clears refresh token and unauthenticates', () async {
        const email = 'test@example.com';
        const password = 'pass';
        const tokenPair = TokenPair(accessToken: 'token', refreshToken: 'refresh');
        final user = FakeUser();

        when(() => mockAuthApi.login(email: email, password: password))
            .thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken('refresh'))
            .thenAnswer((_) async {});
        when(() => mockAuthApi.me('token'))
            .thenAnswer((_) async => user);
        when(() => mockSecureStorage.readRefreshToken())
            .thenAnswer((_) async => 'refresh');
        when(() => mockAuthApi.logout('refresh'))
            .thenAnswer((_) async {});
        when(() => mockSecureStorage.clearRefreshToken())
            .thenAnswer((_) async {});

        await authController.login(email: email, password: password);
        expect(authController.state.isAuthenticated, true);

        await authController.logout();

        verify(() => mockAuthApi.logout('refresh')).called(1);
        verify(() => mockSecureStorage.clearRefreshToken()).called(1);
        expect(authController.state.isAuthenticated, false);
      });
    });

    group('biometric login after log out (QA A5)', () {
      const tokenPair = TokenPair(accessToken: 'token', refreshToken: 'refresh');

      Future<void> signIn() async {
        when(() => mockAuthApi.login(email: any(named: 'email'), password: any(named: 'password')))
            .thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me(any())).thenAnswer((_) async => FakeUser());
        when(() => mockOnboardingStore.isPending(any())).thenReturn(false);
        await authController.login(email: 'a@b.co', password: 'pw');
      }

      test('log out keeping the fingerprint moves the session instead of revoking it', () async {
        await signIn();
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'refresh');
        when(() => mockSecureStorage.clearRefreshToken()).thenAnswer((_) async {});
        when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => true);

        await authController.logout(keepBiometricLogin: true);

        verify(() => mockSecureStorage.writeBiometricRefreshToken('refresh')).called(1);
        verify(() => mockSecureStorage.clearRefreshToken()).called(1);
        verifyNever(() => mockAuthApi.logout(any()));
        expect(authController.state.isAuthenticated, false);
        expect(authController.state.biometricLoginAvailable, true);
      });

      test('without biometric hardware it is a normal log out', () async {
        await signIn();
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'refresh');
        when(() => mockSecureStorage.clearRefreshToken()).thenAnswer((_) async {});
        when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => false);
        when(() => mockLocalAuth.isDeviceSupported()).thenAnswer((_) async => false);
        when(() => mockAuthApi.logout('refresh')).thenAnswer((_) async {});

        await authController.logout(keepBiometricLogin: true);

        verify(() => mockAuthApi.logout('refresh')).called(1);
        expect(authController.state.biometricLoginAvailable, false);
      });

      test('a cold start with only a kept session offers the fingerprint', () async {
        when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => 'kept');
        final controller = AuthController(
          authApi: mockAuthApi,
          secureStorage: mockSecureStorage,
          localAuth: mockLocalAuth,
          onboardingStore: mockOnboardingStore,
        );
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.isAuthenticated, false);
        expect(controller.state.biometricLoginAvailable, true);
      });

      test('the fingerprint signs straight in, unlocked', () async {
        when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => 'kept');
        when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => true);
        when(() => mockLocalAuth.authenticate(
              localizedReason: any(named: 'localizedReason'),
              options: any(named: 'options'),
            )).thenAnswer((_) async => true);
        when(() => mockAuthApi.refresh('kept')).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken('refresh')).thenAnswer((_) async {});
        when(() => mockAuthApi.me('token')).thenAnswer((_) async => FakeUser());
        when(() => mockOnboardingStore.isPending(any())).thenReturn(false);

        expect(await authController.loginWithBiometrics(), true);
        expect(authController.state.isAuthenticated, true);
        expect(authController.state.locked, false);
        verify(() => mockSecureStorage.clearBiometricRefreshToken()).called(1);
      });

      test('a cancelled fingerprint check keeps the session for next time', () async {
        when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => 'kept');
        when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => true);
        when(() => mockLocalAuth.authenticate(
              localizedReason: any(named: 'localizedReason'),
              options: any(named: 'options'),
            )).thenAnswer((_) async => false);

        expect(await authController.loginWithBiometrics(), false);
        verifyNever(() => mockAuthApi.refresh(any()));
        verifyNever(() => mockSecureStorage.clearBiometricRefreshToken());
      });

      test('an expired kept session is dropped', () async {
        when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => 'kept');
        when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => true);
        when(() => mockLocalAuth.authenticate(
              localizedReason: any(named: 'localizedReason'),
              options: any(named: 'options'),
            )).thenAnswer((_) async => true);
        when(() => mockAuthApi.refresh('kept')).thenAnswer((_) async => null);

        expect(await authController.loginWithBiometrics(), false);
        verify(() => mockSecureStorage.clearBiometricRefreshToken()).called(1);
        expect(authController.state.biometricLoginAvailable, false);
      });

      test('a password login retires a kept session', () async {
        when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => 'kept');
        when(() => mockAuthApi.logout('kept')).thenAnswer((_) async {});
        when(() => mockAuthApi.refresh('refresh')).thenAnswer((_) async => tokenPair);
        await signIn();
        verify(() => mockAuthApi.logout('kept')).called(1);
        verify(() => mockSecureStorage.clearBiometricRefreshToken()).called(1);
      });

      test('the right password works first time after a normal log out', () async {
        // Like the backend: revoking any session rejects every access token
        // issued before it, while refresh tokens keep working.
        var tokenVersion = 0;
        String? stored;
        String? kept;
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => stored);
        when(() => mockSecureStorage.writeRefreshToken(any()))
            .thenAnswer((i) async => stored = i.positionalArguments.single as String);
        when(() => mockSecureStorage.clearRefreshToken()).thenAnswer((_) async => stored = null);
        when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => kept);
        when(() => mockSecureStorage.writeBiometricRefreshToken(any()))
            .thenAnswer((i) async => kept = i.positionalArguments.single as String);
        when(() => mockSecureStorage.clearBiometricRefreshToken()).thenAnswer((_) async => kept = null);
        when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => true);

        var logins = 0;
        when(() => mockAuthApi.login(email: any(named: 'email'), password: any(named: 'password')))
            .thenAnswer((_) async {
          logins++;
          return TokenPair(accessToken: 'v$tokenVersion', refreshToken: 'login$logins');
        });
        when(() => mockAuthApi.logout(any())).thenAnswer((_) async => tokenVersion++);
        when(() => mockAuthApi.refresh(any())).thenAnswer((i) async =>
            TokenPair(accessToken: 'v$tokenVersion', refreshToken: '${i.positionalArguments.single}-rotated'));
        when(() => mockAuthApi.me(any())).thenAnswer((i) async {
          if (i.positionalArguments.single != 'v$tokenVersion') {
            throw const ApiError(statusCode: 401, message: 'not authenticated');
          }
          return FakeUser();
        });

        await authController.login(email: 'a@b.co', password: 'pw');
        await authController.logout(keepBiometricLogin: true);
        expect(kept, 'login1');

        await authController.login(email: 'a@b.co', password: 'pw');

        expect(authController.state.isAuthenticated, true);
        expect(authController.state.accessToken, 'v1');
        expect(stored, 'login2-rotated');
        expect(kept, isNull);
        verify(() => mockAuthApi.logout('login1')).called(1);
      });

      test('a wrong password leaves the kept fingerprint session alone', () async {
        when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => 'kept');
        when(() => mockAuthApi.login(email: any(named: 'email'), password: any(named: 'password')))
            .thenThrow(const ApiError(statusCode: 401, message: 'invalid credentials'));

        await expectLater(
          authController.login(email: 'a@b.co', password: 'wrong'),
          throwsA(isA<ApiError>()),
        );

        verifyNever(() => mockAuthApi.logout(any()));
        verifyNever(() => mockSecureStorage.clearBiometricRefreshToken());
      });

      test('a login with no kept session makes no extra refresh', () async {
        await signIn();
        verifyNever(() => mockAuthApi.refresh(any()));
      });
    });

    group('consents', () {
      const email = 'test@example.com';
      const password = 'password123';
      const tokenPair = TokenPair(accessToken: 'access_token_123', refreshToken: 'refresh_token_456');

      setUp(() {
        when(() => mockAuthApi.login(email: email, password: password)).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUser());
      });

      test('outstanding consents sets consentsRequired true', () async {
        when(() => mockAuthApi.requiredConsents('access_token_123')).thenAnswer(
          (_) async => const [RequiredDocument(documentType: 'privacy_policy', documentVersion: '1.0')],
        );
        when(() => mockAuthApi.acceptedConsents('access_token_123')).thenAnswer((_) async => const []);

        await authController.login(email: email, password: password);

        expect(authController.state.consentsRequired, true);
      });

      test('all accepted sets consentsRequired false', () async {
        when(() => mockAuthApi.requiredConsents('access_token_123')).thenAnswer(
          (_) async => const [RequiredDocument(documentType: 'privacy_policy', documentVersion: '1.0')],
        );
        when(() => mockAuthApi.acceptedConsents('access_token_123')).thenAnswer(
          (_) async => [
            ConsentRecord(
              id: 'c1',
              documentType: 'privacy_policy',
              documentVersion: '1.0',
              acceptedAt: DateTime.utc(2026),
            ),
          ],
        );

        await authController.login(email: email, password: password);

        expect(authController.state.consentsRequired, false);
      });

      test('a transient fetch failure fails open (does not block login)', () async {
        when(() => mockAuthApi.requiredConsents('access_token_123')).thenThrow(
          const ApiError(statusCode: 0, message: 'Network error'),
        );

        await authController.login(email: email, password: password);

        expect(authController.state.isAuthenticated, true);
        expect(authController.state.consentsRequired, false);
      });
    });

    group('refreshConsentStatus / markConsentsRequired', () {
      const email = 'test@example.com';
      const password = 'password123';
      const tokenPair = TokenPair(accessToken: 'access_token_123', refreshToken: 'refresh_token_456');

      setUp(() {
        when(() => mockAuthApi.login(email: email, password: password)).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUser());
      });

      test('refreshConsentStatus re-checks and clears the gate once everything is accepted', () async {
        when(() => mockAuthApi.requiredConsents('access_token_123')).thenAnswer(
          (_) async => const [RequiredDocument(documentType: 'privacy_policy', documentVersion: '1.0')],
        );
        when(() => mockAuthApi.acceptedConsents('access_token_123')).thenAnswer((_) async => const []);
        await authController.login(email: email, password: password);
        expect(authController.state.consentsRequired, true);

        when(() => mockAuthApi.acceptedConsents('access_token_123')).thenAnswer(
          (_) async => [
            ConsentRecord(
              id: 'c1',
              documentType: 'privacy_policy',
              documentVersion: '1.0',
              acceptedAt: DateTime.utc(2026),
            ),
          ],
        );

        await authController.refreshConsentStatus();

        expect(authController.state.consentsRequired, false);
      });

      test('refreshConsentStatus is a no-op when there is no access token', () async {
        await authController.refreshConsentStatus();

        verifyNever(() => mockAuthApi.requiredConsents(any()));
      });

      test('markConsentsRequired sets the gate when authenticated', () async {
        await authController.login(email: email, password: password);
        expect(authController.state.consentsRequired, false);

        authController.markConsentsRequired();

        expect(authController.state.consentsRequired, true);
      });

      test('markConsentsRequired is a no-op when not authenticated', () async {
        expect(authController.state.isAuthenticated, false);

        authController.markConsentsRequired();

        expect(authController.state.consentsRequired, false);
      });
    });

    group('onboarding', () {
      const email = 'test@example.com';
      const password = 'password123';
      const tokenPair = TokenPair(accessToken: 'access_token_123', refreshToken: 'refresh_token_456');

      test('register() marks the account pending and sets onboardingRequired true', () async {
        when(() => mockAuthApi.register(email: email, password: password, fullName: null))
            .thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUser());

        await authController.register(email: email, password: password);

        verify(() => mockOnboardingStore.markPending('user123')).called(1);
        expect(authController.state.onboardingRequired, true);
      });

      test('login() mirrors OnboardingStore.isPending — false for an ordinary account', () async {
        when(() => mockAuthApi.login(email: email, password: password)).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUser());
        when(() => mockOnboardingStore.isPending('user123')).thenReturn(false);

        await authController.login(email: email, password: password);

        expect(authController.state.onboardingRequired, false);
      });

      test('login() resumes an interrupted tour when a pending flag exists', () async {
        when(() => mockAuthApi.login(email: email, password: password)).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUser());
        when(() => mockOnboardingStore.isPending('user123')).thenReturn(true);

        await authController.login(email: email, password: password);

        expect(authController.state.onboardingRequired, true);
      });

      test('restoreSession() mirrors OnboardingStore.isPending the same way login() does', () async {
        when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'valid_refresh_token');
        when(() => mockAuthApi.refresh('valid_refresh_token')).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUser());
        when(() => mockOnboardingStore.isPending('user123')).thenReturn(true);

        final controller = AuthController(
          authApi: mockAuthApi,
          secureStorage: mockSecureStorage,
          localAuth: mockLocalAuth,
          onboardingStore: mockOnboardingStore,
        );

        await Future.delayed(const Duration(milliseconds: 100));

        expect(controller.state.onboardingRequired, true);
      });

      test('completeOnboarding() clears the flag on state and in the store', () async {
        when(() => mockAuthApi.login(email: email, password: password)).thenAnswer((_) async => tokenPair);
        when(() => mockSecureStorage.writeRefreshToken(any())).thenAnswer((_) async {});
        when(() => mockAuthApi.me('access_token_123')).thenAnswer((_) async => FakeUser());
        when(() => mockOnboardingStore.isPending('user123')).thenReturn(true);
        await authController.login(email: email, password: password);
        expect(authController.state.onboardingRequired, true);

        await authController.completeOnboarding();

        verify(() => mockOnboardingStore.clearPending('user123')).called(1);
        expect(authController.state.onboardingRequired, false);
      });

      test('completeOnboarding() is a no-op when not authenticated', () async {
        expect(authController.state.isAuthenticated, false);

        await authController.completeOnboarding();

        verifyNever(() => mockOnboardingStore.clearPending(any()));
      });
    });
  });
}
