import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_error.dart';
import '../../../core/format/dates.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/group_card.dart';
import '../../consent/consent_documents.dart';
import '../../consent/data/consents_api.dart';
import '../models/email_source.dart';
import '../models/gmail_connection_status.dart';
import '../models/notification_source.dart';
import '../native/notification_listener_channel.dart';
import '../providers/detection_provider.dart';
import 'pending_review_screen.dart';

/// Settings > Data sources > Bank notifications & email (plan §3/§5's "allowlist setup
/// screen"). Notifications (Phase D) and Gmail + the pending-review entry
/// point (Phase E) share this one screen rather than splitting into two —
/// both are the same "manage what Piggybank watches" concern, just two
/// different capture mechanisms feeding the same review queue.
class DetectionSettingsScreen extends ConsumerStatefulWidget {
  const DetectionSettingsScreen({super.key});

  @override
  ConsumerState<DetectionSettingsScreen> createState() => _DetectionSettingsScreenState();
}

class _DetectionSettingsScreenState extends ConsumerState<DetectionSettingsScreen> with WidgetsBindingObserver {
  bool _loading = true;
  bool _consentAccepted = false;
  bool _listenerEnabled = false;
  List<NotificationSource> _sources = [];
  List<EmailSource> _emailSources = [];
  GmailConnectionStatus _gmailStatus = const GmailConnectionStatus(connected: false);
  /// Device-local, unlike _sources — the sender allowlist never leaves the
  /// phone, so there is nothing on the server to reconcile it against.
  Map<String, List<String>> _senderAllowlist = {};
  Map<String, List<String>> _seenSenders = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Notification-access grants happen in system settings, outside the
    // app — there's no callback for "just granted it," so re-check
    // whenever the user comes back (plan §3).
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final consents = ref.read(consentsApiProvider);
      final accepted = await consents.listAccepted();
      final consentAccepted = accepted.any(
        (c) =>
            c.documentType == notificationEmailDetectionConsentDocument.documentType &&
            c.documentVersion == notificationEmailDetectionConsentDocument.documentVersion,
      );

      final channel = ref.read(notificationListenerChannelProvider);
      final listenerEnabled = await channel.isEnabled();
      final senderAllowlist = await channel.senderAllowlist();
      final seenSenders = await channel.seenSenders();

      List<NotificationSource> sources = [];
      List<EmailSource> emailSources = [];
      var gmailStatus = const GmailConnectionStatus(connected: false);
      if (consentAccepted) {
        final api = ref.read(detectionApiProvider);
        final results = await Future.wait([
          api.listNotificationSources(),
          api.listEmailSources(),
          api.getGmailStatus(),
        ]);
        sources = results[0] as List<NotificationSource>;
        emailSources = results[1] as List<EmailSource>;
        gmailStatus = results[2] as GmailConnectionStatus;
        // Re-sync on every load, not just after an add/remove — covers a
        // fresh install or reinstall where the native side's
        // SharedPreferences allowlist doesn't yet reflect what the
        // backend already has.
        await _syncAllowlistToDevice(sources);
      }

