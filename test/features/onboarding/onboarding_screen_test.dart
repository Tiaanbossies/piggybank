import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:piggybank/core/api/api_error.dart';
import 'package:piggybank/core/auth/auth_api.dart';
import 'package:piggybank/core/auth/auth_controller.dart';
import 'package:piggybank/core/auth/auth_state.dart';
import 'package:piggybank/core/auth/onboarding_store.dart';
import 'package:piggybank/core/auth/secure_storage.dart';
import 'package:piggybank/core/auth/user.dart';
import 'package:piggybank/core/format/money.dart';
import 'package:piggybank/features/budgets/data/budgets_api.dart';
import 'package:piggybank/features/budgets/models/budget.dart';
import 'package:piggybank/features/budgets/providers/budgets_provider.dart';
import 'package:piggybank/features/onboarding/screens/onboarding_screen.dart';
import 'package:piggybank/features/onboarding/widgets/penny_avatar.dart';
import 'package:piggybank/shared/widgets/mascot_moment.dart';

class MockAuthApi extends Mock implements AuthApi {}

class MockSecureStorage extends Mock implements SecureStorage {}

class MockLocalAuthentication extends Mock implements LocalAuthentication {}

class MockOnboardingStore extends Mock implements OnboardingStore {}

class MockBudgetsApi extends Mock implements BudgetsApi {}

const _user = User(id: 'u1', email: 'a@b.com', fullName: 'A B', role: 'user', isActive: true);

const _pageTitles = [
  "Hi, I'm Penny",
  'Your day at a glance',
  "You're all set",
  'One number for the month',
];

