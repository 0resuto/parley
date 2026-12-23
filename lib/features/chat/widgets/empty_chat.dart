import 'package:flutter/material.dart';

/// Starter suggestion shown in an empty chat.
typedef ChatStarterPrompt = ({String label, String message, IconData icon});

/// First messages offered in an empty chat.
const List<ChatStarterPrompt> chatStarterPrompts = [
  (
    label: 'Tell me about your day',
    message: 'Tell me about your day.',
    icon: Icons.wb_sunny_outlined,
  ),
  (
    label: "Let's practice ordering food",
    message: "Let's practice ordering food.",
    icon: Icons.restaurant_outlined,
  ),
  (
    label: 'Teach me travel phrases',
    message: 'Teach me useful travel phrases.',
    icon: Icons.flight_takeoff,
  ),
  (
    label: 'Correct my English',
    message: 'Correct my English as we chat.',
    icon: Icons.spellcheck,
  ),
];

/// Empty-chat placeholder with starter prompt buttons.
class EmptyChatView extends StatelessWidget {
  const EmptyChatView({
    super.key,
    required this.prompts,
    required this.onPromptSelected,
  });

  final List<ChatStarterPrompt> prompts;
  final ValueChanged<String> onPromptSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.forum_outlined,
                  size: 30,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Start a conversation',
                key: const Key('chatEmptyTitle'),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Pick a starter or write your own message.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (int i = 0; i < prompts.length; i++)
                    StarterPromptButton(
                      key: Key('chatStarterPrompt$i'),
                      prompt: prompts[i],
                      onPressed: () => onPromptSelected(prompts[i].message),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soft pill-shaped starter suggestion in the empty chat.
class StarterPromptButton extends StatelessWidget {
  const StarterPromptButton({
    super.key,
    required this.prompt,
    required this.onPressed,
  });

  final ChatStarterPrompt prompt;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(prompt.icon, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: 8),
              Flexible(
                child: Text(prompt.label, style: theme.textTheme.labelLarge),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
