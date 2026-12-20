import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:piggybank/features/portfolios/data/portfolios_api.dart';
import 'package:piggybank/features/portfolios/models/comparison_entry.dart';
import 'package:piggybank/features/portfolios/models/ticker_history.dart';
import 'package:piggybank/features/portfolios/providers/comparison_provider.dart';
import 'package:piggybank/features/portfolios/providers/portfolios_provider.dart';

class _MockApi extends Mock implements PortfoliosApi {}

TickerHistory _history(String ticker) => TickerHistory(ticker: ticker, name: '$ticker Inc', currency: 'ZAR', data: const []);

void main() {
  late _MockApi api;

  setUpAll(() {
    registerFallbackValue(<String>[]);
  });

  setUp(() {
    api = _MockApi();
    when(() => api.tickerLookup(any(), cancelToken: any(named: 'cancelToken'))).thenAnswer((_) async => null);
    when(() => api.tickerHistory(any(), period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
        .thenAnswer((i) async => _history(i.positionalArguments.first as String));
    when(() => api.tickerHistoryBatch(any(), period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
        .thenAnswer((i) async {
      final tickers = i.positionalArguments.first as List<String>;
      return [for (final t in tickers) TickerHistoryBatchItem(ticker: t, history: _history(t))];
    });
  });

  ProviderContainer makeContainer() {
    final container = ProviderContainer(overrides: [portfoliosApiProvider.overrideWithValue(api)]);
    addTearDown(container.dispose);
    container.listen(comparisonControllerProvider, (_, _) {});
    return container;
  }

  test('adding a ticker runs history and lookup together and fills the entry', () async {
    final container = makeContainer();

    await container.read(comparisonControllerProvider.notifier).addTicker('msft');

    final entry = container.read(comparisonControllerProvider).entries.single;
    expect(entry.ticker, 'MSFT');
    expect(entry.name, 'MSFT Inc');
    expect(entry.loading, isFalse);
    expect(entry.error, isNull);
    verify(() => api.tickerHistory('MSFT', period: '1y', cancelToken: any(named: 'cancelToken'))).called(1);
    verify(() => api.tickerLookup('MSFT', cancelToken: any(named: 'cancelToken'))).called(1);
  });

  test('a failing lookup does not fail the add', () async {
    when(() => api.tickerLookup(any(), cancelToken: any(named: 'cancelToken'))).thenThrow(Exception('lookup down'));
    final container = makeContainer();

    await container.read(comparisonControllerProvider.notifier).addTicker('AAA');

    final entry = container.read(comparisonControllerProvider).entries.single;
    expect(entry.name, 'AAA Inc');
    expect(entry.error, isNull);
    expect(entry.lookup, isNull);
  });

  test('switching period sends one batch request for every entry, not one per ticker', () async {
    final container = makeContainer();
    final notifier = container.read(comparisonControllerProvider.notifier);
    await notifier.addTicker('AAA');
    await notifier.addTicker('BBB');
    clearInteractions(api);

    await notifier.setPeriod(ComparisonPeriod.threeYears);

    verify(() => api.tickerHistoryBatch(['AAA', 'BBB'], period: '3y', cancelToken: any(named: 'cancelToken')))
        .called(1);
    verifyNever(() => api.tickerHistory(any(), period: '3y', cancelToken: any(named: 'cancelToken')));
  });

  test('a per-ticker error item marks only that entry', () async {
    final container = makeContainer();
    final notifier = container.read(comparisonControllerProvider.notifier);
    await notifier.addTicker('AAA');
    await notifier.addTicker('BBB');
    when(() => api.tickerHistoryBatch(any(), period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
        .thenAnswer((_) async => [
              const TickerHistoryBatchItem(ticker: 'AAA', error: 'Ticker not found.'),
              TickerHistoryBatchItem(ticker: 'BBB', history: _history('BBB')),
            ]);

    await notifier.setPeriod(ComparisonPeriod.sixMonths);

    final entries = container.read(comparisonControllerProvider).entries;
    expect(entries[0].error, 'Ticker not found.');
    expect(entries[0].loading, isFalse);
    expect(entries[1].error, isNull);
    expect(entries[1].loading, isFalse);
  });

  test('a rapid second period switch cancels the first batch request', () async {
    final tokens = <CancelToken>[];
    final container = makeContainer();
    final notifier = container.read(comparisonControllerProvider.notifier);
    await notifier.addTicker('AAA');
    when(() => api.tickerHistoryBatch(any(), period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
        .thenAnswer((i) {
      tokens.add(i.namedArguments[#cancelToken] as CancelToken);
      return Completer<List<TickerHistoryBatchItem>>().future;
    });

    unawaited(notifier.setPeriod(ComparisonPeriod.threeMonths));
    unawaited(notifier.setPeriod(ComparisonPeriod.sixMonths));
    await Future<void>.delayed(Duration.zero);

    expect(tokens, hasLength(2));
    expect(tokens.first.isCancelled, isTrue);
    expect(tokens.last.isCancelled, isFalse);
  });

  test('disposing the controller cancels its in-flight add', () async {
    final tokens = <CancelToken>[];
    when(() => api.tickerHistory(any(), period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
        .thenAnswer((i) {
      tokens.add(i.namedArguments[#cancelToken] as CancelToken);
      return Completer<TickerHistory>().future;
    });
    final container = ProviderContainer(overrides: [portfoliosApiProvider.overrideWithValue(api)]);
    container.listen(comparisonControllerProvider, (_, _) {});

    unawaited(container.read(comparisonControllerProvider.notifier).addTicker('AAA'));
    await Future<void>.delayed(Duration.zero);
    container.dispose();

    expect(tokens.single.isCancelled, isTrue);
  });
}
