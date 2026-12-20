import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:piggybank/core/api/api_client.dart';
import 'package:piggybank/core/auth/auth_api.dart';
import 'package:piggybank/core/auth/auth_controller.dart';
import 'package:piggybank/core/auth/auth_state.dart';
import 'package:piggybank/core/auth/onboarding_store.dart';
import 'package:piggybank/core/auth/secure_storage.dart';
import 'package:piggybank/core/auth/user.dart';
import 'package:piggybank/core/theme/app_tokens.dart';
import 'package:piggybank/core/theme/shared_preferences_provider.dart';
import 'package:piggybank/features/auth/screens/lock_screen.dart';
import 'package:piggybank/features/settings/data/security_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockAuthApi extends Mock implements AuthApi {}

class MockSecureStorage extends Mock implements SecureStorage {}

class MockLocalAuthentication extends Mock implements LocalAuthentication {}

class MockOnboardingStore extends Mock implements OnboardingStore {}

class FakeAuthenticationOptions extends Fake implements AuthenticationOptions {}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.responses);
  final List<ResponseBody Function()> responses;
  int callCount = 0;
  final requestLog = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requestLog.add(options);
    final index = callCount < responses.length ? callCount : responses.length - 1;
    callCount++;
    return responses[index]();
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _empty(int status) => ResponseBody.fromString('', status);

