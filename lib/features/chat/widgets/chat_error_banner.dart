import 'package:flutter/material.dart';

import 'package:parley/core/failures.dart';

/// Inline error banner shown above the composer.
///
/// A not-configured failure offers Settings; every other failure offers
/// Retry.
class ChatErrorBanner extends StatelessWidget {
  const ChatErrorBanner({
    super.key,
    required this.error,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final AppFailure error;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final bool needsSettings = error is NotConfiguredFailure;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.errorContainer,
      child: Row(
        children: [
          Expanded(
            child: Text(
              error.userMessage,
              key: const Key('chatError'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
          if (needsSettings)
            TextButton(
              key: const Key('chatSettingsButton'),
              onPressed: onOpenSettings,
              child: const Text('Settings'),
            )
          else
            TextButton(
              key: const Key('chatRetryButton'),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}
