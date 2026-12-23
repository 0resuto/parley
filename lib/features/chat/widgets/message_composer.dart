import 'package:flutter/material.dart';

import 'package:parley/features/chat/chat_controller.dart';
import 'package:parley/features/chat/stt_controller.dart';
import 'package:parley/features/chat/stt_mic_button.dart';
import 'package:parley/features/chat/stt_spectrum.dart';

/// Bottom composer: multiline input with a Send / Stop / Mic trailing action,
/// plus the listening spectrum or processing status above it.
class MessageComposer extends StatelessWidget {
  const MessageComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.state,
    required this.sttState,
    required this.voiceReady,
    required this.canSend,
    required this.onSend,
    required this.onStop,
    required this.onToggleMic,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ChatState state;
  final SttState sttState;
  final bool voiceReady;
  final bool canSend;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final VoidCallback onToggleMic;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool showSpectrum = voiceReady && sttState.isListening;
    final Widget? trailing = _trailingAction(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showSpectrum)
          Semantics(
            key: const Key('chatListeningIndicator'),
            liveRegion: true,
            excludeSemantics: true,
            label: 'Listening. Speak now.',
            child: const Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 2),
              child: SttSpectrum(),
            ),
          )
        else if (voiceReady && sttState.isProcessing)
          const SttStatusLine(),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: sttState.isListening
                    ? colors.outline
                    : colors.outlineVariant,
                width: sttState.isListening ? 1.5 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('chatInput'),
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText: 'Type a message',
                      filled: false,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.fromLTRB(16, 14, 6, 14),
                    ),
                  ),
                ),
                if (trailing != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: SizedBox(
                      width: 52,
                      height: 52,
                      child: AnimatedSwitcher(
                        key: const Key('chatTrailingAction'),
                        duration: const Duration(milliseconds: 180),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder:
                            (Widget child, Animation<double> animation) {
                              return FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: 0.82, end: 1)
                                      .animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: Curves.easeOut,
                                        ),
                                      ),
                                  child: child,
                                ),
                              );
                            },
                        child: trailing,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget? _trailingAction(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    if (state.isStreaming) {
      return KeyedSubtree(
        key: const ValueKey<String>('stop'),
        child: Center(
          child: IconButton(
            key: const Key('chatStopButton'),
            icon: const Icon(Icons.stop),
            iconSize: composerActionIconSize,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(
              width: composerActionSize,
              height: composerActionSize,
            ),
            visualDensity: composerActionDensity,
            style: IconButton.styleFrom(
              backgroundColor: colors.secondaryContainer,
              foregroundColor: colors.onSecondaryContainer,
            ),
            tooltip: 'Stop',
            onPressed: onStop,
          ),
        ),
      );
    }
    if (voiceReady && sttState.isProcessing) {
      return const KeyedSubtree(
        key: ValueKey<String>('busy'),
        child: Center(
          child: SizedBox(
            key: Key('chatMicBusy'),
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (voiceReady && sttState.isListening) {
      return KeyedSubtree(
        key: const ValueKey<String>('mic'),
        child: Center(
          child: SttMicButton(isListening: true, onPressed: onToggleMic),
        ),
      );
    }
    if (canSend) {
      return KeyedSubtree(
        key: const ValueKey<String>('send'),
        child: Center(
          child: IconButton(
            key: const Key('chatSendButton'),
            icon: const Icon(Icons.send),
            iconSize: composerActionIconSize,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(
              width: composerActionSize,
              height: composerActionSize,
            ),
            visualDensity: composerActionDensity,
            style: IconButton.styleFrom(
              backgroundColor: colors.surfaceContainerHigh,
              foregroundColor: colors.primary,
            ),
            tooltip: 'Send',
            onPressed: onSend,
          ),
        ),
      );
    }
    if (voiceReady) {
      return KeyedSubtree(
        key: const ValueKey<String>('mic'),
        child: Center(
          child: SttMicButton(isListening: false, onPressed: onToggleMic),
        ),
      );
    }
    return null;
  }
}

/// Processing status shown above the composer while speech is finalized.
class SttStatusLine extends StatelessWidget {
  const SttStatusLine({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
      child: Row(
        key: const Key('chatProcessingIndicator'),
        children: [
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Processing...',
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
