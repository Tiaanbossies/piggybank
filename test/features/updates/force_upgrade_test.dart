import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:piggybank/core/config/remote_config.dart';
import 'package:piggybank/core/config/remote_config_repository.dart';
import 'package:piggybank/features/updates/models/latest_release.dart';
import 'package:piggybank/features/updates/providers/force_upgrade_provider.dart';
import 'package:piggybank/features/updates/providers/updates_provider.dart';
import 'package:piggybank/features/updates/widgets/force_upgrade_gate.dart';

PackageInfo _installed(String buildNumber) => PackageInfo(
      appName: 'Piggybank',
      packageName: 'za.co.piggybank',
      version: '1.0.20',
      buildNumber: buildNumber,
    );

RemoteConfig _config(int minSupportedBuild) => RemoteConfig(flags: const {}, minSupportedBuild: minSupportedBuild);

const _latest = LatestRelease(
  version: '1.0.22',
  buildNumber: '23',
  filename: 'piggybank.apk',
  publishedAt: '2026-12-24T00:00:00Z',
  downloadUrl: 'https://example.com/piggybank.apk',
);

/// Pumps the gate over a plain text "app" so each case can check which one
/// is on screen.
Future<void> _pump(
  WidgetTester tester, {
  required String buildNumber,
  required Override remoteConfig,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        installedPackageProvider.overrideWith((ref) async => _installed(buildNumber)),
        latestReleaseProvider.overrideWith((ref) async => _latest),
        remoteConfig,
      ],
      child: const MaterialApp(
        home: ForceUpgradeGate(child: Text('APP HOME')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('mustUpgrade', () {
    test('blocks only a build below the minimum', () {
      expect(mustUpgrade(currentBuild: 20, config: _config(21)), isTrue);
      expect(mustUpgrade(currentBuild: 21, config: _config(21)), isFalse);
      expect(mustUpgrade(currentBuild: 22, config: _config(21)), isFalse);
    });

    test('an unknown build never blocks', () {
      expect(mustUpgrade(currentBuild: null, config: _config(21)), isFalse);
    });

    test('the defaults never block any build', () {
      expect(mustUpgrade(currentBuild: 1, config: RemoteConfig.defaults), isFalse);
    });
  });

  group('ForceUpgradeGate', () {
    testWidgets('a build at or above the minimum shows the app', (tester) async {
      await _pump(
        tester,
        buildNumber: '21',
        remoteConfig: remoteConfigProvider.overrideWith((ref) async => _config(21)),
      );

      expect(find.text('APP HOME'), findsOneWidget);
      expect(find.text('Update now'), findsNothing);
    });

    testWidgets('a build below the minimum shows the blocking screen, not the app', (tester) async {
      await _pump(
        tester,
        buildNumber: '20',
        remoteConfig: remoteConfigProvider.overrideWith((ref) async => _config(21)),
      );

      expect(find.text('Update now'), findsOneWidget);
      expect(find.text('You have version 1.0.20 (build 20).'), findsOneWidget);
      expect(find.text('APP HOME'), findsNothing);
    });

    testWidgets('the blocking screen cannot be popped', (tester) async {
      await _pump(
        tester,
        buildNumber: '20',
        remoteConfig: remoteConfigProvider.overrideWith((ref) async => _config(21)),
      );

      final scope = tester.widget<PopScope>(find.byType(PopScope).first);
      expect(scope.canPop, isFalse);

      // The system back gesture must not dismiss the blocking screen.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Update now'), findsOneWidget);
    });

    testWidgets('a failed config load falls back to defaults and does not lock out', (tester) async {
      await _pump(
        tester,
        buildNumber: '1',
        remoteConfig: remoteConfigProvider.overrideWith((ref) => Future<RemoteConfig>.error(StateError('offline'))),
      );

      expect(find.text('APP HOME'), findsOneWidget);
      expect(find.text('Update now'), findsNothing);
    });

    testWidgets('defaults from an offline backend do not lock out an old build', (tester) async {
      await _pump(
        tester,
        buildNumber: '1',
        remoteConfig: remoteConfigProvider.overrideWith((ref) async => RemoteConfig.defaults),
      );

      expect(find.text('APP HOME'), findsOneWidget);
    });

    testWidgets('an unreadable build number never locks out', (tester) async {
      await _pump(
        tester,
        buildNumber: 'not-a-number',
        remoteConfig: remoteConfigProvider.overrideWith((ref) async => _config(21)),
      );

      expect(find.text('APP HOME'), findsOneWidget);
    });
  });
}
