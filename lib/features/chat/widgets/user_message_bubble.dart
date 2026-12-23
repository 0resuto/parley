import 'package:flutter/material.dart';

import 'package:parley/core/theme.dart';
import 'package:parley/data/models/chat.dart';

import '../message_text.dart';
import '../tokenizer.dart';
import 'chat_action_icon.dart';

/// Right-aligned tonal bubble for a user message.
///
/// The bubble shows the pencil shortcut when [onEdit] is set and opens the
/// long-press actions menu through [onLongPress].
class UserMessageBubble extends StatelessWidget {
  const UserMessageBubble({
    super.key,
    required this.message,
    required this.index,
    required this.onWordTap,
    required this.onLongPress,
    this.onEdit,
  });

  final ChatMessage message;
  final UnitIndex index;
  final WordTapCallback onWordTap;
  final GestureLongPressStartCallback onLongPress;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (onEdit != null)
          ChatActionIcon(
            buttonKey: Key('chatMessageEdit_${message.id}'),
            icon: Icons.edit_outlined,
            tooltip: 'Edit message',
            onPressed: onEdit!,
          ),
        Flexible(
          child: GestureDetector(
            onLongPressStart: onLongPress,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.82,
              ),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: chatBubbleColor,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: MessageText(
                  rawText: message.content,
                  index: index,
                  style: Theme.of(context).textTheme.bodyLarge,
                  onWordTap: onWordTap,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
