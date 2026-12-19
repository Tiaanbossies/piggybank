import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/observability/error_reporting.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

// F-14: breadcrumb data (not just message) must not carry emails, rand amounts or secret query values.
void main() {
  group('scrubBreadcrumb', () {
    test('scrubs emails and rand amounts in the breadcrumb message', () {
      final crumb = scrubBreadcrumb(Breadcrumb(message: 'Paid R1 200.00 from a@b.co'), Hint())!;

      expect(crumb.message, 'Paid R[amount] from [email]');
    });

    test('scrubs string values inside breadcrumb data', () {
      final crumb = scrubBreadcrumb(
        Breadcrumb(data: {'note': 'Sent R150.00 to jane@example.com', 'count': 3}),
        Hint(),
      )!;

      expect(crumb.data!['note'], 'Sent R[amount] to [email]');
      expect(crumb.data!['count'], 3, reason: 'non-string values are left alone');
    });

    test('redacts sensitive query parameters in URLs held in data', () {
      final crumb = scrubBreadcrumb(
        Breadcrumb(data: {'url': 'https://piggybank.example/api/reset?token=abc123&page=2'}),
        Hint(),
      )!;

      final url = crumb.data!['url'] as String;
      expect(url, isNot(contains('abc123')));
      expect(url, contains('token=redacted'));
      expect(url, contains('page=2'));
    });

    test('a null breadcrumb stays null (nothing to scrub)', () {
      expect(scrubBreadcrumb(null, Hint()), isNull);
    });
  });
}