void main() {
  late MockOnboardingStore mockOnboardingStore;
  late MockBudgetsApi mockBudgets;
  late AuthController authController;

  setUp(() async {
    mockOnboardingStore = MockOnboardingStore();
    mockBudgets = MockBudgetsApi();
    when(() => mockOnboardingStore.isPending(any())).thenReturn(false);
    when(() => mockOnboardingStore.clearPending(any())).thenAnswer((_) async {});
    final mockSecureStorage = MockSecureStorage();
    when(mockSecureStorage.readRefreshToken).thenAnswer((_) async => null);
    when(mockSecureStorage.readBiometricRefreshToken).thenAnswer((_) async => null);

    authController = AuthController(
      authApi: MockAuthApi(),
      secureStorage: mockSecureStorage,
      localAuth: MockLocalAuthentication(),
      onboardingStore: mockOnboardingStore,
    );
    await Future<void>.delayed(Duration.zero);
    authController.state = const AuthState(
      status: AuthStatus.authenticated,
      accessToken: 'token',
      user: _user,
      onboardingRequired: true,
    );
  });

  Widget buildScreen() {
    return ProviderScope(
      overrides: [
        authControllerProvider.overrideWith((ref) => authController),
        budgetsApiProvider.overrideWithValue(mockBudgets),
      ],
      child: const MaterialApp(home: OnboardingScreen()),
    );
  }

  /// Drives the PageView forward one slide. A single pump(duration) only
  /// establishes the driven-scroll animation's start timestamp; a leading
  /// empty pump() is needed before the elapsed-time pump actually moves it.
  Future<void> tapNext(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(ElevatedButton, 'Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  // Each dot carries 4 dp of margin either side.
  double dotWidth(WidgetTester tester, int i) => tester.getSize(find.byKey(Key('page-dot-$i'))).width - 8;

  /// The active dot is an elongated pill (24 dp); the rest are 8 dp dots.
  int activeDotCount(WidgetTester tester) =>
      [for (var i = 0; i < _pageTitles.length; i++) dotWidth(tester, i)].where((w) => w > 16).length;

  testWidgets('all 3 pages are reachable via Next, in the documented order', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pump(const Duration(milliseconds: 300));

    for (var i = 0; i < _pageTitles.length; i++) {
      expect(find.text(_pageTitles[i]), findsOneWidget, reason: 'page $i');
      if (i < _pageTitles.length - 1) await tapNext(tester);
    }
  });

  testWidgets('Skip is visible on every page except the last', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pump(const Duration(milliseconds: 300));

    for (var i = 0; i < _pageTitles.length - 1; i++) {
      expect(find.text('Skip'), findsOneWidget, reason: 'page $i');
      await tapNext(tester);
    }
    expect(find.text('Skip'), findsNothing, reason: 'last page');
  });

  testWidgets('Skip calls completeOnboarding from any page', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pump(const Duration(milliseconds: 300));
    await tapNext(tester);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump();

    verify(() => mockOnboardingStore.clearPending('u1')).called(1);
  });

  testWidgets('Save pot appears only on the pot page, reached by Next after the tour', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pump(const Duration(milliseconds: 300));

    for (var i = 0; i < _pageTitles.length - 1; i++) {
      expect(find.text('Save pot'), findsNothing, reason: 'page $i');
      await tapNext(tester);
    }
    expect(find.text('Save pot'), findsOneWidget);
    expect(find.text('Skip for now'), findsOneWidget);
    expect(find.text('Get started'), findsNothing);
  });

  group('pot step (DEC-026)', () {
    Budget budget() => Budget(
          id: 'b1',
          month: DateTime(2026, 10),
          totalBudget: Decimal.parse('1245.50'),
          category: null,
          parentBudgetId: null,
        );

    Future<void> goToPot(WidgetTester tester) async {
      await tester.pumpWidget(buildScreen());
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < _pageTitles.length - 1; i++) {
        await tapNext(tester);
      }
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester, String typed) async {
      await tester.enterText(find.byKey(const Key('pot-field')), typed);
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save pot'));
      await tester.pumpAndSettle();
    }

    testWidgets('submit: one budget for this month with the typed pot, then the tour ends', (tester) async {
      when(() => mockBudgets.create(month: any(named: 'month'), totalBudget: any(named: 'totalBudget')))
          .thenAnswer((_) async => budget());
      await goToPot(tester);

      await submit(tester, 'R 1 245,50');

      expect(find.text(formatZAR('1245.50')), findsOneWidget, reason: 'canonical preview');
      final month = verify(() => mockBudgets.create(month: captureAny(named: 'month'), totalBudget: '1245.50'))
          .captured
          .single as DateTime;
      expect(month.day, 1);
      verify(() => mockOnboardingStore.clearPending('u1')).called(1);
    });

    testWidgets('Skip for now ends the tour without a budget call, so Home shows set-a-budget', (tester) async {
      await goToPot(tester);

      await tester.tap(find.byKey(const Key('pot-skip')));
      await tester.pump();
      await tester.pump();

      verify(() => mockOnboardingStore.clearPending('u1')).called(1);
      verifyNever(() => mockBudgets.create(month: any(named: 'month'), totalBudget: any(named: 'totalBudget')));
    });

    testWidgets('an amount that is not a positive pot is refused, and nothing is sent', (tester) async {
      await goToPot(tester);

      await submit(tester, '0');

      expect(find.text('Enter the amount, like R 1 245,50.'), findsOneWidget);
      verifyNever(() => mockBudgets.create(month: any(named: 'month'), totalBudget: any(named: 'totalBudget')));
      verifyNever(() => mockOnboardingStore.clearPending(any()));
    });

    testWidgets('offline: the typed pot is kept with an inline retry and Skip; a retry saves once', (tester) async {
      var calls = 0;
      when(() => mockBudgets.create(month: any(named: 'month'), totalBudget: any(named: 'totalBudget')))
          .thenAnswer((_) async {
        calls++;
        if (calls == 1) throw const ApiError(statusCode: 0, message: 'offline');
        return budget();
      });
      await goToPot(tester);

      await submit(tester, '900');

      expect(find.text("Couldn't save your pot. Check your connection and try again."), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Try again'), findsOneWidget);
      expect(find.byKey(const Key('pot-skip')), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byKey(const Key('pot-field'))).controller!.text, '900');

      await tester.tap(find.widgetWithText(ElevatedButton, 'Try again'));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.byKey(const Key('pot-error')), findsNothing);
      verify(() => mockOnboardingStore.clearPending('u1')).called(1);
    });
  });

  testWidgets('page-dot indicator reflects the current page index', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pump(const Duration(milliseconds: 300));

    expect(activeDotCount(tester), 1, reason: 'exactly one active dot on page 0');

    await tapNext(tester);
    await tester.pumpAndSettle();
    expect(activeDotCount(tester), 1, reason: 'exactly one active dot on page 1');
    expect(dotWidth(tester, 1), greaterThan(dotWidth(tester, 0)));
  });

  group('Onboarding look (spec §4.1, M36)', () {
    testWidgets('no "Step n of 6" text; welcoming Penny at 180 dp on every page', (tester) async {
      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();
      for (var i = 0; i < _pageTitles.length; i++) {
        expect(find.textContaining('Step'), findsNothing, reason: 'page $i');
        final penny = find.byType(PennyAvatar);
        expect(tester.widget<PennyAvatar>(penny).assetPath, MascotMoment.welcoming, reason: 'page $i');
        expect(tester.getSize(penny), const Size.square(OnboardingScreen.pennySize), reason: 'page $i');
        // Her entrance plays on the first page only.
        expect(tester.widget<PennyAvatar>(penny).entrance, i == 0, reason: 'page $i');
        if (i < _pageTitles.length - 1) {
          await tapNext(tester);
          await tester.pumpAndSettle();
        }
      }
    });

    testWidgets('the active dot stretches over on a spring as Next slides the page, with one tick', (tester) async {
      final haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Next'));
      expect(haptics, ['HapticFeedbackType.selectionClick']);
      // Mid-way the pill is between the two dots.
      for (var i = 0; i < 12 && dotWidth(tester, 1) < 9; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 16));
      expect(dotWidth(tester, 1), inExclusiveRange(8, 24));
      expect(dotWidth(tester, 0), inExclusiveRange(8, 24));
      await tester.pumpAndSettle();
      expect(dotWidth(tester, 1), closeTo(24, 0.01));

      await tester.tap(find.text('Skip'));
      await tester.pump();
      expect(haptics, hasLength(2));
    });
  });
}
