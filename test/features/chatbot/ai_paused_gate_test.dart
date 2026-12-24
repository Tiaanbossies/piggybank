import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggybank/core/config/remote_config.dart';
import 'package:piggybank/core/config/remote_config_repository.dart';
import 'package:piggybank/features/chatbot/widgets/ai_paused_gate.dart';

Widget _host(Override override) {
  return ProviderScope(
    overrides: [override],
    child: const MaterialApp(
      home: AiPausedGate(child: Text('penny-chat', key: Key('penny-child'))),
    ),
  );
}

RemoteConfig _config({required bool aiOn}) => RemoteConfig.fromJson({
      'flags': {'ai_features_enabled': aiOn},
      'min_supported_build': 1,
    });

void main() {
  testWidgets('shows the paused message and hides Penny when AI is off', (tester) async {
    await tester.pumpWidget(
      _host(remoteConfigProvider.overrideWith((ref) async => _config(aiOn: false))),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai-paused-message')), findsOneWidget);
    expect(find.byKey(const Key('penny-child')), findsNothing);
  });

  testWidgets('shows Penny when AI is on', (tester) async {
    await tester.pumpWidget(
      _host(remoteConfigProvider.overrideWith((ref) async => _config(aiOn: true))),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('penny-child')), findsOneWidget);
    expect(find.byKey(const Key('ai-paused-message')), findsNothing);
  });

  testWidgets('a failed config read keeps Penny visible (fail-open for display only)', (tester) async {
    await tester.pumpWidget(
      _host(remoteConfigProvider.overrideWith((ref) async => throw StateError('offline'))),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('penny-child')), findsOneWidget);
  });
}
