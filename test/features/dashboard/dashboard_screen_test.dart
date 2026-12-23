import 'dart:async';
import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:piggybank/core/api/api_error.dart';
import 'package:piggybank/core/format/money.dart';
import 'package:piggybank/core/format/pay_period.dart';
import 'package:piggybank/core/theme/app_theme.dart';
import 'package:piggybank/core/theme/app_tokens.dart';
import 'package:piggybank/core/theme/shared_preferences_provider.dart';
import 'package:piggybank/features/accounts/data/accounts_api.dart';
import 'package:piggybank/features/accounts/providers/accounts_provider.dart';
import 'package:piggybank/features/assets/data/assets_api.dart';
import 'package:piggybank/features/assets/models/asset.dart';
import 'package:piggybank/features/assets/providers/assets_provider.dart';
import 'package:piggybank/features/budgets/data/budgets_api.dart';
import 'package:piggybank/features/budgets/models/budget.dart';
import 'package:piggybank/features/budgets/providers/budgets_provider.dart';
import 'package:piggybank/features/budgets/screens/envelope_screen.dart';
import 'package:piggybank/features/dashboard/providers/home_haptics_provider.dart';
import 'package:piggybank/features/dashboard/screens/dashboard_screen.dart';
import 'package:piggybank/features/dashboard/widgets/left_to_spend_hero.dart';
import 'package:piggybank/features/detection/data/detection_api.dart';
import 'package:piggybank/features/detection/models/detected_event.dart';
import 'package:piggybank/features/detection/providers/detection_provider.dart';
import 'package:piggybank/features/detection/screens/detection_settings_screen.dart';
import 'package:piggybank/features/detection/screens/pending_review_screen.dart';
import 'package:piggybank/features/detection/services/detection_setup_service.dart';
import 'package:piggybank/features/goals/data/goals_api.dart';
import 'package:piggybank/features/goals/models/goal.dart';
import 'package:piggybank/features/goals/providers/goals_provider.dart';
import 'package:piggybank/features/imports/models/import_job.dart';
import 'package:piggybank/features/imports/providers/imports_provider.dart';
import 'package:piggybank/features/imports/screens/imports_screen.dart';
import 'package:piggybank/features/liabilities/data/liabilities_api.dart';
import 'package:piggybank/features/liabilities/models/liability.dart';
import 'package:piggybank/features/liabilities/providers/liabilities_provider.dart';
import 'package:piggybank/features/networth/screens/net_worth_screen.dart';
import 'package:piggybank/features/plan/screens/plan_screen.dart';
import 'package:piggybank/features/savings/data/savings_api.dart';
import 'package:piggybank/features/savings/models/savings.dart';
import 'package:piggybank/features/savings/providers/savings_provider.dart';
import 'package:piggybank/features/summaries/data/summaries_api.dart';
import 'package:piggybank/features/summaries/models/summaries.dart';
import 'package:piggybank/features/summaries/providers/summaries_provider.dart';
import 'package:piggybank/features/transactions/data/transactions_api.dart';
import 'package:piggybank/features/transactions/models/transaction.dart';
import 'package:piggybank/features/transactions/providers/transactions_provider.dart';
import 'package:piggybank/features/transactions/widgets/transaction_sheet.dart';
import 'package:piggybank/features/updates/data/updates_api.dart';
import 'package:piggybank/features/updates/models/latest_release.dart';
import 'package:piggybank/shared/widgets/app_card.dart';
import 'package:piggybank/shared/widgets/completed_goal_card.dart';
import 'package:piggybank/shared/widgets/hero_metric_card.dart';
import 'package:piggybank/shared/widgets/mascot_moment.dart';
import 'package:piggybank/shared/widgets/money_text.dart';
import 'package:piggybank/shared/widgets/progress_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_helpers/pump_app.dart';

class _MockSummariesApi extends Mock implements SummariesApi {}

class _MockGoalsApi extends Mock implements GoalsApi {}

class _MockBudgetsApi extends Mock implements BudgetsApi {}

class _MockTransactionsApi extends Mock implements TransactionsApi {}

class _MockUpdatesApi extends Mock implements UpdatesApi {}

class _MockDetectionApi extends Mock implements DetectionApi {}

class _MockAccountsApi extends Mock implements AccountsApi {}

class _MockAssetsApi extends Mock implements AssetsApi {}

class _MockLiabilitiesApi extends Mock implements LiabilitiesApi {}

class _MockSavingsApi extends Mock implements SavingsApi {}

SavingsOverview _savings({SavingsTarget? target, String gap = '1500.00', bool met = false, String found = '0.00'}) =>
    SavingsOverview(
      target: target,
      basis: OverviewBasis.fullMonths,
      monthsOfData: 2,
      income: Decimal.parse('20000'),
      incomeIsOverride: false,
      fixedCosts: Decimal.parse('2000'),
      everydaySpending: Decimal.parse('10500'),
      leftOver: Decimal.parse('7500'),
      gap: target == null ? null : Decimal.parse(gap),
      targetMet: met,
      savingsFound: Decimal.parse(found),
      confirmedCount: 2,
      suggestedCount: 0,
    );

final _rent = SavingsTarget(
  id: 't1',
  label: 'Rent',
  monthlyAmount: Decimal.fromInt(9000),
  targetDate: null,
  incomeOverride: null,
);

DetectedEvent _detected(String id, {DetectionStatus status = DetectionStatus.pending}) => DetectedEvent(
      id: id,
      sourceType: DetectionSourceType.notification,
      sourceRef: 'za.co.fnb.connect.itest',
      rawText: 'You spent R50.00 at Spar',
      capturedAt: DateTime(2026, 10, 5, 9),
      status: status,
      extractedJson: const {'event_kind': 'transaction', 'amount': '50.00', 'description': 'Spar'},
      eventKind: 'transaction',
      errorReason: null,
    );

NetWorthSummary _netWorth(double value) => NetWorthSummary(
      totalAssets: Decimal.parse(value.toString()),
      liabilitiesTotal: Decimal.zero,
      netWorth: Decimal.parse(value.toString()),
    );

CashflowSummary _cashflow({required double income, required double expense}) => CashflowSummary(
      incomeTotal: Decimal.parse(income.toString()),
      expenseTotal: Decimal.parse(expense.toString()),
      netCashflow: Decimal.parse((income - expense).toString()),
    );

Goal _goal({
  required String id,
  required String name,
  double target = 1000,
  double current = 250,
  GoalStatus status = GoalStatus.active,
}) =>
    Goal(
      id: id,
      name: name,
      targetAmount: Decimal.parse(target.toString()),
      currentAmount: Decimal.parse(current.toString()),
      targetDate: null,
      category: null,
      status: status,
      notes: null,
      progressPct: (current / target) * 100,
    );

