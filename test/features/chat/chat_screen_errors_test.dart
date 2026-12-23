import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/core/failures.dart';
import 'package:parley/data/repositories/chat_repository.dart';
import 'package:parley/features/chat/chat_controller.dart';
import 'package:parley/features/chat/chat_screen.dart';
import 'package:parley/features/dictionary/dictionary_providers.dart';
import 'package:parley/features/settings/settings_providers.dart';
import 'package:parley/features/settings/settings_screen.dart';
import 'package:parley/services/llm/llm_client.dart';

import 'chat_screen_harness.dart';

void main() {
  setUp(setUpChatScreenHarness);
  tearDown(tearDownChatScreenHarness);

  group('ChatScreen 6.4', () {
    testWidgets('error banner with Retry recovers', (
      WidgetTester tester,
    ) async {
      int calls = 0;
      final StreamController<LlmEvent> errorStream =
          StreamController<LlmEvent>();
      llm.streamHandler = (_) {
        calls++;
        if (calls == 1) {
          Future(() {
            errorStream.add(const TextDelta('partial '));
            errorStream.addError(const ServerFailure());
          });
          return errorStream.stream;
        }
        return Stream.fromIterable([
          const TextDelta('recovered'),
          const StreamDone(),
        ]);
      };
      await pumpChat(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hi');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();

      expect(find.text(const ServerFailure().userMessage), findsOneWidget);
      expect(find.byKey(const Key('chatRetryButton')), findsOneWidget);
      // Partial text is discarded.
      expect(find.text('partial '), findsNothing);

      await tester.tap(find.byKey(const Key('chatRetryButton')));
      await tester.pumpAndSettle();

      expect(find.text('recovered'), findsOneWidget);
      expect(find.text(const ServerFailure().userMessage), findsNothing);
      expect(calls, 2);
      unawaited(errorStream.close());
    });

    testWidgets('offline send keeps typed text and shows message', (
      WidgetTester tester,
    ) async {
      connectivity.setOnline(false);
      await pumpChat(tester);

      await tester.enterText(
        find.byKey(const Key('chatInput')),
        'hello offline',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();

      expect(find.text(const OfflineFailure().userMessage), findsOneWidget);
      expect(llm.streamCalls, isEmpty);
      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      expect(input.controller?.text, 'hello offline');
    });

    testWidgets('not configured reply offers Settings and opens it', (
      WidgetTester tester,
    ) async {
      settings.configured = false;
      await pumpChat(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hello');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();

      expect(
        find.text(const NotConfiguredFailure().userMessage),
        findsOneWidget,
      );
      // NotConfigured offers Settings instead of Retry (T-19).
      expect(find.byKey(const Key('chatRetryButton')), findsNothing);
      // The typed text is kept for after the user configures the app.
      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      expect(input.controller?.text, 'hello');

      await tester.tap(find.byKey(const Key('chatSettingsButton')));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('initial load failure shows an error with Retry', (
      WidgetTester tester,
    ) async {
      final FailingChatLoadRepository failing = FailingChatLoadRepository(
        clock: clock,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatRepositoryProvider.overrideWithValue(failing),
            unitRepositoryProvider.overrideWithValue(units),
            clockProvider.overrideWithValue(clock),
            settingsRepositoryProvider.overrideWithValue(settings),
            documentStoreProvider.overrideWithValue(docs),
            connectivityServiceProvider.overrideWithValue(connectivity),
            llmClientProvider.overrideWithValue(llm),
          ],
          child: const MaterialApp(home: ChatScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong.'), findsOneWidget);
      expect(find.byKey(const Key('chatLoadRetryButton')), findsOneWidget);
    });

    testWidgets('Retry after initial load failure opens the chat', (
      WidgetTester tester,
    ) async {
      final FlakyChatLoadRepository flaky = FlakyChatLoadRepository(
        clock: clock,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatRepositoryProvider.overrideWithValue(flaky),
            unitRepositoryProvider.overrideWithValue(units),
            clockProvider.overrideWithValue(clock),
            settingsRepositoryProvider.overrideWithValue(settings),
            documentStoreProvider.overrideWithValue(docs),
            connectivityServiceProvider.overrideWithValue(connectivity),
            llmClientProvider.overrideWithValue(llm),
          ],
          child: const MaterialApp(home: ChatScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('chatLoadRetryButton')));
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong.'), findsNothing);
      expect(find.text('Start a conversation'), findsOneWidget);
    });
  });
}
