import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../theme/app_tokens.dart';

/// Supplied at build time with `--dart-define=SENTRY_DSN=...`. Empty in local
/// development and in tests, and then Sentry is never started: no network
/// calls leave the device.
const sentryDsn = String.fromEnvironment('SENTRY_DSN');

final _emailPattern = RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+');
// Digit groups only, so the space after an amount is not swallowed.
final _amountPattern = RegExp(r'R\s?\d{1,3}(?:[\s ]\d{3})*(?:[.,]\d{1,2})?');

/// Replaces email addresses and rand amounts in [text] before it can reach
/// Sentry. Merchant names are not detectable as text, so they are not removed
/// here; the app does not put them into exception messages.
String scrubText(String text) =>
    text.replaceAll(_emailPattern, '[email]').replaceAllMapped(_amountPattern, (_) => 'R[amount]');

/// Query parameters whose values never leave the device (F-14).
const _sensitiveQueryParams = {'token', 'access_token', 'refresh_token', 'password', 'code', 'email', 'key', 'api_key'};

/// Redacts sensitive query values in a URL and scrubs the rest of its text.
String scrubUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasQuery) return scrubText(url);
  final params = {
    for (final e in uri.queryParameters.entries)
      e.key: _sensitiveQueryParams.contains(e.key.toLowerCase()) ? 'redacted' : scrubText(e.value),
  };
  return uri.replace(queryParameters: params).toString();
}

/// Sentry `beforeBreadcrumb`. Breadcrumb `data` can carry URLs and amounts
/// (HTTP and UI breadcrumbs), so each string value is scrubbed, not just `message`.
Breadcrumb? scrubBreadcrumb(Breadcrumb? crumb, Hint hint) {
  if (crumb == null) return null;
  final text = crumb.message;
  if (text != null) crumb.message = scrubText(text);
  final data = crumb.data;
  if (data != null) {
    crumb.data = {
      for (final e in data.entries)
        e.key: switch (e.value) {
          final String s when s.contains('://') => scrubUrl(s),
          final String s => scrubText(s),
          final other => other,
        },
    };
  }
  return crumb;
}

/// Sentry `beforeSend`. Drops the request (headers, bodies, URL) and the user,
/// then scrubs the message, exception values and breadcrumb text.
SentryEvent? scrubSentryEvent(SentryEvent event, Hint hint) {
  event.request = null;
  event.user = null;
  final message = event.message;
  if (message != null) message.formatted = scrubText(message.formatted);
  for (final exception in event.exceptions ?? const <SentryException>[]) {
    final value = exception.value;
    if (value != null) exception.value = scrubText(value);
  }
  for (final crumb in event.breadcrumbs ?? const <Breadcrumb>[]) {
    final text = crumb.message;
    if (text != null) crumb.message = scrubText(text);
  }
  return event;
}

/// Routes uncaught Flutter, platform and async errors to [FlutterError] and
/// the platform dispatcher, and replaces the red error box with
/// [FriendlyErrorView]. Errors are sent to Sentry only when [reportToSentry].
void installErrorHooks({required bool reportToSentry}) {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (reportToSentry) unawaited(Sentry.captureException(details.exception, stackTrace: details.stack));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (reportToSentry) unawaited(Sentry.captureException(error, stackTrace: stack));
    return true;
  };
  ErrorWidget.builder = (details) => FriendlyErrorView(details: details);
}

/// Starts [app]. With no DSN it only installs the hooks; with a DSN it starts
/// Sentry first, so Sentry's own hooks are replaced by ours, which also report.
Future<void> startApp(Widget app) async {
  if (sentryDsn.isEmpty) {
    installErrorHooks(reportToSentry: false);
    runApp(app);
    return;
  }
  final info = await PackageInfo.fromPlatform();
  await SentryFlutter.init(
    (options) {
      options.dsn = sentryDsn;
      options.sendDefaultPii = false;
      options.release = 'piggybank@${info.version}+${info.buildNumber}';
      options.environment = kReleaseMode ? 'production' : 'development';
      options.beforeSend = scrubSentryEvent;
      options.beforeBreadcrumb = scrubBreadcrumb;
    },
    appRunner: () {
      installErrorHooks(reportToSentry: true);
      runApp(app);
    },
  );
}

/// What a user sees in place of a widget that threw. No stack trace in
/// release builds; the detail is shown in debug only.
class FriendlyErrorView extends StatelessWidget {
  const FriendlyErrorView({required this.details, super.key});

  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        // Light tokens: this screen can render outside AppTheme.
        color: AppTokens.light.bg,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Something went wrong on this screen. Go back and try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: AppTokens.light.ink),
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 12),
                  Text(details.exceptionAsString(), style: const TextStyle(fontSize: 11)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
