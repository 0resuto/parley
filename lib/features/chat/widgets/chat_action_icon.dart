import 'package:flutter/material.dart';

/// Compact icon button for actions attached to a chat message.
///
/// [buttonKey] is placed on the inner [IconButton] so callers and tests
/// address the tappable button itself.
class ChatActionIcon extends StatelessWidget {
  const ChatActionIcon({
    super.key,
    required this.buttonKey,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return IconButton(
      key: buttonKey,
      icon: Icon(icon, size: 18),
      tooltip: tooltip,
      color: colors.onSurfaceVariant,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
    );
  }
}
