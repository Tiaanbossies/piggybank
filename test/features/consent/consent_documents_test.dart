import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/features/consent/consent_documents.dart';

// Versions must match piggybank-backend backend/app/consents/required.py
// (REQUIRED_DOCUMENTS and DETECTION_CONSENT_DOCUMENT_VERSION) 1:1.
void main() {
  test('document types and versions match the backend registry', () {
    expect(privacyPolicyDocument.documentType, 'privacy_policy');
    expect(privacyPolicyDocument.documentVersion, '1.1');
    expect(termsOfServiceDocument.documentType, 'terms_of_service');
    expect(termsOfServiceDocument.documentVersion, '1.0');
    expect(notificationEmailDetectionConsentDocument.documentType, 'notification_email_detection');
    expect(notificationEmailDetectionConsentDocument.documentVersion, '1.1');
  });

  test('the required set is privacy policy then terms, no detection consent', () {
    expect(consentDocuments.map((d) => d.documentType), ['privacy_policy', 'terms_of_service']);
  });

  test('no consent copy still claims AI is self-hosted or never leaves South Africa', () {
    const banned = [
      'self-hosted',
      'never leaves south africa',
      'not a third-party ai vendor',
      'never a third-party ai vendor',
    ];
    final bodies = [
      privacyPolicyDocument,
      termsOfServiceDocument,
      notificationEmailDetectionConsentDocument,
    ].map((d) => d.body.toLowerCase());
    for (final body in bodies) {
      for (final phrase in banned) {
        expect(body, isNot(contains(phrase)), reason: 'stale claim: "$phrase"');
      }
    }
  });

  test('versioned copy states the real AI route: OpenRouter, US, zero retention', () {
    for (final doc in [privacyPolicyDocument, notificationEmailDetectionConsentDocument]) {
      expect(doc.body, contains('OpenRouter'));
      expect(doc.body, contains('zero data retention'));
      expect(doc.body, contains('leaves South Africa'));
    }
    expect(privacyPolicyDocument.body, contains('Anthropic'));
    expect(privacyPolicyDocument.body, contains('not enabled'));
  });

  test('the draft banner on each versioned document matches its version', () {
    expect(privacyPolicyDocument.body, startsWith('Draft — version 1.1.'));
    expect(notificationEmailDetectionConsentDocument.body, startsWith('Draft — version 1.1.'));
  });
}
