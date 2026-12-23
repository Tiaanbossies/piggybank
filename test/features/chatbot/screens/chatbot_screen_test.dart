import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/api/api_client.dart';
import 'package:piggybank/core/theme/app_theme.dart';
import 'package:piggybank/core/theme/app_tokens.dart';
import 'package:piggybank/features/chatbot/data/chatbot_api.dart';
import 'package:piggybank/features/chatbot/providers/chatbot_provider.dart';
import 'package:piggybank/features/chatbot/screens/chatbot_screen.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.responses);
  final List<ResponseBody Function()> responses;
  int callCount = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final index = callCount < responses.length ? callCount : responses.length - 1;
    callCount++;
    return responses[index]();
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, dynamic data) {
  return ResponseBody.fromString(jsonEncode(data), status, headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  });
}

ChatbotApi _apiWith(_FakeAdapter adapter) {
  final client = ApiClient(
    baseUrl: 'https://api.test',
    getAccessToken: () => 'token',
    refreshAccessToken: () async => false,
    onSessionExpired: () {},
  );
  client.dio.httpClientAdapter = adapter;
  return ChatbotApi(client);
}

Widget _wrap(ChatbotApi api) => ProviderScope(
      overrides: [chatbotApiProvider.overrideWithValue(api)],
      child: MaterialApp(theme: AppTheme.light(), home: const ChatbotScreen()),
    );

void main() {
  group('ChatbotScreen', () {
    testWidgets('shows the empty-state prompt before any message is sent', (tester) async {
      await tester.pumpWidget(_wrap(_apiWith(_FakeAdapter([]))));
      await tester.pumpAndSettle();

      expect(find.text("Hi, I'm Penny"), findsOneWidget);
    });

    testWidgets('sending a message shows both bubbles and clears the input', (tester) async {
      final adapter = _FakeAdapter([
        () => _json(200, {'reply': 'A TFSA is tax-free.', 'model': 'qwen2.5:3b-instruct-q4_K_M', 'web_search_enabled': false}),
      ]);
      await tester.pumpWidget(_wrap(_apiWith(adapter)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), "What's a TFSA?");
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(find.text("What's a TFSA?"), findsOneWidget);
      expect(find.text('A TFSA is tax-free.'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
    });

    testWidgets('a paywall error shows the upgrade dialog without popping the screen', (tester) async {
      // ChatbotScreen is the '/assistant' bottom-nav tab root (see app_router.dart),
      // not a pushed screen — there is nothing to pop when a paywall error fires, so
      // this pumps it directly rather than via a manual Navigator.push wrapper.
      final adapter = _FakeAdapter([() => _json(402, {'detail': 'Pro subscription required'})]);

      await tester.pumpWidget(_wrap(_apiWith(adapter)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'hi');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(find.text('Upgrade to PRO'), findsOneWidget);
      expect(find.text('Pro subscription required'), findsOneWidget);
      expect(find.byType(ChatbotScreen), findsOneWidget);
    });

    testWidgets('a 404 from the chat route says Penny is unavailable, never "Not Found"', (tester) async {
      final adapter = _FakeAdapter([() => _json(404, {'detail': 'Not Found'})]);
      await tester.pumpWidget(_wrap(_apiWith(adapter)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'hi');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.textContaining('taking a break'), findsOneWidget);
      expect(find.text('Not Found'), findsNothing);
    });

    testWidgets('a failed first message stays on screen with the error and Retry (QA H1)', (tester) async {
      final adapter = _FakeAdapter([
        () => _json(503, {'detail': 'Penny is busy, try again'}),
        () => _json(200, {'reply': 'Here you go.', 'model': 'm', 'web_search_enabled': false}),
      ]);
      await tester.pumpWidget(_wrap(_apiWith(adapter)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'How am I doing?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.text("Hi, I'm Penny"), findsNothing);
      expect(find.text('How am I doing?'), findsOneWidget);
      expect(find.textContaining('Penny is busy'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('How am I doing?'), findsOneWidget);
      expect(find.text('Here you go.'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('a reply that does not parse still shows an error, not the welcome', (tester) async {
      final adapter = _FakeAdapter([() => _json(200, {'unexpected': true})]);
      await tester.pumpWidget(_wrap(_apiWith(adapter)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'hi');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(find.text("Hi, I'm Penny"), findsNothing);
      expect(find.textContaining("I'm having trouble"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('stat-card trend icon uses a neutral color regardless of up/down direction', (tester) async {
      final adapter = _FakeAdapter([
        () => _json(200, {
              'reply': 'Spending: R 4,230 12% higher than last month',
              'model': 'qwen2.5:3b-instruct-q4_K_M',
              'web_search_enabled': false,
            }),
        () => _json(200, {
              'reply': 'Net worth: R 4,230 12% lower than last month',
              'model': 'qwen2.5:3b-instruct-q4_K_M',
              'web_search_enabled': false,
            }),
      ]);
      final theme = AppTheme.light();
      final textMuted = theme.extension<AppTokens>()!.muted;
      final success = theme.extension<AppTokens>()!.positive;

      await tester.pumpWidget(_wrap(_apiWith(adapter)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'How is my spending?');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      final upIcon = tester.widget<Icon>(find.byIcon(Icons.trending_up));
      expect(upIcon.color, textMuted);
      expect(upIcon.color, isNot(success));

      await tester.enterText(find.byType(TextField), 'How is my net worth?');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      final downIcon = tester.widget<Icon>(find.byIcon(Icons.trending_down));
      expect(downIcon.color, textMuted);
      expect(downIcon.color, isNot(success));
    });
  });

  group('A question from another screen', () {
    testWidgets('waits in the input box and is not sent on its own', (tester) async {
      final adapter = _FakeAdapter([]);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          chatbotApiProvider.overrideWithValue(_apiWith(adapter)),
          chatDraftProvider.overrideWith((ref) => 'Where should I cut?'),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const ChatbotScreen()),
      ));
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Where should I cut?');
      expect(adapter.callCount, 0);
      final container = ProviderScope.containerOf(tester.element(find.byType(ChatbotScreen)));
      expect(container.read(chatDraftProvider), isNull);
    });

    testWidgets('arriving while the tab is already open fills the box too', (tester) async {
      await tester.pumpWidget(_wrap(_apiWith(_FakeAdapter([]))));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(ChatbotScreen)));

      container.read(chatDraftProvider.notifier).state = 'Where should I cut?';
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Where should I cut?');
      expect(container.read(chatDraftProvider), isNull);
    });
  });
}
