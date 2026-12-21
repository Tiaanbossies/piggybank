import 'package:flutter/foundation.dart';

/// API base URL config.
///
/// The default is the production backend on the Absolute VPS, served over HTTPS.
/// No tailnet fallback: the app reaches it directly, without Tailscale.
///
/// Override at build/run time with `--dart-define=API_BASE_URL=http://10.0.2.2:8000/api`
/// to point at a local Docker Desktop backend from the Android emulator instead.
///
/// Release builds refuse a non-https URL (F-11): a release that reads an
/// `http://` override throws at first use instead of sending credentials in clear.
abstract final class ApiConfig {
  static const _configured = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://piggybank.fynboscreative.co.za/api',
  );

  static final baseUrl = resolve(_configured, isRelease: kReleaseMode);

  /// Returns [url] unchanged, or throws a [StateError] for a release build that is not https.
  static String resolve(String url, {required bool isRelease}) {
    if (isRelease && !url.startsWith('https://')) {
      throw StateError('API_BASE_URL must use https:// in a release build.');
    }
    return url;
  }
}
