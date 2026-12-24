import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/app/app_build.dart';
import '../../../core/config/remote_config.dart';
import '../../../core/config/remote_config_repository.dart';

/// This install's version and build, from the platform. Overridden in tests.
final installedPackageProvider = FutureProvider<PackageInfo>((ref) => PackageInfo.fromPlatform());

/// True only when the install is known to be older than the backend's
/// `min_supported_build`. An unknown build (null) never blocks: a failed
/// lookup must not lock anyone out.
bool mustUpgrade({required int? currentBuild, required RemoteConfig config}) =>
    currentBuild != null && !config.isBuildSupported(currentBuild);

/// Resolves to the installed package when this build is blocked, else null.
///
/// Fail-open: while the config is loading, or if it failed, the defaults are
/// used, and [RemoteConfig.defaults] never blocks a build. Only a config that
/// actually loaded from the backend can lock a user out.
final forceUpgradeProvider = FutureProvider<PackageInfo?>((ref) async {
  final info = await ref.watch(installedPackageProvider.future);
  final config = ref.watch(remoteConfigProvider).valueOrNull ?? RemoteConfig.defaults;
  final build = AppBuild.buildNumber(info.buildNumber);
  return mustUpgrade(currentBuild: build, config: config) ? info : null;
});
