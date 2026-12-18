import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';
import 'remote_config.dart';

/// Fetches `GET /api/config` and never throws.
///
/// Any failure (offline, timeout, a 404 from an older backend, a malformed
/// body) resolves to the last value that loaded this session, or to
/// [RemoteConfig.defaults] if none has. A flag read must never block launch
/// or surface an error to the user.
class RemoteConfigRepository {
  RemoteConfigRepository(this._client, {this.timeout = const Duration(seconds: 4)});

  final ApiClient _client;
  final Duration timeout;
  RemoteConfig? _lastKnown;

  Future<RemoteConfig> load() async {
    try {
      final response = await _client.dio.get<dynamic>('/config').timeout(timeout);
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw const FormatException('config body is not a JSON object');
      }
      final config = RemoteConfig.fromJson(data);
      _lastKnown = config;
      return config;
    } catch (_) {
      // Fail-safe by design: any error here is treated as "config unknown".
      return _lastKnown ?? RemoteConfig.defaults;
    }
  }
}

final remoteConfigRepositoryProvider = Provider<RemoteConfigRepository>(
  (ref) => RemoteConfigRepository(ref.watch(apiClientProvider)),
);

/// Global flags. Lazy: the first read starts the fetch. It never errors, so
/// `.valueOrNull ?? RemoteConfig.defaults` is always safe. Call
/// `ref.invalidate(remoteConfigProvider)` to refresh.
final remoteConfigProvider = FutureProvider<RemoteConfig>(
  (ref) => ref.watch(remoteConfigRepositoryProvider).load(),
);
