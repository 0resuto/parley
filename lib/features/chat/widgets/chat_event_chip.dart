import 'package:flutter/material.dart';

import 'package:parley/data/models/chat.dart';

import '../rules_tool.dart';

/// Centered chip for a chat event message.
///
/// Rules updates also offer Undo (unless already reverted) and View; unknown
/// event payloads fall back to a plain chip with the raw content.
class ChatEventChip extends StatelessWidget {
  const ChatEventChip({
    super.key,
    required this.message,
    required this.undoing,
    required this.onUndo,
    required this.onView,
  });

  final ChatMessage message;
  final bool undoing;
  final ValueChanged<RulesUpdatedEvent> onUndo;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final RulesUpdatedEvent? event = parseRulesUpdatedEvent(message.content);
    if (event == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Chip(
            label: Text(message.content),
            visualDensity: VisualDensity.compact,
          ),
        ),
      );
    }
    final String label = event.reverted ? 'Reverted' : 'Rules updated';
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Chip(
              key: const Key('rulesUpdatedChip'),
              label: Text(label),
              visualDensity: VisualDensity.compact,
            ),
            if (!event.reverted && event.versionId.isNotEmpty)
              TextButton(
                key: const Key('rulesUndoButton'),
                onPressed: undoing ? null : () => onUndo(event),
                child: undoing
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Undo'),
              ),
            TextButton(
              key: const Key('rulesViewButton'),
              onPressed: onView,
              child: const Text('View'),
            ),
          ],
        ),
      ),
    );
  }
}