BudgetProgress _budget({
  required String id,
  String? category,
  bool overBudget = false,
  double remaining = 500,
  double? pctUsed,
  String? parentBudgetId,
}) =>
    BudgetProgress(
      id: id,
      month: DateTime(2026, 8, 1),
      category: category,
      parentBudgetId: parentBudgetId,
      budgetAmount: Decimal.fromInt(1000),
      spent: Decimal.parse((1000 - remaining).toString()),
      remaining: Decimal.parse(remaining.toString()),
      pctUsed: pctUsed ?? (overBudget ? 120.0 : 50.0),
      overBudget: overBudget,
      children: const [],
    );

Transaction _transaction({
  required String id,
  required String category,
  double amount = 100,
  TransactionType type = TransactionType.expense,
}) =>
    Transaction(
      id: id,
      accountId: null,
      transactionType: type,
      category: category,
      description: null,
      amount: Decimal.parse(amount.toString()),
      transactionDate: DateTime(2026, 8, 1),
      // Distinct from `category` on purpose: GroupRow renders merchantName
      // as the title and category as the subtitle, and if the two strings
      // are equal the same text appears twice in the tree, which breaks
      // `findsOneWidget` lookups by category name below.
      merchantName: 'Merchant-$id',
      notes: null,
      accountName: null,
    );

