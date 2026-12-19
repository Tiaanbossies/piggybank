import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../consent/consent_documents.dart';
import '../../consent/data/consents_api.dart';
import '../data/detection_api.dart';
import '../native/notification_listener_channel.dart';
import '../providers/detection_provider.dart';

/// Flushes the native notification queue to the backend.
///
/// Plan §3 calls for a WorkManager-backed periodic task so uploads happen
/// even while the app isn't foregrounded. That's not built here — adding
/// the `workmanager` plugin (a new dependency; nothing in this project
/// today runs Dart code from native background tasks) is a bigger call
/// than Phase D's scope warrants, so this flushes only when the app is
/// actually running: on every resume, and on a 15-minute foreground
/// `Timer.periodic` while it stays open. Nothing is lost in between — the
/// native listener service (independent of the Flutter app's own
/// lifecycle, per plan §3) keeps queuing up to `MAX_QUEUE_SIZE` items
/// regardless, so a flush next time the app opens still picks everything
/// up. Revisit if real-world testing (Phase F) shows queued items going
/// stale for too long between app opens.
class NotificationCaptureService {
  NotificationCaptureService(this._channel, this._api, this._consents);

  final NotificationListenerChannel _channel;
  final DetectionApi _api;
  final ConsentsApi _consents;

  bool _flushing = false;

  /// Uploads one batch (the backend caps ingest at 25 items per call) and
  /// acknowledges what the backend reports having `accepted`: every item it
  /// received, allowlisted or not. `processed` counts allowlisted items
  /// only, so acking by it left rejected items to be re-sent forever; it is
  /// the fallback for a backend older than founder-review-fixes PR 1. If
  /// the request fails outright, nothing is acknowledged and the same items
  /// are retried on the next flush.
  ///
  /// Does nothing unless [signedInUserId] is set (the caller passes null when
  /// signed out) and the notification detection consent is accepted at its
  /// current version. The native queue also refuses to hand over items that
  /// belong to a different user (F-02).
  Future<void> flush({required String? signedInUserId}) async {
    if (signedInUserId == null) return;
    if (_flushing) return; // one flush at a time
    _flushing = true;
    try {
      if (!await _detectionConsentAccepted()) return;
      final items = await _channel.peekQueuedItems(ownerUserId: signedInUserId);
      if (items.isEmpty) return;
      final result = await _api.ingestNotifications(items);
      final accepted = result['accepted'] as int? ?? result['processed'] as int? ?? items.length;
      final acked = accepted.clamp(0, items.length).toInt(); // int.clamp returns num
      await _channel.acknowledgeQueuedItems(acked, ownerUserId: signedInUserId);
    } on ApiError {
      // Left queued natively for the next flush attempt — never dropped
      // on a network/API failure.
    } finally {
      _flushing = false;
    }
  }

  /// True only for the current version: an older acceptance does not let
  /// capture flush, so the user is asked again at the new version.
  Future<bool> _detectionConsentAccepted() async {
    final accepted = await _consents.listAccepted();
    return accepted.any(
      (c) =>
          c.documentType == notificationEmailDetectionConsentDocument.documentType &&
          c.documentVersion == notificationEmailDetectionConsentDocument.documentVersion,
    );
  }
}

final notificationCaptureServiceProvider = Provider<NotificationCaptureService>(
  (ref) => NotificationCaptureService(
    ref.watch(notificationListenerChannelProvider),
    ref.watch(detectionApiProvider),
    ref.watch(consentsApiProvider),
  ),
);
