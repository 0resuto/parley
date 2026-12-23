import 'package:flutter/material.dart';

import 'package:parley/core/ui/state_views.dart';
import 'package:parley/data/models/chat.dart';

import '../chat_controller.dart';
import '../rules_tool.dart';
import '../tokenizer.dart';
import 'assistant_message.dart';
import 'chat_event_chip.dart';
import 'empty_chat.dart';
import 'user_message_bubble.dart';

/// Scrollable chat message list with its loading and empty states.
///
/// Renders the user bubbles, assistant messages, event chips and the
/// in-progress streaming reply, and reports when the user drags the list away
/// from or back to the newest message.
class ChatMessageList extends StatelessWidget {
  const ChatMessageList({
    super.key,
    required this.state,
    required this.index,
    required this.scrollController,
    required this.playingMessageId,
    required this.undoing,
    required this.onPromptSelected,
    required this.onStickToBottomChanged,
    required this.onWordTap,
    required this.onUserLongPress,
    required this.onEditMessage,
    required this.onToggleSpeech,
    required this.onCopyMessage,
    required this.onRegenerate,
    required this.onUndoRules,
    required this.onViewRules,
  });

  final ChatState state;
  final UnitIndex index;
  final ScrollController scrollController;
  final int? playingMessageId;
  final Set<int> undoing;
  final ValueChanged<String> onPromptSelected;
  final ValueChanged<bool> onStickToBottomChanged;
  final void Function(
    UnitIndex index,
    String surface,
    String key,
    String sentence,
  )
  onWordTap;
  final void Function(ChatMessage message, Offset globalPosition, bool canEdit)
  onUserLongPress;
  final ValueChanged<ChatMessage> onEditMessage;
  final ValueChanged<ChatMessage> onToggleSpeech;
  final ValueChanged<ChatMessage> onCopyMessage;
  final VoidCallback onRegenerate;
  final void Function(ChatMessage message, RulesUpdatedEvent event) onUndoRules;
  final VoidCallback onViewRules;

  @override
  Widget build(BuildContext context) {
    if (state.isLoading) {
      return const LoadingStateView();
    }
    final List<ChatMessage> messages = state.messages;
    final bool streaming = state.isStreaming;
    if (messages.isEmpty && !streaming) {
      return EmptyChatView(
        prompts: chatStarterPrompts,
        onPromptSelected: onPromptSelected,
      );
    }
    final int extra = streaming ? 1 : 0;
    int lastUserIndex = -1;
    int lastAssistantIndex = -1;
    for (int i = messages.length - 1; i >= 0; i--) {
      if (lastUserIndex == -1 && messages[i].role == ChatRole.user) {
        lastUserIndex = i;
      }
      if (lastAssistantIndex == -1 && messages[i].role == ChatRole.assistant) {
        lastAssistantIndex = i;
      }
      if (lastUserIndex != -1 && lastAssistantIndex != -1) {
        break;
      }
    }
    final bool canRegenerate = lastAssistantIndex > lastUserIndex;
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        if (notification is ScrollUpdateNotification &&
            notification.dragDetails != null) {
          onStickToBottomChanged(
            notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - 32,
          );
        }
        return false;
      },
      child: ListView.builder(
        key: const Key('chatList'),
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
        itemCount: messages.length + extra,
        itemBuilder: (BuildContext context, int indexBuilder) {
          if (indexBuilder >= messages.length) {
            final String text = state.streamingText.isEmpty
                ? '...'
                : state.streamingText;
            return StreamingMessageText(
              content: text,
              index: index,
              onWordTap: (String surface, String key, String sentence) =>
                  onWordTap(index, surface, key, sentence),
            );
          }
          final ChatMessage message = messages[indexBuilder];
          switch (message.role) {
            case ChatRole.user:
              final bool canEdit = !streaming && indexBuilder == lastUserIndex;
              return UserMessageBubble(
                message: message,
                index: index,
                onWordTap: (String surface, String key, String sentence) =>
                    onWordTap(index, surface, key, sentence),
                onLongPress: (LongPressStartDetails details) =>
                    onUserLongPress(message, details.globalPosition, canEdit),
                onEdit: canEdit ? () => onEditMessage(message) : null,
              );
            case ChatRole.assistant:
              return AssistantMessage(
                message: message,
                index: index,
                isPlaying: playingMessageId == message.id,
                canRegenerate:
                    !streaming &&
                    canRegenerate &&
                    indexBuilder == lastAssistantIndex,
                onWordTap: (String surface, String key, String sentence) =>
                    onWordTap(index, surface, key, sentence),
                onToggleSpeech: () => onToggleSpeech(message),
                onCopy: () => onCopyMessage(message),
                onRegenerate: onRegenerate,
              );
            case ChatRole.event:
              return ChatEventChip(
                message: message,
                undoing: undoing.contains(message.id),
                onUndo: (RulesUpdatedEvent event) =>
                    onUndoRules(message, event),
                onView: onViewRules,
              );
          }
        },
      ),
    );
  }
}
