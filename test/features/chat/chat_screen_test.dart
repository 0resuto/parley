import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/core/theme.dart';
import 'package:parley/data/models/chat.dart';
import 'package:parley/services/llm/llm_client.dart';

import 'chat_screen_harness.dart';

void main() {
  setUp(setUpChatScreenHarness);
  tearDown(tearDownChatScreenHarness);

  group('ChatScreen 6.4', () {
    testWidgets('send shows user bubble and streamed reply', (
      WidgetTester tester,
    ) async {
      llm.streamHandler = (_) => Stream.fromIterable([
        const TextDelta('Hello there'),
        const StreamDone(),
      ]);
      await pumpChat(tester);

      expect(find.text('Start a conversation'), findsOneWidget);
      // New conversation: title and AppBar action share the text.
      expect(find.text('New chat'), findsNWidgets(2));
      expect(find.byKey(const Key('chatInput')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hello chat');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();

      // User message appears (bubble) and the title retitles to it,
      // so it shows twice; the assistant reply shows once.
      expect(find.text('hello chat'), findsWidgets);
      expect(find.text('Hello there'), findsOneWidget);
      // Composer is cleared after a successful send.
      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      expect(input.controller?.text ?? '', isEmpty);
    });

    testWidgets('empty chat offers starters that send a message', (
      WidgetTester tester,
    ) async {
      llm.streamHandler = (_) => Stream.fromIterable([
        const TextDelta('Nice to meet you!'),
        const StreamDone(),
      ]);
      await pumpChat(tester);

      expect(find.text('Start a conversation'), findsOneWidget);
      expect(find.byKey(const Key('chatStarterPrompt0')), findsOneWidget);
      expect(find.text("Let's practice ordering food"), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('chatStarterPrompt0'))).height,
        greaterThanOrEqualTo(44),
      );

      await tester.tap(find.byKey(const Key('chatStarterPrompt0')));
      await tester.pumpAndSettle();

      expect(llm.streamCalls, hasLength(1));
      expect(llm.streamCalls.single.last.content, 'Tell me about your day.');
      expect(find.text('Tell me about your day.'), findsWidgets);
      expect(find.text('Nice to meet you!'), findsOneWidget);
      expect(find.text('Start a conversation'), findsNothing);
    });

    testWidgets('Stop button during streaming keeps partial', (
      WidgetTester tester,
    ) async {
      final StreamController<LlmEvent> events = StreamController<LlmEvent>();
      llm.streamHandler = (_) => events.stream;
      await pumpChat(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hello');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pump();
      // Wait until streaming starts.
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byKey(const Key('chatStopButton')), findsOneWidget);
      expect(find.byKey(const Key('chatSendButton')), findsNothing);

      events.add(const TextDelta('par'));
      await tester.pump();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('par').evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.text('par'), findsWidgets);

      await tester.tap(find.byKey(const Key('chatStopButton')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chatSendButton')), findsNothing);
      expect(find.byKey(const Key('chatMicButton')), findsOneWidget);
      expect(find.text('par'), findsWidgets);
      // Close with real async: cancelling the stopped subscription needs
      // real async and would hang under FakeAsync.
      await tester.runAsync(() => events.close());
    });

    testWidgets('typing during a stream is not wiped by send', (
      WidgetTester tester,
    ) async {
      final StreamController<LlmEvent> events = StreamController<LlmEvent>();
      llm.streamHandler = (_) => events.stream;
      await pumpChatNoHook(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'first');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pump();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(const Key('chatStopButton')).evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.byKey(const Key('chatStopButton')), findsOneWidget);

      // The user starts the next message while the reply is streaming.
      await tester.enterText(find.byKey(const Key('chatInput')), 'second');

      events.add(const TextDelta('reply'));
      events.add(const StreamDone());
      // Closing needs real async (see the Stop test above).
      await tester.runAsync(() => events.close());
      await tester.pumpAndSettle();

      // The next message typed during the stream must survive the send's
      // completion (A-32).
      expect(find.byKey(const Key('chatSendButton')), findsOneWidget);
      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      expect(input.controller?.text, 'second');
    });

    testWidgets('the composer stays usable while a reply streams', (
      WidgetTester tester,
    ) async {
      final StreamController<LlmEvent> events = StreamController<LlmEvent>();
      llm.streamHandler = (_) => events.stream;
      await pumpChatNoHook(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'first');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pump();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(const Key('chatStopButton')).evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.byKey(const Key('chatStopButton')), findsOneWidget);

      // While the reply is still streaming the field accepts the next
      // message; Send is replaced by Stop (T-19).
      await tester.enterText(
        find.byKey(const Key('chatInput')),
        'second draft',
      );
      await tester.pump();

      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      expect(input.controller?.text, 'second draft');
      expect(find.byKey(const Key('chatSendButton')), findsNothing);
      expect(find.byKey(const Key('chatStopButton')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chatStopButton')));
      await tester.pumpAndSettle();
      // Stopping keeps the unsent draft.
      final TextField afterStop = tester.widget(
        find.byKey(const Key('chatInput')),
      );
      expect(afterStop.controller?.text, 'second draft');
      await tester.runAsync(() => events.close());
    });

    testWidgets('streaming text keeps the list scrolled to the bottom', (
      WidgetTester tester,
    ) async {
      final StreamController<LlmEvent> events = StreamController<LlmEvent>();
      llm.streamHandler = (_) => events.stream;
      await pumpChatNoHook(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hi');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pump();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(const Key('chatStopButton')).evaluate().isNotEmpty) {
          break;
        }
      }

      final ListView list = tester.widget(find.byKey(const Key('chatList')));
      final ScrollController controller = list.controller!;
      expect(controller.position.pixels, 0);

      // A long chunk makes the streaming bubble overflow the viewport;
      // the list must follow the growing text (A-33).
      final String long = List<String>.generate(
        80,
        (int i) => 'line $i',
      ).join('\n');
      events.add(TextDelta(long));
      await tester.pumpAndSettle();

      expect(
        controller.position.pixels,
        closeTo(controller.position.maxScrollExtent, 1),
      );
      await tester.runAsync(() => events.close());
    });

    testWidgets('a growing stream pulls the list back to the bottom', (
      WidgetTester tester,
    ) async {
      final StreamController<LlmEvent> events = StreamController<LlmEvent>();
      llm.streamHandler = (_) => events.stream;
      await pumpChatNoHook(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hi');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pump();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(const Key('chatStopButton')).evaluate().isNotEmpty) {
          break;
        }
      }

      final ListView list = tester.widget(find.byKey(const Key('chatList')));
      final ScrollController controller = list.controller!;

      final String long = List<String>.generate(
        80,
        (int i) => 'line $i',
      ).join('\n');
      events.add(TextDelta(long));
      await tester.pumpAndSettle();
      expect(
        controller.position.pixels,
        closeTo(controller.position.maxScrollExtent, 1),
      );

      // The user scrolls up to re-read; the next grown chunk must bring
      // the list back to the newest text (T-19: auto-scroll).
      await tester.drag(
        find.byKey(const Key('chatList')),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(
        controller.position.pixels,
        lessThan(controller.position.maxScrollExtent),
      );

      events.add(const TextDelta('\nand more'));
      await tester.pumpAndSettle();
      expect(
        controller.position.pixels,
        closeTo(controller.position.maxScrollExtent, 1),
      );
      await tester.runAsync(() => events.close());
    });

    testWidgets('streaming text uses the real unit index', (
      WidgetTester tester,
    ) async {
      await units.add(text: 'heifer');
      final StreamController<LlmEvent> events = StreamController<LlmEvent>();
      llm.streamHandler = (_) => events.stream;
      await pumpChatNoHook(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hi');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pump();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(const Key('chatStopButton')).evaluate().isNotEmpty) {
          break;
        }
      }

      events.add(const TextDelta('Say heifer please'));
      await tester.pumpAndSettle();

      // Before the reply is persisted the streaming bubble must already
      // highlight the dictionary word (A-34).
      final RichText rich = tester.widget<RichText>(
        find.byWidgetPredicate(
          (Widget w) =>
              w is RichText && w.text.toPlainText().contains('heifer'),
        ),
      );
      final TextSpan root = rich.text as TextSpan;
      // Text wraps the given span in its own root span.
      final TextSpan inner = root.children!.single as TextSpan;
      final TextSpan heifer = inner.children!.whereType<TextSpan>().firstWhere(
        (TextSpan span) => span.text == 'heifer',
      );
      expect(heifer.style?.color, learningWordColor);
      expect(heifer.recognizer, isNotNull);

      await tester.runAsync(() => events.close());
    });

    testWidgets('composer floats over the chat list', (
      WidgetTester tester,
    ) async {
      final Conversation conversation = await chats.createConversation();
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.user,
        content: 'hello',
      );
      await pumpChatNoHook(tester);

      final Rect list = tester.getRect(find.byKey(const Key('chatList')));
      final Rect input = tester.getRect(find.byKey(const Key('chatInput')));
      // The list reaches below the field: chat content can scroll behind it.
      expect(list.bottom, greaterThan(input.bottom));
    });
  });
}
