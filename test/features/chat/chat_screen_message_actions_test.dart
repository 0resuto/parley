import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/models/chat.dart';
import 'package:parley/services/llm/llm_client.dart';

import 'chat_screen_harness.dart';

void main() {
  setUp(setUpChatScreenHarness);
  tearDown(tearDownChatScreenHarness);

  group('ChatScreen 6.4', () {
    testWidgets('copy and edit actions for a user message', (
      WidgetTester tester,
    ) async {
      final Conversation conversation = await chats.createConversation();
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.user,
        content: 'original message',
      );
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.assistant,
        content: 'assistant reply',
      );
      final List<ChatMessage> messages = await chats.listMessages(
        conversation.id,
      );
      final ChatMessage userMessage = messages.firstWhere(
        (ChatMessage message) => message.content == 'original message',
      );
      llm.streamHandler = (_) => Stream.fromIterable([
        const TextDelta('fresh reply'),
        const StreamDone(),
      ]);
      await pumpChatNoHook(tester);

      expect(
        find.byKey(Key('chatMessageCopy_${userMessage.id}')),
        findsNothing,
      );
      expect(
        find.byKey(Key('chatMessageEdit_${userMessage.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('chatMessageRegenerate_${userMessage.id}')),
        findsNothing,
      );

      final List<MethodCall> clipboard = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add(call);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await tester.longPress(
        find.descendant(
          of: find.byKey(const Key('chatList')),
          matching: find.text('original message'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatMessageCopy')), findsOneWidget);
      expect(find.byKey(const Key('chatMessageEdit')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chatMessageCopy')));
      await tester.pumpAndSettle();
      expect(
        (clipboard.single.arguments as Map<String, dynamic>)['text'],
        'original message',
      );
      expect(find.text('Copied to clipboard.'), findsOneWidget);

      await tester.tap(find.byKey(Key('chatMessageEdit_${userMessage.id}')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('chatEditMessageField')),
        'corrected message',
      );
      await tester.tap(find.byKey(const Key('chatEditMessageSave')));
      await tester.pumpAndSettle();

      expect(find.text('corrected message'), findsWidgets);
      expect(find.text('original message'), findsNothing);
      expect(find.text('fresh reply'), findsOneWidget);
      expect(find.text('assistant reply'), findsNothing);
    });

    testWidgets('regenerate replaces the newest assistant reply', (
      WidgetTester tester,
    ) async {
      final Conversation conversation = await chats.createConversation();
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.user,
        content: 'question',
      );
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.assistant,
        content: 'old reply',
      );
      final List<ChatMessage> messages = await chats.listMessages(
        conversation.id,
      );
      final ChatMessage assistant = messages.firstWhere(
        (ChatMessage message) => message.content == 'old reply',
      );
      llm.streamHandler = (_) => Stream.fromIterable([
        const TextDelta('new reply'),
        const StreamDone(),
      ]);
      await pumpChatNoHook(tester);

      expect(
        find.byKey(Key('assistantSpeakButton_${assistant.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('chatMessageCopy_${assistant.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('chatMessageRegenerate_${assistant.id}')),
        findsOneWidget,
      );
      expect(find.byKey(Key('chatMessageEdit_${assistant.id}')), findsNothing);
      expect(find.byIcon(Icons.volume_up), findsOneWidget);

      await tester.tap(
        find.byKey(Key('chatMessageRegenerate_${assistant.id}')),
      );
      await tester.pumpAndSettle();

      expect(find.text('new reply'), findsOneWidget);
      expect(find.text('old reply'), findsNothing);
      expect(llm.streamCalls, hasLength(1));
    });

    testWidgets('older messages offer only copy', (WidgetTester tester) async {
      final Conversation conversation = await chats.createConversation();
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.user,
        content: 'first message',
      );
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.assistant,
        content: 'first reply',
      );
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.user,
        content: 'second message',
      );
      await chats.addMessage(
        conversationId: conversation.id,
        role: ChatRole.assistant,
        content: 'second reply',
      );
      final List<ChatMessage> messages = await chats.listMessages(
        conversation.id,
      );
      final ChatMessage firstUser = messages.firstWhere(
        (ChatMessage message) => message.content == 'first message',
      );
      final ChatMessage firstReply = messages.firstWhere(
        (ChatMessage message) => message.content == 'first reply',
      );
      final ChatMessage secondUser = messages.firstWhere(
        (ChatMessage message) => message.content == 'second message',
      );
      final ChatMessage secondReply = messages.firstWhere(
        (ChatMessage message) => message.content == 'second reply',
      );
      await pumpChatNoHook(tester);

      expect(find.byKey(Key('chatMessageEdit_${firstUser.id}')), findsNothing);
      expect(
        find.byKey(Key('chatMessageCopy_${firstReply.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('chatMessageRegenerate_${firstReply.id}')),
        findsNothing,
      );
      expect(
        find.byKey(Key('chatMessageEdit_${secondUser.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('chatMessageRegenerate_${secondReply.id}')),
        findsOneWidget,
      );

      await tester.longPress(
        find.descendant(
          of: find.byKey(const Key('chatList')),
          matching: find.text('first message'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatMessageCopy')), findsOneWidget);
      expect(find.byKey(const Key('chatMessageEdit')), findsNothing);
    });
  });
}
