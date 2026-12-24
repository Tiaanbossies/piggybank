import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/submit_button.dart';
import '../providers/updates_provider.dart';

/// Blocking screen for a build below `min_supported_build`. It cannot be
/// dismissed: `PopScope(canPop: false)` stops the back gesture, and there is
/// no skip. The only action opens the latest download in the browser, the
/// same flow as the dashboard update banner.
class ForceUpgradeScreen extends ConsumerStatefulWidget {
  const ForceUpgradeScreen({required this.installed, super.key});

  final PackageInfo installed;

  @override
  ConsumerState<ForceUpgradeScreen> createState() => _ForceUpgradeScreenState();
}

class _ForceUpgradeScreenState extends ConsumerState<ForceUpgradeScreen> {
  bool _opening = false;

  Future<void> _update(String url) async {
    setState(() => _opening = true);
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final url = ref.watch(latestReleaseProvider).valueOrNull?.downloadUrl;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: t.bg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AppCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Update Piggybank to keep going', style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 12),
                      const Text('This version is no longer supported. Update to the latest version to keep using the app.'),
                      const SizedBox(height: 12),
                      Text(
                        'You have version ${widget.installed.version} (build ${widget.installed.buildNumber}).',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 24),
                      if (url != null)
                        SubmitButton(
                          label: 'Update now',
                          busy: _opening,
                          onPressed: () => _update(url),
                        )
                      else ...[
                        const Text('The update link is not available right now. Check your connection and try again.'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => ref.invalidate(latestReleaseProvider),
                          child: const Text('Try again'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
