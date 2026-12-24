import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/observability/error_reporting.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  group('scrubText', () {
    test('replaces rand amounts and keeps the surrounding words', () {
      expect(scrubText('Spent R 350,00 at Woolworths'), 'Spent R[amount] at Woolworths');
      expect(scrubText('Left to spend R 2 350'), 'Left to spend R[amount]');
      expect(scrubText('owes R1 000,50 today'), 'owes R[amount] today');
    });

    test('redacts a whole unspaced amount, not just its first digits', () {
      expect(scrubText('R12345'), 'R[amount]');
      expect(scrubText('Balance R1234567,89 left'), 'Balance R[amount] left');
    });

    test('replaces email addresses', () {
      expect(scrubText('user a.b@example.co.za failed'), 'user [email] failed');
    });

    test('leaves text without money or addresses alone', () {
      expect(scrubText('Budgets failed to load'), 'Budgets failed to load');
    });
  });

  group('scrubSentryEvent', () {
    test('drops the request (headers included) and the user', () {
      final event = SentryEvent(
        request: SentryRequest(headers: {'Authorization': 'Bearer secret'}),
        user: SentryUser(id: 'u1', email: 'a@b.com'),
      );

      final scrubbed = scrubSentryEvent(event, Hint())!;

      expect(scrubbed.request, isNull);
      expect(scrubbed.user, isNull);
    });

    test('scrubs the message, exception value and breadcrumb text', () {
      final event = SentryEvent(
        message: SentryMessage('Failed for R 1 200,00'),
        exceptions: [SentryException(type: 'StateError', value: 'x@y.com owes R 50')],
        breadcrumbs: [Breadcrumb(message: 'Saved R 89,00', timestamp: DateTime.now())],
      );

      final scrubbed = scrubSentryEvent(event, Hint())!;

      expect(scrubbed.message?.formatted, 'Failed for R[amount]');
      expect(scrubbed.exceptions?.single.value, '[email] owes R[amount]');
      expect(scrubbed.breadcrumbs?.single.message, 'Saved R[amount]');
    });
  });

  group('error reporting configuration', () {
    test('no DSN is compiled in for tests, so Sentry never starts', () {
      expect(sentryDsn, isEmpty);
    });
  });

  group('FriendlyErrorView', () {
    testWidgets('shows a calm message instead of the error box', (tester) async {
      await tester.pumpWidget(
        FriendlyErrorView(details: FlutterErrorDetails(exception: Exception('boom'))),
      );

      expect(find.textContaining('Something went wrong on this screen'), findsOneWidget);
    });
  });
}
