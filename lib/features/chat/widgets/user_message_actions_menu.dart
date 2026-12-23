import 'package:flutter/material.dart';

/// Actions offered by the long-press menu on a user message.
enum UserMessageAction { copy, edit }

/// Shows the long-press menu for a user message at [globalPosition].
///
/// Returns the chosen action, or null when the menu is dismissed. Edit is
/// included only when [canEdit] is true.
Future<UserMessageAction?> showUserMessageActionsMenu(
  BuildContext context, {
  required Offset globalPosition,
  required bool canEdit,
}) async {
  final RenderBox overlay =
      Overlay.of(context).context.findRenderObject()! as RenderBox;
  final Offset local = overlay.globalToLocal(globalPosition);
  final ColorScheme colors = Theme.of(context).colorScheme;
  final String? action = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      local.dx,
      local.dy,
      overlay.size.width - local.dx,
      overlay.size.height - local.dy,
    ),
    clipBehavior: Clip.antiAlias,
    popUpAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    ),
    items: [
      PopupMenuItem<String>(
        key: const Key('chatMessageCopy'),
        value: 'copy',
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.copy_rounded, size: 20, color: colors.onSurfaceVariant),
            const SizedBox(width: 12),
            const Text('Copy'),
          ],
        ),
      ),
      if (canEdit)
        PopupMenuItem<String>(
          key: const Key('chatMessageEdit'),
          value: 'edit',
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.edit_outlined,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              const Text('Edit'),
            ],
          ),
        ),
    ],
  );
  return switch (action) {
    'copy' => UserMessageAction.copy,
    'edit' => UserMessageAction.edit,
    _ => null,
  };
}