      if (!mounted) return;
      setState(() {
        _consentAccepted = consentAccepted;
        _listenerEnabled = listenerEnabled;
        _sources = sources;
        _senderAllowlist = senderAllowlist;
        _seenSenders = seenSenders;
        _emailSources = emailSources;
        _gmailStatus = gmailStatus;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _acceptConsent() async {
    setState(() => _error = null);
    try {
      await ref.read(consentsApiProvider).accept(
            documentType: notificationEmailDetectionConsentDocument.documentType,
            documentVersion: notificationEmailDetectionConsentDocument.documentVersion,
          );
      await _load();
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _syncAllowlistToDevice(List<NotificationSource> sources) async {
    final packages = sources.where((s) => s.isActive).map((s) => s.appPackageName).toList();
    await ref.read(notificationListenerChannelProvider).updateAllowlist(packages);
  }

  String _senderSummary(String packageName) {
    final allowed = _senderAllowlist[packageName] ?? const [];
    if (allowed.isEmpty && messagingPackages.contains(packageName)) return '$packageName — no senders ticked, nothing read';
    if (allowed.isEmpty) return '$packageName — all senders';
    return '$packageName — ${allowed.join(', ')}';
  }

  Future<void> _editSenders(NotificationSource source) async {
    // Refreshed here: senders arrive while the screen is open.
    final seen = await ref.read(notificationListenerChannelProvider).seenSenders();
    if (!mounted) return;
    setState(() => _seenSenders = seen);
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => _SenderAllowlistDialog(
        appLabel: source.appLabel,
        seen: _seenSenders[source.appPackageName] ?? const [],
        allowed: _senderAllowlist[source.appPackageName] ?? const [],
        messaging: messagingPackages.contains(source.appPackageName),
      ),
    );
    if (result == null || !mounted) return;

    final next = {..._senderAllowlist};
    if (result.isEmpty) {
      next.remove(source.appPackageName);
    } else {
      next[source.appPackageName] = result;
    }
    await ref.read(notificationListenerChannelProvider).updateSenderAllowlist(next);
    if (!mounted) return;
    setState(() => _senderAllowlist = next);
  }

  Future<void> _addSource() async {
    final result = await showDialog<({String package, String label})>(
      context: context,
      builder: (context) => const _AddSourceDialog(),
    );
    if (result == null) return;

    setState(() => _error = null);
    try {
      final added = await ref.read(detectionApiProvider).addNotificationSource(
            appPackageName: result.package,
            appLabel: result.label,
          );
      final next = [..._sources.where((s) => s.id != added.id), added];
      await _syncAllowlistToDevice(next);
      if (!mounted) return;
      setState(() => _sources = next);
      // A messaging app reads nothing until a sender is ticked, so ask now.
      if (messagingPackages.contains(added.appPackageName)) await _editSenders(added);
      final smsName = _bankSmsNames[added.appPackageName];
      if (smsName != null) await _allowSmsName(smsName, next);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Adds [name] to every active messaging source's sender list.
  // shortcut: does nothing if no messaging app is added yet, upgrade if users add Investec before Messages.
  Future<void> _allowSmsName(String name, List<NotificationSource> sources) async {
    final next = {..._senderAllowlist};
    var changed = false;
    for (final s in sources.where((s) => s.isActive && messagingPackages.contains(s.appPackageName))) {
      final allowed = next[s.appPackageName] ?? const [];
      if (allowed.contains(name)) continue;
      next[s.appPackageName] = [...allowed, name];
      changed = true;
    }
    if (!changed) return;
    await ref.read(notificationListenerChannelProvider).updateSenderAllowlist(next);
    if (!mounted) return;
    setState(() => _senderAllowlist = next);
  }

  Future<void> _removeSource(NotificationSource source) async {
    setState(() => _error = null);
    try {
      await ref.read(detectionApiProvider).removeNotificationSource(source.id);
      final next = _sources.where((s) => s.id != source.id).toList();
      await _syncAllowlistToDevice(next);
      if (!mounted) return;
      setState(() => _sources = next);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _connectGmail() async {
    setState(() => _error = null);
    try {
      final url = await ref.read(detectionApiProvider).connectGmail();
      // Google's consent screen must run in the system browser, not an
      // in-app webview — this app never sees the resulting auth code, only
      // the backend's own /detection/email/callback does (plan §5).
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _disconnectGmail() async {
    setState(() => _error = null);
    try {
      await ref.read(detectionApiProvider).disconnectGmail();
      if (!mounted) return;
      setState(() => _gmailStatus = const GmailConnectionStatus(connected: false));
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _addEmailSource() async {
    final result = await showDialog<({String email, String label})>(
      context: context,
      builder: (context) => const _AddEmailSourceDialog(),
    );
    if (result == null) return;

    setState(() => _error = null);
    try {
      final added =
          await ref.read(detectionApiProvider).addEmailSource(senderEmail: result.email, label: result.label);
      if (!mounted) return;
      setState(() => _emailSources = [..._emailSources.where((s) => s.id != added.id), added]);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _removeEmailSource(EmailSource source) async {
    setState(() => _error = null);
    try {
      await ref.read(detectionApiProvider).removeEmailSource(source.id);
      if (!mounted) return;
      setState(() => _emailSources = _emailSources.where((s) => s.id != source.id).toList());
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bank notifications & email')),
      body: SafeArea(
        child: SkeletonSwitcher(child: _loading ? const SkeletonPage(rows: 4) : _buildBody(context)),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          const SizedBox(height: 12),
        ],
        const Text(
          'Piggybank can suggest transactions from notification banners posted by banking/investment '
          "apps you choose below. Nothing outside that list is ever read — and nothing is created "
          "automatically; every suggestion waits for your review.",
        ),
        const SizedBox(height: 16),
        Card(
          child: _consentAccepted
              ? const GroupRow(leadingIcon: Icons.check_circle_outline, title: 'Feature consent', subtitle: 'Accepted')
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.privacy_tip_outlined),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Feature consent', style: Theme.of(context).textTheme.titleMedium),
                                const Text('Not yet accepted'),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton(onPressed: _acceptConsent, child: const Text('Review & enable')),
                      ),
                    ],
                  ),
                ),
        ),
        if (_consentAccepted) ...[
          const SizedBox(height: 12),
          Card(
            child: GroupRow(
              leadingIcon: _listenerEnabled ? Icons.check_circle_outline : Icons.notifications_off_outlined,
              title: 'Notification access',
              titleMaxLines: 2,
              subtitle: _listenerEnabled
                  ? 'Granted'
                  : 'Not granted — required so Piggybank can read allowlisted app notifications. '
                      'Tap Grant once; if it says Restricted, open App info > ⋮ > '
                      'Allow restricted settings, then try again',
              subtitleMaxLines: null,
              trailing: _listenerEnabled
                  ? null
                  : ElevatedButton(
                      onPressed: () => ref.read(notificationListenerChannelProvider).openSystemSettings(),
                      child: const Text('Grant'),
                    ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text('Allowlisted apps', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              TextButton.icon(onPressed: _addSource, icon: const Icon(Icons.add), label: const Text('Add')),
            ],
          ),
          if (_sources.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No apps added yet. Add one to start getting transaction suggestions from it.'),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final source in _sources)
                    GroupRow(
                      title: source.appLabel,
                      subtitle: _senderSummary(source.appPackageName),
                      subtitleMaxLines: null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.person_search_outlined),
                            tooltip: 'Choose senders',
                            onPressed: () => _editSenders(source),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Remove app',
                            onPressed: () => _removeSource(source),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: GroupRow(
              leadingIcon: Icons.battery_alert_outlined,
              title: 'Battery optimisation',
              subtitle: 'Some phones stop Piggybank in the background and miss bank notifications. '
                  'Set Piggybank to Unrestricted (on Xiaomi, also turn on Autostart)',
              subtitleMaxLines: null,
              trailing: TextButton(
                key: const Key('battery-settings-button'),
                onPressed: () => ref.read(notificationListenerChannelProvider).openBatteryOptimizationSettings(),
                child: const Text('Open'),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Gmail', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: GroupRow(
              leadingIcon: _gmailStatus.connected ? Icons.check_circle_outline : Icons.mail_outline,
              title: _gmailStatus.connected ? 'Connected' : 'Not connected',
              subtitleMaxLines: null,
              subtitle: _gmailStatus.connected
                    ? 'Last checked: ${_lastChecked(_gmailStatus.lastPolledAt)}'
                    : 'Connect Gmail to detect transactions from senders you allowlist below.',
              trailing: _gmailStatus.connected
                  ? OutlinedButton(onPressed: _disconnectGmail, child: const Text('Disconnect'))
                  : ElevatedButton(onPressed: _connectGmail, child: const Text('Connect')),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text('Allowlisted senders', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              TextButton.icon(onPressed: _addEmailSource, icon: const Icon(Icons.add), label: const Text('Add')),
            ],
          ),
          if (_emailSources.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No senders added yet. Add one to start getting suggestions from their emails.'),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final source in _emailSources)
                    GroupRow(
                      title: source.label,
                      subtitle: source.senderEmail,
                      subtitleMaxLines: null,
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Remove sender',
                        onPressed: () => _removeEmailSource(source),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PendingReviewScreen()),
            ),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Review detected items'),
          ),
        ],
      ],
    );
  }
}

class _AddEmailSourceDialog extends StatefulWidget {
  const _AddEmailSourceDialog();

  @override
  State<_AddEmailSourceDialog> createState() => _AddEmailSourceDialogState();
}

class _AddEmailSourceDialogState extends State<_AddEmailSourceDialog> {
  final _emailController = TextEditingController();
  final _labelController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add sender to allowlist'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Sender email', hintText: 'e.g. alerts@easyequities.co.za'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _labelController,
            decoration: const InputDecoration(labelText: 'Label', hintText: 'e.g. EasyEquities alerts'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () {
            final email = _emailController.text.trim();
            final label = _labelController.text.trim();
            if (email.isEmpty || label.isEmpty) return;
            Navigator.of(context).pop((email: email, label: label));
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

/// Bank apps whose package IDs were read off a real phone (2026-10-27), so
/// nobody has to dig a package name out of App info.
const _bankApps = {
  'Nedbank': 'za.co.nedbank',
  'Investec': 'com.investec.app',
  'Capitec': 'capitec.acuity.mobile.prod',
  'Standard Bank': 'com.sbg.mobile.phone',
};

/// Banks whose SMS come from rotating numbers but name the bank in the body,
/// so adding the app also allows that name in Messages (people mistake the
/// app row for the SMS sender).
const _bankSmsNames = {'com.investec.app': 'Investec'};

class _AddSourceDialog extends StatefulWidget {
  const _AddSourceDialog();

  @override
  State<_AddSourceDialog> createState() => _AddSourceDialogState();
}

class _AddSourceDialogState extends State<_AddSourceDialog> {
  final _packageController = TextEditingController();
  final _labelController = TextEditingController();

  @override
  void dispose() {
    _packageController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add app to allowlist'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final MapEntry(key: label, value: package) in _bankApps.entries)
                ActionChip(
                  label: Text(label),
                  onPressed: () {
                    _packageController.text = package;
                    _labelController.text = label;
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _packageController,
            decoration: const InputDecoration(
              labelText: 'Package name',
              hintText: 'e.g. za.co.nedbank',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _labelController,
            decoration: const InputDecoration(labelText: 'Label', hintText: 'e.g. FNB Banking App'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () {
            final package = _packageController.text.trim();
            final label = _labelController.text.trim();
            if (package.isEmpty || label.isEmpty) return;
            Navigator.of(context).pop((package: package, label: label));
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

/// Picks which senders inside one app count as financial.
///
/// The list offered is the senders this phone has actually seen, because a
/// bank's SMS short-name ("FNB", "Capitec", "32323") is not something anyone
/// recalls on demand. Senders already allowed but not seen recently are kept
/// in the list so that saving never quietly drops one.
///
/// Outside messaging apps, selecting nothing means "all senders" rather than "no senders": an empty
/// allowlist is how the native filter says the check is off for this app,
/// and a dialog that could silence an app entirely would be a foot-gun with
/// no feedback — the app would simply stop producing transactions.
class _SenderAllowlistDialog extends StatefulWidget {
  const _SenderAllowlistDialog({
    required this.appLabel,
    required this.seen,
    required this.allowed,
    this.messaging = false,
  });

  final String appLabel;
  final List<String> seen;
  final List<String> allowed;

  /// For a messaging app an empty selection means "read nothing", not
  /// "read everything" (the native filter's rule for those apps).
  final bool messaging;

  @override
  State<_SenderAllowlistDialog> createState() => _SenderAllowlistDialogState();
}

class _SenderAllowlistDialogState extends State<_SenderAllowlistDialog> {
  late final List<String> _options = {...widget.allowed, ...widget.seen}.toList()..sort();
  late final Set<String> _selected = {...widget.allowed};
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  // A bank's short-name is often known before its first SMS arrives.
  void _addTyped() {
    final sender = _typed.text.trim();
    if (sender.isEmpty) return;
    setState(() {
      if (!_options.contains(sender)) _options.add(sender);
      _selected.add(sender);
      _typed.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Senders in ${widget.appLabel}'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.messaging
                        ? 'Only messages from senders you tick are read. In SMS, one that names a ticked sender also counts.'
                        : 'Leave all unticked to accept every sender.',
                  ),
                  if (_options.isEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                      "No senders seen from this app yet. Type your bank's "
                      'sender name below, or come back after it has sent a message.',
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextField(
                    controller: _typed,
                    decoration: InputDecoration(
                      labelText: 'Add a sender',
                      hintText: 'e.g. FNB or Investec',
                      suffixIcon: IconButton(
                        tooltip: 'Add sender',
                        icon: const Icon(Icons.add),
                        onPressed: _addTyped,
                      ),
                    ),
                    onSubmitted: (_) => _addTyped(),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final sender in _options)
                          CheckboxListTile(
                            value: _selected.contains(sender),
                            title: Text(sender),
                            onChanged: (checked) => setState(() {
                              if (checked ?? false) {
                                _selected.add(sender);
                              } else {
                                _selected.remove(sender);
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            _addTyped(); // a name typed but not added with + would otherwise be lost
            Navigator.pop(context, _selected.toList()..sort());
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

String _lastChecked(DateTime? polledAt) {
  if (polledAt == null) return 'not yet';
  final at = polledAt.toLocal();
  return '${fullDate(at)}, ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
}
