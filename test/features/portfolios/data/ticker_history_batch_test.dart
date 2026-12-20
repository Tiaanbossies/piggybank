import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/api/api_client.dart';
import 'package:piggybank/features/portfolios/data/portfolios_api.dart';
import 'package:piggybank/features/portfolios/models/ticker_history.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int code, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

PortfoliosApi _api(_Adapter adapter) {
  final client = ApiClient(
    baseUrl: 'https://api.test',
    getAccessToken: () => 'token',
    refreshAccessToken: () async => false,
    onSessionExpired: () {},
  );
  client.dio.httpClientAdapter = adapter;
  return PortfoliosApi(client);
}

void main() {
  test('a batch is one GET, and a failing ticker comes back as its own error item', () async {
    final seen = <RequestOptions>[];
    final api = _api(_Adapter((options) async {
      seen.add(options);
      return _json(200, {
        'period': '1y',
        'items': [
          {
            'ticker': 'NPN.JO',
            'name': 'Naspers',
            'currency': 'ZAR',
            'data': [
              {'price_date': '2026-01-02', 'close': '100.5'},
            ],
            'as_of': '2026-12-19T15:00:00+00:00',
            'is_stale': false,
          },
          {
            'ticker': 'ZZZZ',
            'name': 'ZZZZ',
            'currency': 'USD',
            'data': <Object>[],
            'as_of': null,
            'is_stale': true,
            'error': 'Ticker not found.',
          },
        ],
      });
    }));

    final items = await api.tickerHistoryBatch(['NPN.JO', 'ZZZZ'], period: '1y');

    expect(seen, hasLength(1));
    expect(seen.single.uri.path, '/portfolios/ticker-history/batch');
    expect(seen.single.queryParameters['tickers'], 'NPN.JO,ZZZZ');
    expect(seen.single.queryParameters['period'], '1y');

    expect(items[0].error, isNull);
    expect(items[0].history!.name, 'Naspers');
    expect(items[0].history!.isStale, isFalse);
    expect(items[1].history, isNull);
    expect(items[1].error, 'Ticker not found.');
  });

  test('as_of and is_stale fall back to null and false when the backend omits them', () {
    final history = TickerHistory.fromJson({'ticker': 'AAPL', 'name': 'Apple', 'currency': 'USD', 'data': <Object>[]});

    expect(history.asOf, isNull);
    expect(history.isStale, isFalse);
  });

  test('as_of parses to a DateTime and is_stale to true', () {
    final history = TickerHistory.fromJson({
      'ticker': 'AAPL',
      'name': 'Apple',
      'currency': 'USD',
      'data': <Object>[],
      'as_of': '2026-12-19T15:00:00+00:00',
      'is_stale': true,
    });

    expect(history.asOf, DateTime.utc(2026, 12, 19, 15));
    expect(history.isStale, isTrue);
  });

  test('a cancelled batch surfaces the dio cancel error, not a network ApiError', () async {
    final token = CancelToken();
    final api = _api(_Adapter((options) async {
      token.cancel();
      throw DioException(requestOptions: options, type: DioExceptionType.cancel);
    }));

    await expectLater(
      api.tickerHistoryBatch(['AAPL'], period: '1y', cancelToken: token),
      throwsA(isA<DioException>().having((e) => e.type, 'type', DioExceptionType.cancel)),
    );
  });
}