/// The Dashboard is a lazily-built ListView, so sections below the default
/// 800x600 test viewport are never built. Recent transactions sits at the
/// bottom; tests that look for it need a phone-tall surface.
/// The smallest phone the locked Home decisions name: 360 dp at 2x.
void _use360View(WidgetTester tester) {
  tester.view.physicalSize = const Size(720, 4800);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  late _MockSummariesApi mockSummariesApi;
  late _MockGoalsApi mockGoalsApi;
  late _MockBudgetsApi mockBudgetsApi;
  late _MockTransactionsApi mockTransactionsApi;
  late _MockUpdatesApi mockUpdatesApi;
  late _MockDetectionApi mockDetectionApi;
  late _MockAccountsApi mockAccountsApi;
  late _MockSavingsApi mockSavingsApi;

  List<Override> overrides({bool accessMissing = false}) => [
        summariesApiProvider.overrideWithValue(mockSummariesApi),
        goalsApiProvider.overrideWithValue(mockGoalsApi),
        budgetsApiProvider.overrideWithValue(mockBudgetsApi),
        transactionsApiProvider.overrideWithValue(mockTransactionsApi),
        updatesApiProvider.overrideWithValue(mockUpdatesApi),
        detectionApiProvider.overrideWithValue(mockDetectionApi),
        accountsApiProvider.overrideWithValue(mockAccountsApi),
        savingsApiProvider.overrideWithValue(mockSavingsApi),
        captureProblemProvider.overrideWith((ref) async => accessMissing ? CaptureProblem.accessOff : CaptureProblem.none),
      ];

  /// Home inside a router, for taps that now switch tabs (UX rework Step 1).
  Future<void> pumpRouted(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const DashboardScreen()),
        GoRoute(path: '/plan', builder: (context, state) => const Text('Plan route')),
        GoRoute(path: '/transactions', builder: (context, state) => const Text('Transactions route')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs), ...overrides()],
        child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }


  /// Stubs every dashboard-consumed API call with a successful, empty-ish
  /// default so each test only has to override what it cares about.
  void stubDefaults({
    NetWorthSummary? netWorth,
    CashflowSummary? cashflow,
    List<Goal>? goals,
    List<BudgetProgress>? budgets,
    List<Transaction>? recentTransactions,
    LatestRelease? latestRelease,
    List<DetectedEvent>? pendingEvents,
    List<Transaction>? todayExpenses,
  }) {
    when(() => mockSummariesApi.netWorth()).thenAnswer((_) async => netWorth ?? _netWorth(10000));
    when(() => mockSummariesApi.cashflow())
        .thenAnswer((_) async => cashflow ?? _cashflow(income: 5000, expense: 3000));
    when(() => mockGoalsApi.list()).thenAnswer((_) async => goals ?? const []);
    when(() => mockBudgetsApi.progress(any())).thenAnswer((_) async => budgets ?? const []);
    when(() => mockTransactionsApi.list(limit: any(named: 'limit'))).thenAnswer(
      (_) async => TransactionsPage(total: recentTransactions?.length ?? 0, items: recentTransactions ?? const []),
    );
    // Defaults to "no release published yet" so pre-existing tests that
    // don't care about the update banner never see it.
    when(() => mockUpdatesApi.latest()).thenAnswer((_) async => latestRelease);
    // The "Spent today" query — the only list() call that filters by type
    // and date, so it never collides with the recent-transactions stub.
    when(() => mockTransactionsApi.list(
          transactionType: TransactionType.expense,
          dateFrom: any(named: 'dateFrom'),
          dateTo: any(named: 'dateTo'),
          limit: 200,
        )).thenAnswer(
      (_) async => TransactionsPage(total: todayExpenses?.length ?? 0, items: todayExpenses ?? const []),
    );
    // Defaults to an empty review queue so the "N to review" card stays
    // hidden for every test that isn't about it.
    when(() => mockDetectionApi.listPending()).thenAnswer((_) async => pendingEvents ?? const []);
    when(() => mockAccountsApi.list(includeInactive: any(named: 'includeInactive'))).thenAnswer((_) async => []);
    // Defaults to a failed overview, which hides the savings card, so
    // tests that aren't about it see Home exactly as before.
    when(() => mockSavingsApi.overview())
        .thenAnswer((_) async => throw const ApiError(statusCode: 404, message: 'not found'));
  }

  setUp(() {
    mockSummariesApi = _MockSummariesApi();
    mockGoalsApi = _MockGoalsApi();
    mockBudgetsApi = _MockBudgetsApi();
    mockTransactionsApi = _MockTransactionsApi();
    mockUpdatesApi = _MockUpdatesApi();
    mockDetectionApi = _MockDetectionApi();
    mockAccountsApi = _MockAccountsApi();
    mockSavingsApi = _MockSavingsApi();
    // This install's own build number, as `about_screen.dart` reads it via
    // the same `PackageInfo.fromPlatform()` call the update banner uses.
    PackageInfo.setMockInitialValues(
      appName: 'Piggybank',
      packageName: 'za.co.fynboscreative.piggybank',
      version: '1.3.0',
      buildNumber: '41',
      buildSignature: '',
    );
    stubDefaults();
  });

  group('Left to spend hero', () {
    HeroMetricCard hero(WidgetTester tester) => tester.widget<HeroMetricCard>(find.byType(HeroMetricCard));

    testWidgets('DEC-018: the LEFT TO SPEND rand value is the first amount announced; Penny stays silent',
        (tester) async {
      final semantics = tester.ensureSemantics();
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries', remaining: 500)]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final labels = <String>[];
      void collect(SemanticsNode node) {
        if (node.label.isNotEmpty) labels.add(node.label);
        node.visitChildren((child) {
          collect(child);
          return true;
        });
      }

      collect(tester.getSemantics(find.byKey(const Key('left-to-spend-hero'))));
      final firstAmount = labels.firstWhere((label) => RegExp(r'R[\s\u00A0]\d').hasMatch(label));
      expect(firstAmount, startsWith('Left to spend · '));
      expect(firstAmount, contains(formatZAR(500)));
      expect(labels.where((label) => label.contains('a day keeps you')), isEmpty);
      semantics.dispose();
    });

    testWidgets('DEC-019 at 360 dp: a wide figure stays on one line, with no overflow', (tester) async {
      _use360View(tester);
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries', remaining: 987654.32)]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(hero(tester).value, formatZAR(987654.32));
      expect(tester.getSize(find.byKey(const Key('left-to-spend-hero'))).width, lessThanOrEqualTo(360));
    });

    testWidgets('DEC-019 at 360 dp: a negative figure uses U+2212 and fits its column', (tester) async {
      _use360View(tester);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(child: Text('Credit card')),
                MoneyText(-1234567.5),
              ],
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(formatZAR(-1234567.5), startsWith('\u2212R'));
      expect(find.text(formatZAR(-1234567.5)), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(MoneyText)).width, lessThan(360 - 32));
    });

    testWidgets('DEC-025 offline with a cached figure: the figure stays, the status shows, retry is disabled while in flight',
        (tester) async {
      _use360View(tester);
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries', remaining: 500)]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      expect(hero(tester).value, formatZAR(500));

      // The refresh fails offline: the last figure stays, with a plain status line.
      when(() => mockBudgetsApi.progress(any())).thenAnswer((_) async => throw const ApiError(statusCode: 0, message: 'No connection'));
      final container = ProviderScope.containerOf(tester.element(find.byType(DashboardScreen)));
      container.invalidate(currentMonthBudgetProgressProvider);
      await tester.pumpAndSettle();
      expect(hero(tester).value, formatZAR(500));
      expect(find.text("Couldn't refresh. Showing the last figure."), findsOneWidget);
      expect(find.byKey(const Key('hero-retry')), findsOneWidget);

      // A retry in flight: the button is disabled, so a second tap starts nothing.
      final inFlight = Completer<List<BudgetProgress>>();
      var loads = 0;
      when(() => mockBudgetsApi.progress(any())).thenAnswer((_) {
        loads++;
        return inFlight.future;
      });
      await tester.tap(find.byKey(const Key('hero-retry')));
      await tester.pump();
      expect(find.text('Trying again…'), findsOneWidget);
      expect(tester.widget<TextButton>(find.byKey(const Key('hero-retry'))).onPressed, isNull);
      await tester.tap(find.byKey(const Key('hero-retry')), warnIfMissed: false);
      await tester.pump();
      expect(loads, 1);
      expect(hero(tester).value, formatZAR(500));

      inFlight.completeError(const ApiError(statusCode: 0, message: 'No connection'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't refresh. Showing the last figure."), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DEC-025 offline with nothing cached: an error panel, never a made-up figure', (tester) async {
      stubDefaults();
      when(() => mockBudgetsApi.progress(any())).thenAnswer((_) async => throw const ApiError(statusCode: 0, message: 'No connection'));
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('left-to-spend-hero')), findsNothing);
      expect(find.byKey(const Key('hero-status')), findsNothing);
      expect(find.text('No connection'), findsOneWidget);
      // DEC-019's canonical zero, for any figure that is genuinely zero.
      expect(formatZAR(0), 'R\u00A00,00');
    });

    testWidgets('DEC-016 tier word: On track below 80 % spent', (tester) async {
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries', remaining: 500)]); // 50 % spent
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(hero(tester).tierLabel, 'On track');
    });

    testWidgets('DEC-016 tier word: Near the line from 80 % spent', (tester) async {
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries', remaining: 150)]); // 85 % spent
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(hero(tester).tierLabel, 'Near the line');
    });

    testWidgets("sums what's left across top-level budgets", (tester) async {
      stubDefaults(budgets: [
        _budget(id: 'b1', category: 'Groceries', remaining: 300),
        _budget(id: 'b2', category: 'Dining Out', remaining: 200),
        // A sub-category is already inside its parent's figure.
        _budget(id: 'b3', category: 'Takeaways', remaining: 50, parentBudgetId: 'b2'),
      ]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(hero(tester).label, startsWith('Left to spend · '));
      expect(hero(tester).value, 'R 500,00');
    });

    testWidgets("carries today's spend and the days left under the number", (tester) async {
      stubDefaults(
        budgets: [_budget(id: 'b1', category: 'Groceries')],
        todayExpenses: [
          _transaction(id: 'd1', category: 'Coffee', amount: 38.5),
          _transaction(id: 'd2', category: 'Fuel', amount: 650),
        ],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(hero(tester).deltaText, startsWith('Spent today R 688,50 · '));
    });

    testWidgets('over budget says by how much, on the red card only', (tester) async {
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries', remaining: -640, overBudget: true)]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('hero-over-budget')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('hero-over-budget')), matching: find.text('Over by R\u00A0640,00')),
        findsOneWidget,
      );
      expect(find.byType(HeroMetricCard), findsNothing);
      // No mascot on bad news.
      expect(find.byType(MascotMoment), findsNothing);
    });

    testWidgets('DEC-030: a quiet day shows nothing, even near the line', (tester) async {
      _useTallView(tester);
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries', remaining: 100)]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-penny-line')), findsNothing);
      expect(find.byType(PennyImage), findsNothing);
    });

    testWidgets("with no budgets, shows the month's spending and invites one", (tester) async {
      stubDefaults(cashflow: _cashflow(income: 8000, expense: 2500));
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(hero(tester).label, startsWith('Spent this month · '));
      expect(hero(tester).value, 'R 2 500,00');
      expect(find.byKey(const Key('hero-set-budget')), findsOneWidget);
    });

    testWidgets('a failed load recovers in place via Retry', (tester) async {
      var calls = 0;
      when(() => mockBudgetsApi.progress(any())).thenAnswer((_) async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return [_budget(id: 'b1', category: 'Groceries')];
      });
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load this month's budgets"), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(hero(tester).label, startsWith('Left to spend · '));
    });

    testWidgets('tapping it opens Plan on Budgets', (tester) async {
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries')]);
      await pumpRouted(tester);
      await tester.tap(find.byKey(const Key('left-to-spend-hero')));
      await tester.pumpAndSettle();

      expect(find.text('Plan route'), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(find.text('Plan route')));
      expect(container.read(planSegmentProvider), PlanSegment.budgets);
    });
  });

  group('Net worth card', () {
    testWidgets('shows the figure and opens the Net worth screen', (tester) async {
      stubDefaults(netWorth: _netWorth(123456.78));
      when(() => mockSummariesApi.netWorthHistory(months: any(named: 'months'))).thenAnswer((_) async => const []);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.text('R 123 456,78'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-net-worth')));
      await tester.pumpAndSettle();

      expect(find.byType(NetWorthScreen), findsOneWidget);
      for (final row in ['Accounts', 'Assets', 'Liabilities', 'Loan calculators']) {
        expect(find.text(row), findsOneWidget);
      }
    });

    // 1 000 assets − 300 debt. The delete under test takes 400 off the
    // assets or 100 off the debt, on the hub and on Home, before the server
    // has heard of it.
    group('while a delete can still be undone', () {
      late _MockAssetsApi assetsApi;
      late _MockLiabilitiesApi liabilitiesApi;

      NetWorthSummary summary(int assets, int debt) => NetWorthSummary(
            totalAssets: Decimal.fromInt(assets),
            liabilitiesTotal: Decimal.fromInt(debt),
            netWorth: Decimal.fromInt(assets - debt),
          );
      Finder inRow(String key, int value) =>
          find.descendant(of: find.byKey(Key(key)), matching: find.text(formatZAR(Decimal.fromInt(value))));

      setUp(() {
        assetsApi = _MockAssetsApi();
        liabilitiesApi = _MockLiabilitiesApi();
        stubDefaults(netWorth: summary(1000, 300));
        when(() => mockSummariesApi.netWorthHistory(months: any(named: 'months'))).thenAnswer((_) async => const []);
        when(assetsApi.list).thenAnswer((_) async => [
              for (final (id, name, value) in [('a1', 'Wallet', 400), ('a2', 'Bike', 600)])
                Asset(
                  id: id,
                  assetType: AssetType.cash,
                  name: name,
                  currentValue: Decimal.fromInt(value),
                  valuationDate: null,
                  institutionName: null,
                  notes: null,
                ),
            ]);
        when(() => assetsApi.delete(any())).thenAnswer((_) async {});
        when(liabilitiesApi.list).thenAnswer((_) async => [
              for (final (id, name, value) in [('l1', 'Card', 100), ('l2', 'Loan', 200)])
                Liability(
                  id: id,
                  liabilityType: LiabilityType.creditCard,
                  name: name,
                  outstandingAmount: Decimal.fromInt(value),
                  originalBalance: null,
                  interestRate: null,
                  termMonths: null,
                  startDate: null,
                ),
            ]);
        when(() => liabilitiesApi.listPayments(any())).thenAnswer((_) async => []);
        when(() => liabilitiesApi.delete(any())).thenAnswer((_) async {});
      });

      Future<void> openHub(WidgetTester tester) async {
        _useTallView(tester);
        await pumpApp(
          tester,
          const DashboardScreen(),
          overrides: [
            ...overrides(),
            assetsApiProvider.overrideWithValue(assetsApi),
            liabilitiesApiProvider.overrideWithValue(liabilitiesApi),
          ],
          useAppTheme: true,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home-net-worth')));
        await tester.pumpAndSettle();
      }

      Future<void> deleteAsset(WidgetTester tester, String name) async {
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
      }

      Future<void> back(WidgetTester tester) async {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      testWidgets('an asset leaves the hub and Home totals, and Undo puts it back', (tester) async {
        await openHub(tester);
        await tester.tap(find.byKey(const Key('net-worth-assets')));
        await tester.pumpAndSettle();
        await deleteAsset(tester, 'Wallet');
        await back(tester);

        expect(inRow('net-worth-assets', 600), findsOneWidget);
        expect(find.text(HeroMetricCard.wholeRand(formatZAR(Decimal.fromInt(300)))), findsOneWidget);
        await back(tester);
        expect(inRow('home-net-worth', 300), findsOneWidget);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(inRow('home-net-worth', 700), findsOneWidget);
        verifyNever(() => assetsApi.delete(any()));
      });

      testWidgets('a liability leaves the hub totals, and a failed delete puts it back', (tester) async {
        when(() => liabilitiesApi.delete(any()))
            .thenThrow(const ApiError(statusCode: 500, message: 'Server said no'));
        await openHub(tester);
        await tester.tap(find.byKey(const Key('net-worth-liabilities')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Card'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Edit liability'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await back(tester);

        expect(inRow('net-worth-liabilities', 200), findsOneWidget);
        expect(find.text(HeroMetricCard.wholeRand(formatZAR(Decimal.fromInt(800)))), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('Server said no'), findsOneWidget);
        expect(inRow('net-worth-liabilities', 300), findsOneWidget);
      });

      testWidgets('once sent, the refreshed server figure is not reduced twice', (tester) async {
        await openHub(tester);
        await tester.tap(find.byKey(const Key('net-worth-assets')));
        await tester.pumpAndSettle();
        await deleteAsset(tester, 'Wallet');
        await back(tester);

        final refetch = Completer<NetWorthSummary>();
        when(() => mockSummariesApi.netWorth()).thenAnswer((_) => refetch.future);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        verify(() => assetsApi.delete('a1')).called(1);
        expect(inRow('net-worth-assets', 600), findsOneWidget, reason: 'no flash of the old total while refetching');

        refetch.complete(summary(600, 300));
        await tester.pumpAndSettle();
        expect(inRow('net-worth-assets', 600), findsOneWidget);
      });
    });
  });

  group('What left Home', () {
    testWidgets('no quick links, Trends card or cashflow strip', (tester) async {
      _useTallView(tester);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      for (final gone in ['Accounts', 'Assets', 'Liabilities', 'Calculators', 'Trends', 'Income']) {
        expect(find.text(gone), findsNothing, reason: '$gone should have left Home');
      }
    });
  });

  group('Recent row dates', () {
    testWidgets('a transaction from today is labelled Today', (tester) async {
      _useTallView(tester);
      final t = Transaction(
        id: 'now',
        accountId: null,
        transactionType: TransactionType.expense,
        category: 'Coffee',
        description: null,
        amount: Decimal.parse('38.50'),
        transactionDate: DateTime.now(),
        merchantName: 'Seattle',
        notes: null,
        accountName: null,
      );
      stubDefaults(recentTransactions: [t]);

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsOneWidget);
    });
  });

  group('Needs attention', () {
    testWidgets('an over-budget category beats an in-progress goal', (tester) async {
      // The envelopes now sit above this card, so it needs the tall view to build.
      _useTallView(tester);
      stubDefaults(
        goals: [_goal(id: 'g1', name: 'Emergency fund')],
        budgets: [_budget(id: 'b1', category: 'Groceries'), _budget(id: 'b2', category: 'Dining Out', overBudget: true)],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final card = tester.widget<ProgressCard>(find.byType(ProgressCard));
      expect(card.title, 'Dining Out');
      expect(card.overBudget, isTrue);
    });

    testWidgets('a budget at 80% or more counts as at risk', (tester) async {
      stubDefaults(
        goals: [_goal(id: 'g1', name: 'Emergency fund')],
        budgets: [_budget(id: 'b1', category: 'Groceries', pctUsed: 85)],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(tester.widget<ProgressCard>(find.byType(ProgressCard)).title, 'Groceries');
    });

    testWidgets('a calm budget gives way to a goal in progress', (tester) async {
      stubDefaults(
        goals: [_goal(id: 'g1', name: 'Emergency fund')],
        budgets: [_budget(id: 'b1', category: 'Groceries')],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(tester.widget<ProgressCard>(find.byType(ProgressCard)).title, 'Emergency fund');
    });

    testWidgets('a completed goal is never shown', (tester) async {
      stubDefaults(goals: [
        _goal(id: 'g1', name: 'New laptop', current: 1000, status: GoalStatus.completed),
        _goal(id: 'g2', name: 'House deposit'),
      ]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byType(CompletedGoalCard), findsNothing);
      expect(tester.widget<ProgressCard>(find.byType(ProgressCard)).title, 'House deposit');
    });

    testWidgets('only calm budgets and completed goals: nothing to show', (tester) async {
      stubDefaults(
        goals: [_goal(id: 'g1', name: 'New laptop', current: 1000, status: GoalStatus.completed)],
        budgets: [_budget(id: 'b1', category: 'Groceries')],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byType(ProgressCard), findsNothing);
      expect(find.byType(CompletedGoalCard), findsNothing);
    });

    testWidgets('tapping a goal opens Plan on Goals', (tester) async {
      stubDefaults(goals: [_goal(id: 'g1', name: 'Emergency fund')]);
      await pumpRouted(tester);
      await tester.tap(find.byKey(const Key('needs-attention')));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(tester.element(find.text('Plan route')));
      expect(container.read(planSegmentProvider), PlanSegment.goals);
    });
  });

  group('Recent transactions preview', () {
    testWidgets('renders the 5 most recent transactions returned by the API', (tester) async {
      _useTallView(tester);
      final items = List.generate(5, (i) => _transaction(id: 't$i', category: 'Cat$i', amount: (i + 1) * 10));
      stubDefaults(recentTransactions: items);

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      for (final t in items) {
        expect(find.text(t.merchantName!), findsOneWidget);
      }
      verify(() => mockTransactionsApi.list(limit: 5)).called(1);
    });

    testWidgets('shows an empty message when there are no recent transactions', (tester) async {
      _useTallView(tester);
      stubDefaults(recentTransactions: const []);

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.text('No transactions yet.'), findsOneWidget);
    });
  });

  group('Visual spec order (visual rework Step 5)', () {
    void stubFullHome({List<Transaction>? today}) {
      stubDefaults(
        budgets: [_budget(id: 'b1', category: 'Groceries', pctUsed: 84)],
        recentTransactions: List.generate(5, (i) => _transaction(id: 't$i', category: 'Cat$i')),
        pendingEvents: [_detected('e1')],
        todayExpenses: today,
      );
      when(() => mockSavingsApi.overview()).thenAnswer((_) async => _savings(target: _rent));
    }

    double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

    testWidgets('banner, hero, savings, net worth, needs attention, recent', (tester) async {
      _useTallView(tester);
      stubFullHome();
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final order = [
        find.byKey(const Key('review-banner')),
        find.byType(LeftToSpendHero),
        find.byKey(const Key('home-savings')),
        find.byKey(const Key('home-net-worth')),
        find.byType(ProgressCard),
        find.byKey(const Key('home-recent')),
      ];
      for (var i = 1; i < order.length; i++) {
        expect(top(tester, order[i]), greaterThan(top(tester, order[i - 1])), reason: '${order[i]}');
      }
    });

    testWidgets('savings sits above net worth, both full width', (tester) async {
      _useTallView(tester);
      stubFullHome();
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final savings = tester.getRect(find.byKey(const Key('home-savings')));
      final netWorth = tester.getRect(find.ancestor(of: find.byKey(const Key('home-net-worth')), matching: find.byType(AppCard)));
      expect(savings.bottom, lessThanOrEqualTo(netWorth.top));
      expect(savings.width, netWorth.width);
      expect(savings.left, netWorth.left);
    });

    testWidgets('a 24 dp gap separates the hero from the cards below it', (tester) async {
      _useTallView(tester);
      stubFullHome(today: [_transaction(id: 'd1', category: 'Coffee', amount: 38.5)]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      // DEC-017: the envelopes follow the hero with the 24 dp section gap.
      final hero = tester.getRect(find.byType(LeftToSpendHero));
      expect(top(tester, find.byKey(const Key('home-vessels'))) - hero.bottom, AppSpace.sectionGap);
    });

    testWidgets('no Penny on Home when neither moment applies', (tester) async {
      _useTallView(tester);
      stubFullHome(today: [_transaction(id: 'd1', category: 'Coffee', amount: 38.5)]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byType(MascotMoment), findsNothing);
      expect(find.byType(PennyImage), findsNothing);
    });

    testWidgets('the hero shows how much of the month is spent as a pill bar', (tester) async {
      _useTallView(tester);
      stubFullHome();
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final bar = tester.widget<PillBar>(find.descendant(of: find.byType(HeroMetricCard), matching: find.byType(PillBar)));
      expect(bar.color, AppTokens.light.heroBar);
      expect(bar.value, inInclusiveRange(0, 1));
    });

    testWidgets('a budget at 84 % needs attention without any red', (tester) async {
      _useTallView(tester);
      stubFullHome();
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final card = find.byType(ProgressCard);
      expect(tester.widget<ProgressCard>(card).overBudget, isFalse);
      final bar = tester.widget<PillBar>(find.descendant(of: card, matching: find.byType(PillBar)));
      expect(bar.color, AppTokens.light.primary);
      expect(bar.color, isNot(AppTokens.light.danger));
    });

    testWidgets('recent spending is a minus in ink; income a plus in green', (tester) async {
      _useTallView(tester);
      stubDefaults(recentTransactions: [
        _transaction(id: 'out', category: 'Groceries', amount: 100),
        _transaction(id: 'in', category: 'Salary', amount: 500, type: TransactionType.income),
      ]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final spent = tester.widget<Text>(find.text('\u2212R\u00A0100,00'));
      final earned = tester.widget<Text>(find.text('+R\u00A0500,00'));
      expect(spent.style?.color, AppTokens.light.ink);
      expect(earned.style?.color, AppTokens.light.positive);
    });

    testWidgets('the last recent row clears the Add button', (tester) async {
      stubFullHome();
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      // The list builds rows lazily, so scroll until the last one exists.
      // To the very end. A second jump settles the lazy list's estimate.
      final position = tester
          .state<ScrollableState>(
              find.descendant(of: find.byKey(const Key('home-list')), matching: find.byType(Scrollable)).first)
          .position;
      for (var i = 0; i < 2; i++) {
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      final last = tester.getRect(find.byKey(const ValueKey('home-recent-t4')));
      final logBar = tester.getRect(find.byKey(const Key('home-log-button')));
      expect(last.bottom, lessThanOrEqualTo(logBar.top));
      expect(find.byKey(const ValueKey('home-recent-t4')).hitTestable(), findsOneWidget);
    });

    testWidgets('liabilities on the Net worth hub are ink, not red', (tester) async {
      stubDefaults(
        netWorth: NetWorthSummary(
          totalAssets: Decimal.fromInt(200000),
          liabilitiesTotal: Decimal.fromInt(80000),
          netWorth: Decimal.fromInt(120000),
        ),
      );
      when(() => mockSummariesApi.netWorthHistory(months: any(named: 'months'))).thenAnswer((_) async => const []);
      await pumpApp(tester, const NetWorthScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final total = tester.widget<Text>(
        find.descendant(of: find.byKey(const Key('net-worth-liabilities')), matching: find.text('R\u00A080\u00A0000,00')),
      );
      expect(total.style?.color, AppTokens.light.ink);
      // Calculators come last, in their own card.
      expect(
        tester.getTopLeft(find.byKey(const Key('net-worth-calculators'))).dy,
        greaterThan(tester.getTopLeft(find.byKey(const Key('net-worth-liabilities'))).dy),
      );
    });
  });

  group('Update banner', () {
    LatestRelease release({required String buildNumber}) => LatestRelease(
          version: '1.4.0',
          buildNumber: buildNumber,
          filename: 'piggybank-1.4.0.apk',
          publishedAt: '2026-09-13T12:00:00Z',
          downloadUrl: 'http://tiaanbossies-h81m-ds2.tail886b94.ts.net/downloads/piggybank-1.4.0.apk',
        );

    testWidgets('shows when a newer build is published', (tester) async {
      stubDefaults(latestRelease: release(buildNumber: '42'));

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-update-banner')), findsOneWidget);
      expect(find.text('Update available: version 1.4.0. Tap to download'), findsOneWidget);
    });

    testWidgets('stays hidden when the current build is already up to date', (tester) async {
      stubDefaults(latestRelease: release(buildNumber: '41'));

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-update-banner')), findsNothing);
    });

    testWidgets('stays hidden when no release has ever been published', (tester) async {
      stubDefaults();

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-update-banner')), findsNothing);
    });

    testWidgets('the close button dismisses it for the rest of this session', (tester) async {
      stubDefaults(latestRelease: release(buildNumber: '42'));

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-update-banner')), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-update-banner')), findsNothing);
    });
  });

  group('Pull-to-refresh', () {
    testWidgets(
        'reloads every section independently: one failing section does not block the others',
        (tester) async {
      _useTallView(tester);
      stubDefaults(
        netWorth: _netWorth(1000),
        goals: [_goal(id: 'g1', name: 'Holiday')],
        budgets: [_budget(id: 'b1', category: 'Groceries')],
        recentTransactions: [_transaction(id: 't1', category: 'Coffee')],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.text('R 1 000,00'), findsOneWidget);
      expect(find.text('Holiday'), findsOneWidget);
      expect(find.text('Merchant-t1'), findsOneWidget);

      // After the refresh, the budgets behind the hero fail; everything else
      // gets fresh data, which proves it was really re-fetched.
      when(() => mockSummariesApi.netWorth()).thenAnswer((_) async => _netWorth(2000));
      when(() => mockBudgetsApi.progress(any())).thenThrow(Exception('budgets boom'));
      when(() => mockGoalsApi.list()).thenAnswer((_) async => [_goal(id: 'g2', name: 'New car')]);
      when(() => mockTransactionsApi.list(limit: any(named: 'limit')))
          .thenAnswer((_) async => TransactionsPage(total: 1, items: [_transaction(id: 't2', category: 'Rent')]));

      // `.show()` only completes once its retract animation runs, which
      // needs pump(); awaiting it directly deadlocks the test.
      unawaited(tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show());
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();

      expect(find.text('R 2 000,00'), findsOneWidget);
      expect(find.text('New car'), findsOneWidget);
      expect(find.text('Merchant-t2'), findsOneWidget);
      // DEC-025: a failed refresh keeps the last figure and says so in the status slot.
      expect(find.text("Couldn't load this month's budgets"), findsNothing);
      expect(find.byKey(const Key('hero-status')), findsOneWidget);
      expect(find.byKey(const Key('hero-retry')), findsOneWidget);
    });
  });

  group('Review card', () {
    testWidgets('is hidden when nothing is waiting for review', (tester) async {
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.textContaining('to review'), findsNothing);
    });

    testWidgets('counts only pending items, not skipped_invalid ones', (tester) async {
      stubDefaults(pendingEvents: [
        _detected('a'),
        _detected('b'),
        _detected('c', status: DetectionStatus.skippedInvalid),
      ]);

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.text('2 new transactions to review'), findsOneWidget);
    });

    testWidgets('stays hidden when detection is unavailable', (tester) async {
      when(() => mockDetectionApi.listPending())
          .thenAnswer((_) async => throw const ApiError(statusCode: 403, message: 'consent required'));

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.textContaining('to review'), findsNothing);
      expect(find.textContaining('consent required'), findsNothing);
    });

    testWidgets('tapping it opens the review screen', (tester) async {
      stubDefaults(pendingEvents: [_detected('a')]);

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 new transaction to review'));
      await tester.pumpAndSettle();

      expect(find.byType(PendingReviewScreen), findsOneWidget);
    });
  });

  group('Notification access banner', () {
    testWidgets('shows on Home when capture is set up but access is off', (tester) async {
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(accessMissing: true), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notification-access-banner')), findsOneWidget);
    });

    testWidgets('hidden otherwise', (tester) async {
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notification-access-banner')), findsNothing);
    });
  });

  group('First-run card (EMU-1)', () {
    List<Override> firstRunOverrides({List<ImportJob> imports = const []}) => [
          ...overrides(),
          importHistoryProvider.overrideWith((ref) async => imports),
        ];

    testWidgets('shows on an account with no transactions and no imports', (tester) async {
      stubDefaults(recentTransactions: const []);
      await pumpApp(tester, const DashboardScreen(), overrides: firstRunOverrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-first-run')), findsOneWidget);
      expect(find.text('Import a statement'), findsOneWidget);
      expect(find.text('Switch on bank notifications'), findsOneWidget);
    });

    testWidgets('hidden once the account has a transaction', (tester) async {
      stubDefaults(recentTransactions: [_transaction(id: 't1', category: 'Coffee')]);
      await pumpApp(tester, const DashboardScreen(), overrides: firstRunOverrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-first-run')), findsNothing);
    });

    testWidgets('hidden once the account has an import, even with no transactions', (tester) async {
      stubDefaults(recentTransactions: const []);
      final job = ImportJob(
        id: 'j1',
        filename: 'statement.csv',
        status: ImportStatus.completed,
        totalRows: 10,
        importedRows: 10,
        failedRows: 0,
        autoCategorizedRows: 0,
        duplicateRows: 0,
        errorMessage: null,
        importedBalance: null,
        createdAt: DateTime(2026, 11, 1),
      );
      await pumpApp(tester, const DashboardScreen(), overrides: firstRunOverrides(imports: [job]), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-first-run')), findsNothing);
    });

    testWidgets('hidden while the import history has not loaded', (tester) async {
      stubDefaults(recentTransactions: const []);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-first-run')), findsNothing);
    });

    testWidgets('Import a statement opens the imports screen', (tester) async {
      stubDefaults(recentTransactions: const []);
      await pumpApp(tester, const DashboardScreen(), overrides: firstRunOverrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Import a statement'));
      await tester.pumpAndSettle();

      expect(find.byType(ImportsScreen), findsOneWidget);
    });

    testWidgets('Switch on bank notifications opens bank notification settings', (tester) async {
      stubDefaults(recentTransactions: const []);
      await pumpApp(tester, const DashboardScreen(), overrides: firstRunOverrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Switch on bank notifications'));
      await tester.pumpAndSettle();

      expect(find.byType(DetectionSettingsScreen), findsOneWidget);
    });
  });

  group('Home redesign (DEC-017, DEC-021, DEC-022)', () {
    testWidgets('envelopes stack in one column, most recently used first (DEC-006)', (tester) async {
      _useTallView(tester);
      stubDefaults(
        budgets: [
          _budget(id: 'b1', category: 'Groceries'),
          _budget(id: 'b2', category: 'Dining Out'),
          _budget(id: 'b3', category: 'Transport'),
        ],
        // Dining Out was spent on most recently, then Groceries.
        recentTransactions: [
          _transaction(id: 't0', category: 'Dining Out'),
          _transaction(id: 't1', category: 'Groceries'),
        ],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final dining = tester.getTopLeft(find.text('Dining Out')).dy;
      final groceries = tester.getTopLeft(find.text('Groceries')).dy;
      final transport = tester.getTopLeft(find.text('Transport')).dy;
      expect(dining, lessThan(groceries));
      expect(groceries, lessThan(transport));
      // One column: every name starts at the same x.
      expect(tester.getTopLeft(find.text('Transport')).dx, tester.getTopLeft(find.text('Dining Out')).dx);
    });

    testWidgets('envelope tiles carry the shared tonal fill with no shadow or border (DEC-021)', (tester) async {
      _useTallView(tester);
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries')]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final tiles = tester.widgetList<Material>(
        find.descendant(of: find.byKey(const Key('home-vessels')), matching: find.byType(Material)),
      );
      expect(tiles, isNotEmpty);
      expect(tiles.every((m) => m.elevation == 0), isTrue);
      expect(tiles.any((m) => m.color == AppTokens.light.surfaceRaised), isTrue);
    });

    testWidgets('an over-budget envelope says so in words, not colour alone (DEC-017)', (tester) async {
      _useTallView(tester);
      stubDefaults(
        budgets: [_budget(id: 'b1', category: 'Dining Out', overBudget: true, remaining: -180)],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.text('−${formatZAR(180)} over'), findsOneWidget);
    });

    testWidgets('DEC-021: envelope tiles are outlined only under high contrast', (tester) async {
      _useTallView(tester);
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries')]);
      BorderStyle outline() => (tester
                  .widget<Material>(find.ancestor(of: find.text('Groceries'), matching: find.byType(Material)).first)
                  .shape! as RoundedRectangleBorder)
              .side
              .style;

      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      expect(outline(), BorderStyle.none);

      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(highContrast: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pumpAndSettle();
      expect(outline(), BorderStyle.solid);
    });

    testWidgets('DEC-008: tapping an envelope opens its detail, and back returns Home', (tester) async {
      stubDefaults(
        budgets: [_budget(id: 'b1', category: 'Groceries')],
        recentTransactions: [_transaction(id: 't1', category: 'Groceries')],
      );
      when(() => mockTransactionsApi.list(
            transactionType: TransactionType.expense,
            category: 'Groceries',
            dateFrom: any(named: 'dateFrom'),
            dateTo: any(named: 'dateTo'),
            limit: 200,
          )).thenAnswer((_) async => TransactionsPage(total: 1, items: [_transaction(id: 'e1', category: 'Groceries')]));
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Groceries'));
      await tester.pumpAndSettle();
      expect(find.byType(EnvelopeScreen), findsOneWidget);
      expect(find.text('Merchant-e1'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(EnvelopeScreen), findsNothing);
    });

    testWidgets('the envelope lists only what its budget counts', (tester) async {
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Car')]);
      // The server's filter matches substrings and keeps transfer legs.
      when(() => mockTransactionsApi.list(
            transactionType: TransactionType.expense,
            category: 'Car',
            dateFrom: any(named: 'dateFrom'),
            dateTo: any(named: 'dateTo'),
            limit: 200,
          )).thenAnswer((_) async => TransactionsPage(total: 3, items: [
            _transaction(id: 'own', category: 'Car'),
            _transaction(id: 'other', category: 'Healthcare'),
            Transaction.fromJson({
              'id': 'move',
              'transaction_type': 'expense',
              'category': 'Car',
              'amount': '3000',
              'transaction_date': '2026-10-01',
              'merchant_name': 'Merchant-move',
              'transfer_pair_id': 'pair-1',
            }),
          ]));
      await pumpApp(tester, const EnvelopeScreen(budgetId: 'b1'), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.text('Merchant-own'), findsOneWidget);
      expect(find.text('Merchant-other'), findsNothing);
      expect(find.text('Merchant-move'), findsNothing);
    });

    testWidgets('the envelope asks for the same pay period its budget counts', (tester) async {
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Car')]);
      when(() => mockTransactionsApi.list(
            transactionType: TransactionType.expense,
            category: 'Car',
            dateFrom: any(named: 'dateFrom'),
            dateTo: any(named: 'dateTo'),
            limit: 200,
          )).thenAnswer((_) async => const TransactionsPage(total: 0, items: []));
      await pumpApp(tester, const EnvelopeScreen(budgetId: 'b1'), overrides: [
        ...overrides(),
        payPeriodForLabelProvider.overrideWith(
            (ref, label) => PayPeriod(label: label, start: DateTime(2000, 1, 25), end: DateTime(2000, 2, 24))),
      ], useAppTheme: true);
      await tester.pumpAndSettle();

      final windows = verify(() => mockTransactionsApi.list(
            transactionType: TransactionType.expense,
            category: 'Car',
            dateFrom: captureAny(named: 'dateFrom'),
            dateTo: captureAny(named: 'dateTo'),
            limit: 200,
          )).captured;
      expect(windows.toSet(), {DateTime(2000, 1, 25), DateTime(2000, 2, 24)});
    });

    testWidgets('DEC-005: four envelopes, then See all opens Plan on Budgets', (tester) async {
      stubDefaults(budgets: [for (var i = 0; i < 6; i++) _budget(id: 'b$i', category: 'Env$i')]);
      await pumpRouted(tester);
      expect(find.text('Env3'), findsOneWidget);
      expect(find.text('Env4'), findsNothing);

      final seeAll = find.byKey(const Key('home-envelopes-see-all'));
      await tester.ensureVisible(seeAll);
      await tester.pumpAndSettle();
      await tester.tap(seeAll);
      await tester.pumpAndSettle();

      expect(find.text('Plan route'), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(find.text('Plan route')));
      expect(container.read(planSegmentProvider), PlanSegment.budgets);
    });

    testWidgets('DEC-030: near the line with a spend today, one foot line, silent to readers', (tester) async {
      _useTallView(tester);
      final semantics = tester.ensureSemantics();
      stubDefaults(
        budgets: [_budget(id: 'b1', category: 'Groceries', remaining: 100)],
        todayExpenses: [_transaction(id: 'd1', category: 'Coffee', amount: 38.5)],
      );
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final line = find.byKey(const Key('home-penny-line'));
      expect(line, findsOneWidget);
      expect(tester.widget<Text>(line).data!.split(RegExp(r'\s+')).length, lessThanOrEqualTo(18));
      expect(find.bySemanticsLabel(RegExp('a day keeps you')), findsNothing);
      semantics.dispose();
    });

    testWidgets('the log control is pinned 48 dp tall, at least 8 dp below the list (DEC-022)', (tester) async {
      _useTallView(tester);
      stubDefaults(budgets: [_budget(id: 'b1', category: 'Groceries')]);
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final button = tester.getRect(find.byKey(const Key('home-log-button')));
      final list = tester.getRect(find.byKey(const Key('home-list')));
      expect(button.height, greaterThanOrEqualTo(48));
      expect(button.top - list.bottom, greaterThanOrEqualTo(8));
    });

    testWidgets('Home status bar icons are dark on the light canvas', (tester) async {
      stubDefaults();
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(region.value.statusBarIconBrightness, Brightness.dark);
      expect(region.value.statusBarColor, Colors.transparent);
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.systemOverlayStyle?.statusBarIconBrightness, Brightness.dark);
    });

    testWidgets('Loan calculators is no longer on Home', (tester) async {
      stubDefaults();
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      expect(find.text('Loan calculators'), findsNothing);
      expect(find.byKey(const Key('home-calculators')), findsNothing);
    });

    test('envelope text clears 4.5:1 on the tonal fill in both modes (DEC-021)', () {
      double contrast(Color a, Color b) {
        final l1 = a.computeLuminance();
        final l2 = b.computeLuminance();
        return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
      }

      for (final t in [AppTokens.light, AppTokens.dark]) {
        for (final ink in [t.ink, t.muted, t.danger]) {
          expect(contrast(ink, t.surfaceRaised), greaterThanOrEqualTo(4.5));
        }
      }
    });
  });

  group('Quick add', () {
    testWidgets('the Add button opens the add-transaction sheet from Home', (tester) async {
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('home-log-button')));
      await tester.pumpAndSettle();

      expect(find.byType(TransactionSheet), findsOneWidget);
      expect(find.text('Add transaction'), findsOneWidget);
    });

    testWidgets('a Home log carries the haptic flag on (DEC-024)', (tester) async {
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('home-log-button')));
      await tester.pumpAndSettle();

      expect(tester.widget<TransactionSheet>(find.byType(TransactionSheet)).haptic, isTrue);
    });

    testWidgets('the silent control arm turns the Home log haptic off (DEC-024)', (tester) async {
      await pumpApp(
        tester,
        const DashboardScreen(),
        overrides: [...overrides(), homeLogHapticProvider.overrideWithValue(false)],
        useAppTheme: true,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('home-log-button')));
      await tester.pumpAndSettle();

      expect(tester.widget<TransactionSheet>(find.byType(TransactionSheet)).haptic, isFalse);
    });
  });

  group('Savings card (cost-cutting item 2)', () {
    testWidgets('hidden when the overview fails to load', (tester) async {
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      expect(find.textContaining('Set a savings target'), findsNothing);
      expect(find.textContaining('gap'), findsNothing);
    });

    testWidgets('invites a target when none is set', (tester) async {
      when(() => mockSavingsApi.overview()).thenAnswer((_) async => _savings());
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      expect(find.text('Set a savings target'), findsOneWidget);
    });

    testWidgets('shows the gap to the target', (tester) async {
      when(() => mockSavingsApi.overview()).thenAnswer((_) async => _savings(target: _rent));
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      expect(find.text('Rent: gap R\u00A01\u00A0500,00'), findsOneWidget);
      expect(find.text('Tap to find costs to cut'), findsOneWidget);
    });

    testWidgets('says when the target is met', (tester) async {
      when(() => mockSavingsApi.overview())
          .thenAnswer((_) async => _savings(target: _rent, gap: '0.00', met: true));
      await pumpApp(tester, const DashboardScreen(), overrides: overrides(), useAppTheme: true);
      await tester.pumpAndSettle();
      expect(find.text('Rent: target met this month'), findsOneWidget);
      expect(find.byType(MascotMoment), findsNothing);
      expect(find.byIcon(Icons.savings_outlined), findsOneWidget);
    });

    testWidgets('See all switches to the Transactions tab', (tester) async {
      when(() => mockSavingsApi.overview()).thenAnswer((_) async => _savings(target: _rent));
      await pumpRouted(tester);
      await tester.scrollUntilVisible(find.text('See all'), 300);
      await tester.ensureVisible(find.text('See all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();
      expect(find.text('Transactions route'), findsOneWidget);
    });

    testWidgets('opens Plan on the Savings segment in one tap', (tester) async {
      when(() => mockSavingsApi.overview()).thenAnswer((_) async => _savings(target: _rent));
      when(() => mockSavingsApi.listRecurring()).thenAnswer((_) async => const []);
      await pumpRouted(tester);

      await tester.tap(find.text('Rent: gap R 1 500,00'));
      await tester.pumpAndSettle();

      expect(find.text('Plan route'), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(find.text('Plan route')));
      expect(container.read(planSegmentProvider), PlanSegment.savings);
    });
  });
}
