import 'package:flutter/material.dart';

import 'package:parley/data/models/chat.dart';

import '../message_text.dart';
import '../tokenizer.dart';
import 'chat_action_icon.dart';

/// Full-width plain text for the assistant reply that is still streaming.
class StreamingMessageText extends StatelessWidget {
  const StreamingMessageText({
    super.key,
    required this.content,
    required this.index,
    required this.onWordTap,
  });

  final String content;
  final UnitIndex index;
  final WordTapCallback onWordTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: MessageText(
        rawText: content,
        index: index,
        style: Theme.of(context).textTheme.bodyLarge,
        onWordTap: onWordTap,
      ),
    );
  }
}

/// Full-width assistant message with Play, Copy and Regenerate actions.
class AssistantMessage extends StatelessWidget {
  const AssistantMessage({
    super.key,
    required this.message,
    required this.index,
    required this.isPlaying,
    required this.canRegenerate,
    required this.onWordTap,
    required this.onToggleSpeech,
    required this.onCopy,
    required this.onRegenerate,
  });

  final ChatMessage message;
  final UnitIndex index;
  final bool isPlaying;
  final bool canRegenerate;
  final WordTapCallback onWordTap;
  final VoidCallback onToggleSpeech;
  final VoidCallback onCopy;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: MessageText(
            rawText: message.content,
            index: index,
            style: Theme.of(context).textTheme.bodyLarge,
            onWordTap: onWordTap,
          ),
        ),
        _assistantActions(context),
      ],
    );
  }

  /// Playback, Copy and Regenerate under an assistant message.
  Widget _assistantActions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChatActionIcon(
            buttonKey: Key('assistantSpeakButton_${message.id}'),
            icon: isPlaying ? Icons.stop : Icons.volume_up,
            tooltip: isPlaying ? 'Stop' : 'Play',
            onPressed: onToggleSpeech,
          ),
          ChatActionIcon(
            buttonKey: Key('chatMessageCopy_${message.id}'),
            icon: Icons.copy_rounded,
            tooltip: 'Copy',
            onPressed: onCopy,
          ),
          if (canRegenerate)
            ChatActionIcon(
              buttonKey: Key('chatMessageRegenerate_${message.id}'),
              icon: Icons.refresh_rounded,
              tooltip: 'Regenerate reply',
              onPressed: onRegenerate,
            ),
        ],
      ),
    );
  }
}
