/// Global, pre-auth feature flags from the backend's `GET /api/config`.
///
/// The endpoint is unauthenticated and read-only. Once signed in,
/// `GET /api/subscription` stays the source of truth for tier and beta status;
/// this layer only gates things that must work before anyone has a session.
class RemoteConfig {
  const RemoteConfig({required this.flags, required this.minSupportedBuild});

  /// Parses the backend body without throwing on shape drift.
  ///
  /// Non-bool flag values are dropped and unknown keys are kept, so a newer
  /// backend cannot crash an older app. A missing flag falls back to its
  /// default in the typed getters below.
  factory RemoteConfig.fromJson(Map<String, dynamic> json) {
    final rawFlags = json['flags'];
    final flags = <String, bool>{};
    if (rawFlags is Map) {
      rawFlags.forEach((key, value) {
        if (key is String && value is bool) flags[key] = value;
      });
    }
    final build = json['min_supported_build'];
    return RemoteConfig(
      flags: Map.unmodifiable(flags),
      minSupportedBuild: build is int && build >= 1 ? build : defaults.minSupportedBuild,
    );
  }

  static const _defaultFlags = <String, bool>{
    'ai_features_enabled': true,
    'beta_free_pro_enabled': false,
    'weekly_summary_enabled': false,
    'paid_pro_enabled': false,
  };

  /// Used when the config cannot be read (offline, timeout, an older backend
  /// returning 404, or a malformed body). Matches the backend defaults, so
  /// nothing changes while the flags are unknown: AI stays on, no rollout is
  /// enabled, and no build is locked out (`minSupportedBuild` 1).
  static const defaults = RemoteConfig(flags: _defaultFlags, minSupportedBuild: 1);

  final Map<String, bool> flags;
  final int minSupportedBuild;

  bool get aiFeaturesEnabled => _flag('ai_features_enabled');
  bool get betaFreeProEnabled => _flag('beta_free_pro_enabled');
  bool get weeklySummaryEnabled => _flag('weekly_summary_enabled');
  bool get paidProEnabled => _flag('paid_pro_enabled');

  bool _flag(String key) => flags[key] ?? _defaultFlags[key] ?? false;

  /// [currentBuild] is the install's build number, from `AppBuild.buildNumber`.
  /// Equal to the minimum is allowed; only builds below it are blocked.
  bool isBuildSupported(int currentBuild) => currentBuild >= minSupportedBuild;
}
