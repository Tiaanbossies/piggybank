import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/api/api_client.dart';

DioException _dioError(DioExceptionType type, {int? status}) {
  final options = RequestOptions(path: '/accounts/');
  return DioException(
    requestOptions: options,
    type: type,
    response: status == null ? null : Response<void>(requestOptions: options, statusCode: status),
  );
}

void main() {
  group('ApiClient.errorFrom', () {
    test('a connection failure with no response is a typed network error', () {
      final error = ApiClient.errorFrom(_dioError(DioExceptionType.connectionError));

      expect(error.isNetwork, true);
      expect(error.message, 'No connection. Check your network, then try again.');
    });

    test('a timeout with no response says the server is slow, not that you are offline', () {
      final error = ApiClient.errorFrom(_dioError(DioExceptionType.connectionTimeout));

      expect(error.isNetwork, true);
      expect(error.message, 'The server is taking too long to respond. Try again.');
    });

    test('an HTTP error response is not a network error', () {
      final error = ApiClient.errorFrom(_dioError(DioExceptionType.badResponse, status: 500));

      expect(error.isNetwork, false);
      expect(error.statusCode, 500);
    });
  });
}
