import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/api/api_client.dart';
import 'package:piggybank/core/config/remote_config.dart';
import 'package:piggybank/core/config/remote_config_repository.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

/// Per-request fake adapter, so each test decides the wire outcome.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._handler);
  final _Handler _handler;
  final requestLog = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    requestLog.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object data) {
  return ResponseBody.fromString(jsonEncode(data), status, headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  });
}

DioException _connectionError(RequestOptions options) => DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: 'SocketException: network unreachable',
    );

const _validBody = {
  'flags': {
    'ai_features_enabled': false,
    'beta_free_pro_enabled': true,
    'weekly_summary_enabled': false,
    'paid_pro_enabled': true,
  },
  'min_supported_build': 17,
};

void main() {
  late _FakeAdapter adapter;

  RemoteConfigRepository repoWith(_Handler handler, {Duration timeout = const Duration(seconds: 4)}) {
    adapter = _FakeAdapter(handler);
    final client = ApiClient(
      baseUrl: 'https://api.test/api',
      getAccessToken: () => null,
      refreshAccessToken: () async => false,
      onSessionExpired: () {},
    );
    client.dio.httpClientAdapter = adapter;
    return RemoteConfigRepository(client, timeout: timeout);
  }

  test('a 200 response is parsed, requested from /config, and returned', () async {
    final repo = repoWith((_) async => _json(200, _validBody));

    final config = await repo.load();

    expect(adapter.requestLog.single.path, endsWith('/config'));
    expect(config.paidProEnabled, isTrue);
    expect(config.betaFreeProEnabled, isTrue);
    expect(config.minSupportedBuild, 17);
  });

  test('a 404 from an older backend resolves to RemoteConfig.defaults', () async {
    final repo = repoWith((_) async => _json(404, {'detail': 'Not Found'}));

    final config = await repo.load();

    expect(config.minSupportedBuild, RemoteConfig.defaults.minSupportedBuild);
    expect(config.aiFeaturesEnabled, RemoteConfig.defaults.aiFeaturesEnabled);
    expect(config.paidProEnabled, RemoteConfig.defaults.paidProEnabled);
  });

  test('a SocketException-style connection failure resolves to RemoteConfig.defaults', () async {
    final repo = repoWith((options) async => throw _connectionError(options));

    final config = await repo.load();

    expect(config.paidProEnabled, isFalse);
    expect(config.minSupportedBuild, 1);
    expect(config.aiFeaturesEnabled, isTrue);
  });

  test('a hung request times out and resolves to RemoteConfig.defaults', () async {
    final never = Completer<ResponseBody>();
    final repo = repoWith((_) => never.future, timeout: const Duration(milliseconds: 20));

    final config = await repo.load();

    expect(config.minSupportedBuild, 1);
    expect(config.paidProEnabled, isFalse);
  });

  test('a non-object body resolves to RemoteConfig.defaults instead of throwing', () async {
    final repo = repoWith((_) async => _json(200, ['not', 'an', 'object']));

    final config = await repo.load();

    expect(config.minSupportedBuild, 1);
    expect(config.paidProEnabled, isFalse);
  });

  test('when a later call fails, it returns the last value that loaded this session', () async {
    var calls = 0;
    final repo = repoWith((options) async {
      calls++;
      if (calls == 1) return _json(200, _validBody);
      throw _connectionError(options);
    });

    final first = await repo.load();
    final second = await repo.load();

    expect(first.paidProEnabled, isTrue);
    expect(second.paidProEnabled, isTrue, reason: 'offline must keep the cached value, not reset to defaults');
    expect(second.minSupportedBuild, 17);
  });
}
