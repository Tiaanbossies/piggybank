/// API base URL config.
///
/// The default is the production backend on the Absolute VPS, served over HTTPS.
/// No tailnet fallback: the app reaches it directly, without Tailscale.
///
/// Override at build/run time with `--dart-define=API_BASE_URL=http://10.0.2.2:8000/api`
/// to point at a local Docker Desktop backend from the Android emulator instead.
abstract final class ApiConfig {
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://piggybank.fynboscreative.co.za/api',
  );
}
