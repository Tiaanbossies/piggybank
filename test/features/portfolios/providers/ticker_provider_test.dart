import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:piggybank/features/portfolios/data/portfolios_api.dart';
import 'package:piggybank/features/portfolios/models/ticker_history.dart';
import 'package:piggybank/features/portfolios/providers/portfolios_provider.dart';
import 'package:piggybank/features/portfolios/providers/ticker_provider.dart';

class _MockApi extends Mock implements PortfoliosApi {}

void main() {
  late _MockApi api;

  setUp(() {
    api = _MockApi();
    when(() => api.tickerHistory(any(), period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
        .thenAnswer((i) async => TickerHistory(
              ticker: i.positionalArguments.first as String,
              name: 'Apple',
              currency: 'USD',
              data: const [],
            ));
  });

  // Reads the provider, closes the only listener, then reads it again:
  // a second API call means the first result was disposed, not kept.
  Future<void> readTwice(String period) async {
    final container = ProviderContainer(overrides: [portfoliosApiProvider.overrideWithValue(api)]);
    addTearDown(container.dispose);
    final key = (ticker: 'AAPL', period: period);

    final sub = container.listen(tickerHistoryProvider(key), (_, _) {});
    await container.read(tickerHistoryProvider(key).future);
    sub.close();
    await Future<void>.delayed(Duration.zero);
    container.read(tickerHistoryProvider(key));
  }

  test('a 1mo sparkline history stays cached after its last listener closes', () async {
    await readTwice('1mo');

    verify(() => api.tickerHistory('AAPL', period: '1mo', cancelToken: any(named: 'cancelToken'))).called(1);
  });

  // testWidgets for its fake clock: pump moves the eviction timer on.
  testWidgets('an unwatched 1mo sparkline is dropped after the TTL, and a re-watch resets it', (tester) async {
    final container = ProviderContainer(overrides: [portfoliosApiProvider.overrideWithValue(api)]);
    const key = (ticker: 'AAPL', period: '1mo');
    Future<void> visit() async {
      final sub = container.listen(tickerHistoryProvider(key), (_, _) {});
      await tester.pump();
      sub.close();
      await tester.pump();
    }

    // Counts the calls made since the last count.
    int calls() => verify(() => api.tickerHistory('AAPL', period: '1mo', cancelToken: any(named: 'cancelToken'))).callCount;

    await visit();
    await tester.pump(sparklineTtl - const Duration(minutes: 1));
    await visit();
    await tester.pump(sparklineTtl - const Duration(minutes: 1));
    await visit();
    expect(calls(), 1, reason: 'each visit inside the TTL restarts it');

    await tester.pump(sparklineTtl + const Duration(seconds: 1));
    await visit();
    expect(calls(), 1, reason: 'dropped, so fetched again');
    container.dispose();
  });

  test('a 3mo history is refetched once its last listener closes', () async {
    await readTwice('3mo');

    verify(() => api.tickerHistory('AAPL', period: '3mo', cancelToken: any(named: 'cancelToken'))).called(2);
  });
}
