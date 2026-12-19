import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/api/api_config.dart';

// F-11: a release build must not talk to the backend over plain http.
void main() {
  test('release builds accept an https URL', () {
    expect(ApiConfig.resolve('https://piggybank.fynboscreative.co.za/api', isRelease: true),
        'https://piggybank.fynboscreative.co.za/api');
  });

  test('release builds reject an http URL with a StateError', () {
    expect(
      () => ApiConfig.resolve('http://10.0.2.2:8000/api', isRelease: true),
      throwsA(isA<StateError>()),
    );
  });

  test('debug and profile builds may use http (emulator backend)', () {
    expect(ApiConfig.resolve('http://10.0.2.2:8000/api', isRelease: false), 'http://10.0.2.2:8000/api');
  });
}
