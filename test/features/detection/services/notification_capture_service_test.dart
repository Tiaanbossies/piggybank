import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:piggybank/core/api/api_error.dart';
import 'package:piggybank/core/consents/consent_models.dart';
import 'package:piggybank/features/consent/data/consents_api.dart';
import 'package:piggybank/features/detection/data/detection_api.dart';
import 'package:piggybank/features/detection/native/notification_listener_channel.dart';
import 'package:piggybank/features/detection/services/notification_capture_service.dart';

class MockNotificationListenerChannel extends Mock implements NotificationListenerChannel {}

class MockDetectionApi extends Mock implements DetectionApi {}

class MockConsentsApi extends Mock implements ConsentsApi {}

ConsentRecord _detectionConsent(String version) => ConsentRecord(
      id: 'c-$version',
      documentType: 'notification_email_detection',
      documentVersion: version,
      acceptedAt: DateTime.utc(2026, 12, 1),
    );

final _items = [
  {'source_ref': 'za.co.fnb.connect.itest', 'raw_text': 'You spent R150.00', 'captured_at': '2026-09-15T10:00:00Z'},
];

void main() {
  late MockNotificationListenerChannel mockChannel;
  late MockDetectionApi mockApi;
  late MockConsentsApi mockConsents;
  late NotificationCaptureService service;

  setUp(() {
    mockChannel = MockNotificationListenerChannel();
    mockApi = MockDetectionApi();
    mockConsents = MockConsentsApi();
    service = NotificationCaptureService(mockChannel, mockApi, mockConsents);
    when(() => mockConsents.listAccepted()).thenAnswer((_) async => [_detectionConsent('1.1')]);
    when(() => mockChannel.acknowledgeQueuedItems(any(), ownerUserId: any(named: 'ownerUserId')))
        .thenAnswer((_) async {});
  });

  test('does nothing when no user is signed in (no peek, no upload)', () async {
    await service.flush(signedInUserId: null);

    verifyNever(() => mockChannel.peekQueuedItems(ownerUserId: any(named: 'ownerUserId')));
    verifyNever(() => mockApi.ingestNotifications(any()));
  });

  test('does nothing when detection consent is still on 1.0 (must re-accept 1.1 first)', () async {
    when(() => mockConsents.listAccepted()).thenAnswer((_) async => [_detectionConsent('1.0')]);

    await service.flush(signedInUserId: 'user-a');

    verifyNever(() => mockChannel.peekQueuedItems(ownerUserId: any(named: 'ownerUserId')));
    verifyNever(() => mockApi.ingestNotifications(any()));
  });

  test('does nothing when the native queue is empty', () async {
    when(() => mockChannel.peekQueuedItems(ownerUserId: 'user-a')).thenAnswer((_) async => []);

    await service.flush(signedInUserId: 'user-a');

    verifyNever(() => mockApi.ingestNotifications(any()));
    verifyNever(() => mockChannel.acknowledgeQueuedItems(any(), ownerUserId: any(named: 'ownerUserId')));
  });

  test('peeks and acknowledges against the signed-in owner (cross-user flush is refused natively)', () async {
    when(() => mockChannel.peekQueuedItems(ownerUserId: 'user-a')).thenAnswer((_) async => _items);
    when(() => mockApi.ingestNotifications(_items)).thenAnswer((_) async => {'accepted': 1, 'processed': 1});

    await service.flush(signedInUserId: 'user-a');

    verify(() => mockChannel.peekQueuedItems(ownerUserId: 'user-a')).called(1);
    verify(() => mockChannel.acknowledgeQueuedItems(1, ownerUserId: 'user-a')).called(1);
  });

  test('acknowledges every item the backend accepted, including ones it rejected as not allowlisted', () async {
    final items = [
      ..._items,
      {'source_ref': 'com.whatsapp', 'raw_text': 'hi', 'captured_at': '2026-09-15T10:01:00Z'},
    ];
    when(() => mockChannel.peekQueuedItems(ownerUserId: 'user-a')).thenAnswer((_) async => items);
    when(() => mockApi.ingestNotifications(items)).thenAnswer(
      (_) async => {'accepted': 2, 'processed': 1, 'rejected_not_allowlisted': 1},
    );

    await service.flush(signedInUserId: 'user-a');

    verify(() => mockChannel.acknowledgeQueuedItems(2, ownerUserId: 'user-a')).called(1);
  });

  test('leaves the queue untouched when the upload fails (nothing lost, retried next flush)', () async {
    when(() => mockChannel.peekQueuedItems(ownerUserId: 'user-a')).thenAnswer((_) async => _items);
    when(() => mockApi.ingestNotifications(_items))
        .thenThrow(const ApiError(statusCode: 503, message: 'Local AI service not configured'));

    await service.flush(signedInUserId: 'user-a');

    verifyNever(() => mockChannel.acknowledgeQueuedItems(any(), ownerUserId: any(named: 'ownerUserId')));
  });
}
