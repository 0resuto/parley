import 'package:flutter/material.dart';

/// App bar for the chat screen.
///
/// Shows the demo entry when [showDemo] is true, plus the New chat and
/// History actions.
class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ChatAppBar({
    super.key,
    required this.title,
    required this.showDemo,
    required this.onNewChat,
    required this.onOpenHistory,
    required this.onOpenDemoChat,
  });

  final String title;
  final bool showDemo;
  final VoidCallback onNewChat;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenDemoChat;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: Text(title),
      actions: [
        if (showDemo)
          IconButton(
            key: const Key('chatDemoButton'),
            icon: const Icon(Icons.science_outlined),
            tooltip: 'Open demo chat',
            onPressed: onOpenDemoChat,
          ),
        TextButton(
          key: const Key('chatNewChatButton'),
          onPressed: onNewChat,
          child: const Text('New chat'),
        ),
        IconButton(
          key: const Key('chatHistoryButton'),
          icon: const Icon(Icons.history),
          tooltip: 'History',
          onPressed: onOpenHistory,
        ),
      ],
    );
  }
}
