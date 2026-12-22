import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:piggybank/core/api/api_error.dart';
import 'package:piggybank/features/portfolios/data/portfolios_api.dart';
import 'package:piggybank/features/portfolios/models/comparison_entry.dart';
import 'package:piggybank/features/portfolios/models/ticker_history.dart';
import 'package:piggybank/features/portfolios/providers/comparison_provider.dart';
import 'package:piggybank/features/portfolios/providers/portfolios_provider.dart';

class _MockApi extends Mock implements PortfoliosApi {}

TickerHistory _history(String ticker, {int points = 0}) => TickerHistory(
      ticker: ticker,
      name: '$ticker Inc',
      currency: 'ZAR',
      data: [
        for (var i = 0; i < points; i++)
          PricePoint(date: DateTime(2026, 1, i + 1), close: Decimal.parse('${100 + i}')),
      ],
    );

DioException _cancelled() => DioException(
      requestOptions: RequestOptions(path: '/portfolios/ticker-history'),
      type: DioExceptionType.cancel,
    );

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
  });

  ProviderContainer makeContainer() {
    final container = ProviderContainer(overrides: [portfoliosApiProvider.overrideWithValue(api)]);
    addTearDown(container.dispose);
    container.listen(comparisonControllerProvider, (_, _) {});
    return container;
  }

  ComparisonEntry entryFor(ProviderContainer c, String ticker) =>
      c.read(comparisonControllerProvider).entries.singleWhere((e) => e.ticker == ticker);

  group('rapid sequential adds', () {
    test('each add keeps its own request: a slow first add does not block or lose a fast second one', () async {
      final container = makeContainer();
      final notifier = container.read(comparisonControllerProvider.notifier);
      final slow = Completer<TickerHistory>();
      when(() => api.tickerHistory('AAA', period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) => slow.future);

      final first = notifier.addTicker('AAA');
      await notifier.addTicker('BBB');

      expect(entryFor(container, 'BBB').loading, isFalse);
      expect(entryFor(container, 'BBB').name, 'BBB Inc');
      expect(entryFor(container, 'AAA').loading, isTrue);

      slow.complete(_history('AAA'));
      await first;
      expect(entryFor(container, 'AAA').name, 'AAA Inc');
      expect(entryFor(container, 'AAA').error, isNull);
    });

    test('removing one ticker cancels only its own request', () async {
      final container = makeContainer();
      final notifier = container.read(comparisonControllerProvider.notifier);
      final tokens = <String, CancelToken>{};
      final hold = Completer<TickerHistory>();
      when(() => api.tickerHistory(any(), period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
          .thenAnswer((i) {
        tokens[i.positionalArguments.first as String] = i.namedArguments[#cancelToken] as CancelToken;
        return hold.future;
      });

      final aaa = notifier.addTicker('AAA');
      final bbb = notifier.addTicker('BBB');
      await pumpEventQueue();

      notifier.removeTicker(entryFor(container, 'AAA').id);
      expect(tokens['AAA']!.isCancelled, isTrue);
      expect(tokens['BBB']!.isCancelled, isFalse);

      hold.completeError(_cancelled());
      await Future.wait([aaa, bbb]);
    });

    test('a cancelled add never marks any entry as failed', () async {
      final container = makeContainer();
      final notifier = container.read(comparisonControllerProvider.notifier);
      final hold = Completer<TickerHistory>();
      when(() => api.tickerHistory('AAA', period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) => hold.future);

      final aaa = notifier.addTicker('AAA');
      await notifier.addTicker('BBB');
      notifier.removeTicker(entryFor(container, 'AAA').id);
      hold.completeError(_cancelled());
      await aaa;

      final entries = container.read(comparisonControllerProvider).entries;
      expect(entries.map((e) => e.ticker), ['BBB']);
      expect(entries.single.error, isNull);
    });
  });

  group('retry on a failed chip', () {
    test('tapping a failed chip refetches only that ticker and clears its error', () async {
      final container = makeContainer();
      final notifier = container.read(comparisonControllerProvider.notifier);
      var calls = 0;
      when(() => api.tickerHistory('TSLA', period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) {
        calls++;
        if (calls == 1) {
          return Future<TickerHistory>.error(const ApiError(statusCode: 503, message: 'Market data unavailable'));
        }
        return Future.value(_history('TSLA', points: 2));
      });
      await notifier.addTicker('TSLA');
      await notifier.addTicker('AMZN');
      final failedId = entryFor(container, 'TSLA').id;
      expect(entryFor(container, 'TSLA').error, 'Market data unavailable');

      await notifier.retryTicker(failedId);

      final tsla = entryFor(container, 'TSLA');
      expect(tsla.error, isNull);
      expect(tsla.loading, isFalse);
      expect(tsla.data, hasLength(2));
      expect(calls, 2);
      verify(() => api.tickerHistory('AMZN', period: any(named: 'period'), cancelToken: any(named: 'cancelToken')))
          .called(1);
    });

    test('retry does nothing for an entry that is not failed', () async {
      final container = makeContainer();
      final notifier = container.read(comparisonControllerProvider.notifier);
      await notifier.addTicker('MSFT');
      clearInteractions(api);

      await notifier.retryTicker(entryFor(container, 'MSFT').id);

      verifyNever(() => api.tickerHistory(any(), period: any(named: 'period'), cancelToken: any(named: 'cancelToken')));
    });
  });

  group('period switch while adds are in flight', () {
    test('a late result from the old period is discarded in favour of the batch', () async {
      final container = makeContainer();
      final notifier = container.read(comparisonControllerProvider.notifier);
      final oldPeriod = Completer<TickerHistory>();
      when(() => api.tickerHistory('AAA', period: '1y', cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) => oldPeriod.future);
      when(() => api.tickerHistoryBatch(any(), period: '5y', cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) async => [TickerHistoryBatchItem(ticker: 'AAA', history: _history('AAA', points: 5))]);

      final add = notifier.addTicker('AAA');
      await notifier.setPeriod(ComparisonPeriod.fiveYears);
      oldPeriod.complete(_history('AAA', points: 1));
      await add;

      expect(entryFor(container, 'AAA').data, hasLength(5));
      expect(entryFor(container, 'AAA').loading, isFalse);
    });

    test('a ticker added during a period switch is not left empty when the batch lands', () async {
      final container = makeContainer();
      final notifier = container.read(comparisonControllerProvider.notifier);
      await notifier.addTicker('AAA');
      final batch = Completer<List<TickerHistoryBatchItem>>();
      when(() => api.tickerHistoryBatch(any(), period: '5y', cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) => batch.future);
      when(() => api.tickerHistory('BBB', period: '5y', cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) async => _history('BBB', points: 3));

      final switching = notifier.setPeriod(ComparisonPeriod.fiveYears);
      await notifier.addTicker('BBB');
      batch.complete([TickerHistoryBatchItem(ticker: 'AAA', history: _history('AAA', points: 4))]);
      await switching;

      final bbb = entryFor(container, 'BBB');
      expect(bbb.loading, isFalse);
      expect(bbb.error, isNull);
      expect(bbb.data, hasLength(3), reason: 'BBB was not in the batch, so its own 5y result must stand');
      expect(entryFor(container, 'AAA').data, hasLength(4));
    });
  });
}