void main() {
  setUpAll(() {
    registerFallbackValue(FakeAuthenticationOptions());
  });

  late MockAuthApi mockAuthApi;
  late MockSecureStorage mockSecureStorage;
  late MockLocalAuthentication mockLocalAuth;
  late MockOnboardingStore mockOnboardingStore;
  late AuthController authController;
  late SharedPreferences prefs;

  setUp(() async {
    mockAuthApi = MockAuthApi();
    mockSecureStorage = MockSecureStorage();
    mockLocalAuth = MockLocalAuthentication();
    mockOnboardingStore = MockOnboardingStore();
    when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => null);
    when(() => mockSecureStorage.readBiometricRefreshToken()).thenAnswer((_) async => null);
    when(() => mockSecureStorage.clearBiometricRefreshToken()).thenAnswer((_) async {});
    when(() => mockOnboardingStore.isPending(any())).thenReturn(false);
    // Default: one fingerprint enrolled, so the biometric prompt is offered.
    when(() => mockLocalAuth.getAvailableBiometrics()).thenAnswer((_) async => [BiometricType.fingerprint]);

    authController = AuthController(
      authApi: mockAuthApi,
      secureStorage: mockSecureStorage,
      localAuth: mockLocalAuth,
      onboardingStore: mockOnboardingStore,
    );
    await Future<void>.delayed(Duration.zero);

    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Widget buildScreen({required _FakeAdapter adapter}) {
    final client = ApiClient(
      baseUrl: 'https://api.test',
      getAccessToken: () => 'token',
      refreshAccessToken: () async => false,
      onSessionExpired: () {},
    );
    client.dio.httpClientAdapter = adapter;

    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authControllerProvider.overrideWith((ref) => authController),
        securityApiProvider.overrideWithValue(SecurityApi(client)),
      ],
      child: const MaterialApp(home: LockScreen()),
    );
  }

  group('LockScreen', () {
    testWidgets('biometric enabled + PIN set: auto-prompts biometric, offers "Use PIN instead"', (tester) async {
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: true),
      );
      when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => true);
      when(() => mockLocalAuth.authenticate(
            localizedReason: any(named: 'localizedReason'),
            options: any(named: 'options'),
          )).thenAnswer((_) async => false); // user cancels

      await tester.pumpWidget(buildScreen(adapter: _FakeAdapter([])));
      await tester.pumpAndSettle();

      expect(find.text('Use PIN instead'), findsOneWidget);
      expect(authController.state.locked, true);
    });

    testWidgets('biometric on but none enrolled: goes straight to PIN entry, no prompt', (tester) async {
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: true),
      );
      when(() => mockLocalAuth.getAvailableBiometrics()).thenAnswer((_) async => []);

      await tester.pumpWidget(buildScreen(adapter: _FakeAdapter([])));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      verifyNever(() => mockLocalAuth.authenticate(
            localizedReason: any(named: 'localizedReason'),
            options: any(named: 'options'),
          ));
    });

    testWidgets('biometric disabled preference: goes straight to PIN entry, no biometric prompt', (tester) async {
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: true),
      );
      await prefs.setBool('biometric_enabled', false);

      await tester.pumpWidget(buildScreen(adapter: _FakeAdapter([])));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      verifyNever(() => mockLocalAuth.authenticate(
            localizedReason: any(named: 'localizedReason'),
            options: any(named: 'options'),
          ));
    });

    testWidgets('entering the correct PIN unlocks the app', (tester) async {
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: true),
      );
      await prefs.setBool('biometric_enabled', false);
      final adapter = _FakeAdapter([() => _empty(204)]);

      await tester.pumpWidget(buildScreen(adapter: adapter));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '1234');
      await tester.tap(find.text('Open Piggybank'));
      await tester.pumpAndSettle();

      expect(authController.state.locked, false);
      expect(adapter.requestLog.single.path, '/auth/pin/verify');
    });

    testWidgets('a wrong PIN shows an error and stays locked', (tester) async {
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: true),
      );
      await prefs.setBool('biometric_enabled', false);
      final adapter = _FakeAdapter([() => _empty(401)]);

      await tester.pumpWidget(buildScreen(adapter: adapter));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '0000');
      await tester.tap(find.text('Open Piggybank'));
      await tester.pumpAndSettle();

      expect(find.text('Incorrect PIN'), findsOneWidget);
      expect(authController.state.locked, true);
    });

    testWidgets('no biometric hardware and no PIN set: never silently unlocks', (tester) async {
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: false),
      );
      when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => false);
      when(() => mockLocalAuth.isDeviceSupported()).thenAnswer((_) async => false);

      await tester.pumpWidget(buildScreen(adapter: _FakeAdapter([])));
      await tester.pumpAndSettle();

      expect(authController.state.locked, true);
      expect(find.text('Use PIN instead'), findsNothing); // no PIN to fall back to
      expect(find.byType(TextField), findsNothing); // and no PIN entry shown either
    });

    testWidgets('no biometric hardware and no PIN set: "Log out" is available and works', (tester) async {
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: false),
      );
      when(() => mockLocalAuth.canCheckBiometrics).thenAnswer((_) async => false);
      when(() => mockLocalAuth.isDeviceSupported()).thenAnswer((_) async => false);
      when(() => mockSecureStorage.readRefreshToken()).thenAnswer((_) async => 'refresh');
      when(() => mockSecureStorage.clearRefreshToken()).thenAnswer((_) async {});
      when(() => mockAuthApi.logout(any())).thenAnswer((_) async {});

      await tester.pumpWidget(buildScreen(adapter: _FakeAdapter([])));
      await tester.pumpAndSettle();

      expect(find.text('Log out'), findsOneWidget);
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();

      expect(authController.state.isAuthenticated, false);
    });

    testWidgets('PIN entry state: "Log out" is available alongside PIN entry', (tester) async {
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: true),
      );
      await prefs.setBool('biometric_enabled', false);

      await tester.pumpWidget(buildScreen(adapter: _FakeAdapter([])));
      await tester.pumpAndSettle();

      expect(find.text('Log out'), findsOneWidget);
    });
  });

  group('Lock look (M33, M34)', () {
    const pinUser = User(id: 'u1', email: 'a@b.com', fullName: null, role: 'user', isActive: true, hasPin: true);

    Color boxColour(WidgetTester tester) =>
        (tester.widget<Container>(find.byKey(const Key('pin-box-0'))).decoration! as BoxDecoration).border!.top.color;

    List<Object?> recordHaptics(WidgetTester tester) {
      final haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      return haptics;
    }

    testWidgets('a wrong PIN turns the dots danger for 600 ms, with no haptic', (tester) async {
      final haptics = recordHaptics(tester);
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: pinUser,
      );
      await prefs.setBool('biometric_enabled', false);
      await tester.pumpWidget(buildScreen(adapter: _FakeAdapter([() => _empty(401)])));
      await tester.pumpAndSettle();
      expect(boxColour(tester), AppTokens.light.outline);

      await tester.enterText(find.byType(TextField), '0000');
      await tester.tap(find.text('Open Piggybank'));
      for (var i = 0; i < 20 && find.text('Incorrect PIN').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(boxColour(tester), AppTokens.light.danger);
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      expect(boxColour(tester), AppTokens.light.outline);
      expect(find.text('Incorrect PIN'), findsOneWidget);
      expect(haptics, isEmpty);
    });

    testWidgets('unlocking with the right PIN gives one light tap', (tester) async {
      final haptics = recordHaptics(tester);
      authController.state = const AuthState(
        status: AuthStatus.authenticated,
        accessToken: 'token',
        locked: true,
        user: pinUser,
      );
      await prefs.setBool('biometric_enabled', false);
      await tester.pumpWidget(buildScreen(adapter: _FakeAdapter([() => _empty(204)])));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '1234');
      await tester.tap(find.text('Open Piggybank'));
      await tester.pumpAndSettle();
      expect(authController.state.locked, false);
      expect(haptics, ['HapticFeedbackType.lightImpact']);
    });
  });
}
