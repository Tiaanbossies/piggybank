import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/config/remote_config.dart';

void main() {
  group('RemoteConfig.fromJson', () {
    test('parses every flag and min_supported_build from a full body', () {
      final config = RemoteConfig.fromJson({
        'flags': {
          'ai_features_enabled': false,
          'beta_free_pro_enabled': true,
          'weekly_summary_enabled': true,
          'paid_pro_enabled': true,
        },
        'min_supported_build': 17,
      });

      expect(config.aiFeaturesEnabled, isFalse);
      expect(config.betaFreeProEnabled, isTrue);
      expect(config.weeklySummaryEnabled, isTrue);
      expect(config.paidProEnabled, isTrue);
      expect(config.minSupportedBuild, 17);
    });

    test('a partial flags map keeps the given values and defaults the rest', () {
      final config = RemoteConfig.fromJson({
        'flags': {'paid_pro_enabled': true},
        'min_supported_build': 3,
      });

      expect(config.paidProEnabled, isTrue);
      expect(config.aiFeaturesEnabled, isTrue); // default on
      expect(config.betaFreeProEnabled, isFalse);
      expect(config.weeklySummaryEnabled, isFalse);
    });

    test('unknown keys are kept, and non-bool values are dropped without throwing', () {
      final config = RemoteConfig.fromJson({
        'flags': {
          'future_experiment': true,
          'paid_pro_enabled': 'yes',
          'beta_free_pro_enabled': 1,
        },
        'min_supported_build': 1,
      });

      expect(config.flags, {'future_experiment': true});
      expect(config.paidProEnabled, isFalse); // the string was dropped, so the default applies
      expect(config.betaFreeProEnabled, isFalse);
    });

    test('a missing or non-map flags field falls back to every default', () {
      final config = RemoteConfig.fromJson({'flags': 'nope'});

      expect(config.flags, isEmpty);
      expect(config.aiFeaturesEnabled, isTrue);
      expect(config.paidProEnabled, isFalse);
      expect(config.minSupportedBuild, 1);
    });

    test('min_supported_build below 1 or not an int falls back to 1', () {
      expect(RemoteConfig.fromJson({'min_supported_build': 0}).minSupportedBuild, 1);
      expect(RemoteConfig.fromJson({'min_supported_build': -4}).minSupportedBuild, 1);
      expect(RemoteConfig.fromJson({'min_supported_build': '17'}).minSupportedBuild, 1);
      expect(RemoteConfig.fromJson({}).minSupportedBuild, 1);
    });
  });

  group('RemoteConfig.defaults', () {
    test('matches the backend defaults and locks out no build', () {
      const d = RemoteConfig.defaults;

      expect(d.aiFeaturesEnabled, isTrue);
      expect(d.betaFreeProEnabled, isFalse);
      expect(d.weeklySummaryEnabled, isFalse);
      expect(d.paidProEnabled, isFalse);
      expect(d.minSupportedBuild, 1);
      expect(d.isBuildSupported(1), isTrue);
    });
  });

  group('RemoteConfig.isBuildSupported', () {
    const config = RemoteConfig(flags: {}, minSupportedBuild: 17);

    test('a build below the minimum is not supported', () {
      expect(config.isBuildSupported(16), isFalse);
    });

    test('a build equal to the minimum is supported', () {
      expect(config.isBuildSupported(17), isTrue);
    });

    test('a build above the minimum is supported', () {
      expect(config.isBuildSupported(18), isTrue);
    });
  });
}
