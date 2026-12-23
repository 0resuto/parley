import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/models/chat.dart';
import 'package:parley/services/llm/llm_client.dart';

import 'chat_screen_harness.dart';

void main() {
  setUp(setUpChatScreenHarness);
  tearDown(tearDownChatScreenHarness);

  group('ChatScreen 6.4', () {
    testWidgets('New chat in an empty chat does not create a duplicate', (
      WidgetTester tester,
    ) async {
      await pumpChatNoHook(tester);
      expect(await chats.listConversations(), hasLength(1));
      expect(find.text('Start a conversation'), findsOneWidget);

      // The tap is a no-op: the empty chat already is a new chat, and the
      // typed draft survives (PLAN 21.1).
      await tester.enterText(find.byKey(const Key('chatInput')), 'draft');
      await tester.tap(find.byKey(const Key('chatNewChatButton')));
      await tester.pumpAndSettle();

      expect(await chats.listConversations(), hasLength(1));
      expect(find.text('Start a conversation'), findsOneWidget);
      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      expect(input.controller?.text, 'draft');
    });

    testWidgets('reopens the last opened chat instead of the newest', (
      WidgetTester tester,
    ) async {
      final Conversation first = await chats.createConversation();
      await chats.addMessage(
        conversationId: first.id,
        role: ChatRole.user,
        content: 'First chat',
      );
      clock.advance(const Duration(minutes: 5));
      final Conversation second = await chats.createConversation();
      await chats.addMessage(
        conversationId: second.id,
        role: ChatRole.user,
        content: 'Second chat',
      );
      await session.setLastConversationId(first.id);

      await pumpChatNoHook(tester);

      expect(find.text('First chat'), findsWidgets);
      expect(find.text('Second chat'), findsNothing);
    });

    testWidgets('falls back when the remembered chat is gone', (
      WidgetTester tester,
    ) async {
      final Conversation only = await chats.createConversation();
      await chats.addMessage(
        conversationId: only.id,
        role: ChatRole.user,
        content: 'Only chat',
      );
      await session.setLastConversationId(999);

      await pumpChatNoHook(tester);

      expect(find.text('Only chat'), findsWidgets);
    });

    testWidgets('New chat after a message starts a fresh conversation', (
      WidgetTester tester,
    ) async {
      llm.streamHandler = (_) =>
          Stream.fromIterable([const TextDelta('reply'), const StreamDone()]);
      await pumpChatNoHook(tester);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hello');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chatNewChatButton')));
      await tester.pumpAndSettle();

      expect(await chats.listConversations(), hasLength(2));
      expect(find.text('Start a conversation'), findsOneWidget);
    });

    testWidgets('opens the conversation at the newest message', (
      WidgetTester tester,
    ) async {
      final Conversation conversation = await chats.createConversation();
      for (int i = 0; i < 30; i++) {
        await chats.addMessage(
          conversationId: conversation.id,
          role: i.isEven ? ChatRole.user : ChatRole.assistant,
          content:
              'message $i\n'
              '${List<String>.generate(i + 1, (int j) => 'line $j').join('\n')}',
        );
      }

      await pumpChatNoHook(tester);

      final ListView list = tester.widget(find.byKey(const Key('chatList')));
      final ScrollController controller = list.controller!;
      expect(controller.position.maxScrollExtent, greaterThan(0));
      // Restarting the app must show the end of the conversation, not the
      // first stored message (bug: list stayed at offset 0).
      expect(
        controller.position.pixels,
        closeTo(controller.position.maxScrollExtent, 1),
      );
      expect(find.textContaining('message 29'), findsOneWidget);
    });

    testWidgets('hiding the keyboard also drops composer focus', (
      WidgetTester tester,
    ) async {
      addTearDown(tester.view.resetViewInsets);
      await pumpChatNoHook(tester);

      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      final FocusNode focus = input.focusNode!;
      await tester.tap(find.byKey(const Key('chatInput')));
      await tester.pump();
      expect(focus.hasFocus, isTrue);

      // The keyboard opens, then the system back button hides it while
      // the field itself keeps focus.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      await tester.pump();

      // Without the fix the field stayed focused and any later route or
      // bottom-sheet pop restored focus and reopened the keyboard.
      expect(focus.hasFocus, isFalse);
    });

    testWidgets('tapping the chat keeps the composer focused', (
      WidgetTester tester,
    ) async {
      await pumpChatNoHook(tester);

      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      final FocusNode focus = input.focusNode!;
      await tester.tap(find.byKey(const Key('chatInput')));
      await tester.pump();
      expect(focus.hasFocus, isTrue);

      await tester.tapAt(const Offset(400, 400));
      await tester.pump();

      // The keyboard must stay open so the chat can be scrolled.
      expect(focus.hasFocus, isTrue);
    });

    testWidgets('opening history drops composer focus', (
      WidgetTester tester,
    ) async {
      await pumpChatNoHook(tester);

      final TextField input = tester.widget(find.byKey(const Key('chatInput')));
      final FocusNode focus = input.focusNode!;
      await tester.tap(find.byKey(const Key('chatInput')));
      await tester.pump();
      expect(focus.hasFocus, isTrue);

      await tester.tap(find.byKey(const Key('chatHistoryButton')));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
    });

    testWidgets('a slow switch cannot overwrite a newer one', (
      WidgetTester tester,
    ) async {
      final GatedChatRepository gated = GatedChatRepository(clock: clock);
      final Conversation alpha = await gated.createConversation(title: 'Alpha');
      await gated.addMessage(
        conversationId: alpha.id,
        role: ChatRole.user,
        content: 'alpha msg',
      );
      clock.advance(const Duration(minutes: 1));
      await gated.createConversation(title: 'Beta');
      chats = gated;
      gated.gatedId = alpha.id;
      gated.gate = Completer<void>();

      await pumpChatNoHook(tester);
      // The most recent conversation (Beta, empty) is open.
      expect(find.text('Start a conversation'), findsOneWidget);

      // Pick Alpha in history (its title became the first message): the
      // lookup hangs.
      await tester.tap(find.byKey(const Key('chatHistoryButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('alpha msg'));
      await tester.pumpAndSettle();

      // While Alpha is still loading, the user creates a new chat.
      await tester.tap(find.byKey(const Key('chatNewChatButton')));
      await tester.pumpAndSettle();
      expect(find.text('Start a conversation'), findsOneWidget);

      // The slow Alpha switch finishes last and must be ignored (A-35).
      gated.gate!.complete();
      await tester.pumpAndSettle();

      expect(find.text('Start a conversation'), findsOneWidget);
      expect(find.text('alpha msg'), findsNothing);
    });

    testWidgets('debug demo chat is added to history', (
      WidgetTester tester,
    ) async {
      await pumpChatNoHook(tester);
      await tester.tap(find.byKey(const Key('chatDemoButton')));
      await tester.pumpAndSettle();

      expect(find.text('Demo chat'), findsWidgets);
      final List<Conversation> conversations = await chats.listConversations();
      final Conversation demo = conversations.singleWhere(
        (Conversation c) => c.title == 'Demo chat',
      );
      final List<ChatMessage> messages = await chats.listMessages(demo.id);
      expect(messages, hasLength(8));
      expect(messages.first.content, 'Demo chat');
      expect(messages.last.role, ChatRole.assistant);
    });
  });
}
