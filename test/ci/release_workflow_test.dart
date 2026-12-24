import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Offline checks on the Sentry symbol and mapping step in
/// `.github/workflows/release-android.yml`. They read the workflow text only:
/// nothing here calls Sentry, and nothing needs a secret.
void main() {
  final workflow = File('.github/workflows/release-android.yml').readAsStringSync();
  final upload = _stepBody(workflow, 'Upload Dart symbols and R8 mapping to Sentry (private)');
  final stage = _stepBody(workflow, 'Stage APKs and latest.json');
  final artifact = _stepBody(workflow, 'upload-artifact', marker: 'uses: actions/upload-artifact');

  test('tags the mapping as piggybank@<version>+<build>', () {
    expect(upload, contains('upload-proguard'));
    expect(upload, contains('--app-id piggybank'));
    expect(upload, contains('--version "\$VERSION"'));
    expect(upload, contains('--version-code "\$BUILD"'));
  });

  test('uploads Dart debug files from the split-debug-info folder', () {
    expect(upload, contains('sentry-cli debug-files upload'));
    expect(upload, contains('"build/symbols/\${VERSION}"'));
  });

  test('skips with a warning, and exits 0, when a Sentry secret is unset', () {
    expect(upload, contains('-z "\$SENTRY_AUTH_TOKEN"'));
    expect(upload, contains('-z "\$SENTRY_ORG"'));
    expect(upload, contains('-z "\$SENTRY_PROJECT"'));
    expect(upload, contains('::warning::'));
    expect(upload, contains('exit 0'));
  });

  test('symbols and mapping never reach a GitHub artifact', () {
    expect(artifact, isNot(contains('symbols')));
    expect(artifact, isNot(contains('mapping')));
    expect(stage, isNot(contains('build/symbols')));
    expect(stage, isNot(contains('mapping.txt')));
  });
}

/// The text of one step, from its `- name:` line (or the `marker` line) up to
/// the next step at the same indentation or a top-level comment.
String _stepBody(String text, String name, {String? marker}) {
  final start = marker == null ? text.indexOf('- name: $name') : text.indexOf(marker);
  if (start < 0) throw StateError('step "$name" is missing from the workflow');
  final rest = text.substring(start + 1);
  final next = RegExp(r'\n(      (- |# )|  \S)').firstMatch(rest);
  return next == null ? rest : rest.substring(0, next.start);
}
