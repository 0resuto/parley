import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:parley/core/ui/state_views.dart';
import 'package:parley/data/models/chat.dart';
import 'package:parley/data/models/unit.dart';
import 'package:parley/data/repositories/chat_repository.dart';
import 'package:parley/features/settings/document_screen.dart';
import 'package:parley/features/settings/settings_providers.dart';
import 'package:parley/features/settings/stt_models_controller.dart';
import 'package:parley/services/documents/document_store.dart';
import 'package:parley/services/stt/stt_engine.dart';
import 'package:parley/services/stt/stt_service.dart';
import '../../debug/demo_chat.dart';
import 'chat_controller.dart';
import 'chat_session_navigation.dart';
import 'message_speech_controller.dart';
import 'rules_tool.dart';
import 'stt_controller.dart';
import 'tokenizer.dart';
import 'widgets/chat_app_bar.dart';
import 'widgets/chat_error_banner.dart';
import 'widgets/chat_message_list.dart';
import 'widgets/edit_message_dialog.dart';
import 'widgets/message_composer.dart';
import 'widgets/user_message_actions_menu.dart';
import 'word_popup.dart';

export 'widgets/empty_chat.dart' show ChatStarterPrompt, chatStarterPrompts;

/// Chat screen per SPEC 5.3 and 7 (PLAN 6.4).
///
/// Message list (newest at bottom), multiline composer with Send / Stop,
/// error banner with Retry or Settings, streaming text as plain [Text].
/// Assistant messages are full-width text; user messages are right-aligned
/// tonal bubbles. Holds no business logic: all sends go through
/// [ChatController].
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, this.initialConversationId});

  /// Preselects a conversation (used by tests and, later, history).
  /// When null the most recent conversation is opened, or a new one
  /// is created when none exists.
  final int? initialConversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver, ChatSessionNavigation<ChatScreen> {
  late final TextEditingController _input;
  late final ScrollController _scroll;
  late final FocusNode _inputFocus;
  bool _keyboardVisible = false;
  bool _stickToBottom = true;
  double? _lastListHeight;
  final Set<int> _undoing = {};

  /// Composer text as it was when the current dictation started; partial and
  /// final results replace only the dictated part.
  String _sttInputBase = '';

  /// Whether the composer has something to send; drives the Send button.
  bool _canSend = false;

  @override
  int? get initialConversationId => widget.initialConversationId;

  @override
  void clearComposer() {
    _input.clear();
  }

  @override
  void resetScrollAnchor() {
    _stickToBottom = true;
    _lastListHeight = null;
  }

  @override
  void initState() {
    super.initState();
    _input = TextEditingController()..addListener(_onInputChanged);
    _scroll = ScrollController();
    _inputFocus = FocusNode();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(start);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    cancelStt();
    disposeSession();
    _input.removeListener(_onInputChanged);
    _inputFocus.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    final bool canSend = _input.text.trim().isNotEmpty;
    if (canSend != _canSend && mounted) {
      setState(() {
        _canSend = canSend;
      });
    }
  }

  /// Drops keyboard focus from the composer.
  @override
  void dismissKeyboard() {
    if (_inputFocus.hasFocus) {
      _inputFocus.unfocus();
    }
  }

  /// Stops voice input without waiting for a final result.
  @override
  void cancelStt() {
    try {
      unawaited(ref.read(sttControllerProvider.notifier).cancel());
    } catch (_) {
      // The provider is already gone during app teardown.
    }
  }

  /// Drops composer focus when the system hides the keyboard.
  ///
  /// The Android back button hides the keyboard without moving focus away
  /// from the field. The field then regains primary focus when a route or
  /// a bottom sheet closes, which reopens the keyboard (for example after
  /// adding a word from the chat).
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool visible = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (_keyboardVisible && !visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _inputFocus.hasFocus) {
          _inputFocus.unfocus();
        }
      });
    }
    _keyboardVisible = visible;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      cancelStt();
      // Best-effort background notes update (PLAN 7.4, SPEC 5.6).
      // Never blocks the UI; failures are only logged.
      unawaited(ref.read(tutorSchedulerProvider).onAppPaused());
    }
  }

  Future<void> _send() async {
    final int? id = conversationId;
    if (id == null) {
      return;
    }
    cancelStt();
    final String text = _input.text;
    if (text.trim().isEmpty) {
      return;
    }
    final ChatController controller = ref.read(
      chatControllerProvider(id).notifier,
    );
    if (ref.read(chatControllerProvider(id)).isStreaming) {
      return;
    }
    _stickToBottom = true;
    await controller.send(text);
    if (!mounted) {
      return;
    }
    final ChatState state = ref.read(chatControllerProvider(id));
    // Early failures (offline / not configured) keep the typed text in
    // [ChatState.draft]; success clears it. The field is cleared only when
    // it still holds the sent text in the same conversation, so a message
    // typed during the stream (or after switching chats) is not wiped
    // (A-32).
    if (state.draft.isEmpty && conversationId == id && _input.text == text) {
      _input.clear();
    }
    await refreshTitle();
    scrollToBottom();
    await _maybeAutoPlay(id);
  }

  /// Sends [message] straight from an empty-chat suggestion.
  Future<void> _startWithPrompt(String message) async {
    if (conversationId == null) {
      return;
    }
    _input.text = message;
    _input.selection = TextSelection.collapsed(offset: message.length);
    await _send();
  }

  Future<void> _stop() async {
    final int? id = conversationId;
    if (id == null) {
      return;
    }
    await ref.read(chatControllerProvider(id).notifier).stop();
    if (!mounted) {
      return;
    }
    await refreshTitle();
    scrollToBottom();
  }

  Future<void> _retry() async {
    final int? id = conversationId;
    if (id == null) {
      return;
    }
    await ref.read(chatControllerProvider(id).notifier).retry();
    if (!mounted) {
      return;
    }
    await refreshTitle();
    scrollToBottom();
    await _maybeAutoPlay(id);
  }

  /// Toggles speech for one assistant message (PLAN 8.2, SPEC 5.8).
  ///
  /// Best-effort: TTS failures never break the chat UI.
  Future<void> _toggleSpeech(ChatMessage message) async {
    try {
      await ref
          .read(messageSpeechProvider.notifier)
          .toggle(message.id, message.content);
    } catch (_) {
      // Speak is best-effort; visible text never changes because of audio.
    }
  }

  /// Auto-plays the latest assistant reply when the setting is on (8.2).
  ///
  /// Called once after a completed send/retry. Stopped partials are not
  /// auto-played because [_stop] never calls this.
  Future<void> _maybeAutoPlay(int conversationId) async {
    try {
      final List<ChatMessage> messages = ref
          .read(chatControllerProvider(conversationId))
          .messages;
      if (messages.isEmpty) {
        return;
      }
      final ChatMessage last = messages.last;
      if (last.role != ChatRole.assistant) {
        return;
      }
      await ref
          .read(messageSpeechProvider.notifier)
          .maybeAutoPlay(last.id, last.content);
    } catch (_) {
      // Auto-play is best-effort.
    }
  }

  /// Starts or stops dictation (SPEC 5.8).
  Future<void> _toggleMic() async {
    final SttState stt = ref.read(sttControllerProvider);
    if (stt.phase == SttPhase.listening) {
      await ref.read(sttControllerProvider.notifier).stop();
      return;
    }
    if (stt.phase != SttPhase.idle) {
      return;
    }
    // Hide the keyboard: its clicks would otherwise be recorded.
    _inputFocus.unfocus();
    _sttInputBase = _input.text;
    await ref.read(sttControllerProvider.notifier).start();
  }

  /// Applies recognition updates and failures to the composer.
  void _onSttChanged(SttState? previous, SttState next) {
    if (next.failureSequence != (previous?.failureSequence ?? 0)) {
      final SttFailure? failure = next.failure;
      if (failure != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.userMessage)));
      }
    }
    if (next.resultSequence != (previous?.resultSequence ?? 0)) {
      _applyDictation(next.finalText, finalResult: true);
      return;
    }
    if (next.phase == SttPhase.listening &&
        next.partial != (previous?.partial ?? '')) {
      _applyDictation(next.partial, finalResult: false);
    }
  }

  /// Replaces the dictated part of the composer, keeping text typed before
  /// the microphone was opened.
  void _applyDictation(String recognized, {required bool finalResult}) {
    if (recognized.trim().isEmpty) {
      return;
    }
    final String base = _sttInputBase;
    final String text;
    if (base.isEmpty) {
      text = recognized;
    } else if (base.endsWith(' ')) {
      text = '$base$recognized';
    } else {
      text = '$base $recognized';
    }
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    if (!finalResult) {
      return;
    }
    final int? id = conversationId;
    if (id == null || !ref.read(sttSettingsProvider).autoSend) {
      return;
    }
    if (ref.read(chatControllerProvider(id)).isStreaming) {
      return;
    }
    unawaited(_send());
  }

  void _openWordPopup(
    UnitIndex index,
    String surface,
    String key,
    String sentence,
  ) {
    _inputFocus.unfocus();
    final Unit? unit = index.lookup(key) ?? index.lookupPhrase(key);
    showWordPopup(
      context: context,
      surface: surface,
      wordKey: key,
      sentence: sentence,
      initialUnit: unit,
    );
  }

  /// Keeps the bottom anchored when the list viewport changes (keyboard or
  /// composer height), but only if the user was already at the newest message.
  void _onListHeight(double height) {
    final double? previous = _lastListHeight;
    _lastListHeight = height;
    if (previous == null || (previous - height).abs() < 1) {
      return;
    }
    if (_stickToBottom) {
      scrollToBottom(jump: true);
    }
  }

  /// Scrolls the list so the newest message stays visible.
  ///
  /// The callback is scheduled even when the controller has no clients
  /// yet: on the first build after opening a conversation the [ListView]
  /// is not attached until the next frame, so a synchronous
  /// [ScrollController.hasClients] check would silently skip the scroll
  /// and leave the list at its top.
  @override
  void scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) {
        return;
      }
      if (jump) {
        _jumpToBottom();
        return;
      }
      try {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      } catch (_) {
        // List not laid out yet; the next build will show the bottom.
      }
    });
  }

  /// Jumps to the end, repeating while the lazy list refines its extent
  /// estimate as the last items are laid out.
  void _jumpToBottom([int attempts = 5, double previousMax = -1]) {
    if (!mounted || !_scroll.hasClients) {
      return;
    }
    final double max = _scroll.position.maxScrollExtent;
    _scroll.jumpTo(max);
    if (max != previousMax && attempts > 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _jumpToBottom(attempts - 1, max),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (starting || conversationId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chat')),
        body: loadError != null
            ? ErrorStateView(
                onRetry: start,
                retryKey: const Key('chatLoadRetryButton'),
              )
            : const LoadingStateView(),
      );
    }
    final int id = conversationId!;
    final ChatState state = ref.watch(chatControllerProvider(id));
    final SttState sttState = ref.watch(sttControllerProvider);
    final int? playingMessageId = ref.watch(
      messageSpeechProvider.select(
        (MessageSpeechState speech) => speech.playingId,
      ),
    );
    final bool voiceReady = ref.watch(
      sttModelsControllerProvider.select(
        (SttModelsState state) => state.statusOf(SttEngineKind.whisper).isReady,
      ),
    );
    ref.listen<SttState>(sttControllerProvider, _onSttChanged);
    // Follow the growing streamed reply, so new text stays visible (A-33).
    ref.listen(chatControllerProvider(id), (
      ChatState? previous,
      ChatState next,
    ) {
      final int before = previous?.streamingText.length ?? 0;
      if (next.streamingText.length > before) {
        scrollToBottom();
      }
    });
    final UnitIndex index = ref
        .watch(unitIndexProvider)
        .maybeWhen(data: (v) => v, orElse: UnitIndex.empty);

    return Scaffold(
      // The shell owns the keyboard inset for tab screens.
      resizeToAvoidBottomInset: false,
      appBar: ChatAppBar(
        title: title,
        showDemo: demoChatEnabled,
        onNewChat: newChat,
        onOpenHistory: openHistory,
        onOpenDemoChat: openDemoChat,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                _onListHeight(constraints.maxHeight);
                return ChatMessageList(
                  state: state,
                  index: index,
                  scrollController: _scroll,
                  playingMessageId: playingMessageId,
                  undoing: _undoing,
                  onPromptSelected: _startWithPrompt,
                  onStickToBottomChanged: (bool stick) {
                    _stickToBottom = stick;
                  },
                  onWordTap: _openWordPopup,
                  onUserLongPress:
                      (
                        ChatMessage message,
                        Offset globalPosition,
                        bool canEdit,
                      ) => _showUserMessageActions(
                        message,
                        globalPosition: globalPosition,
                        canEdit: canEdit,
                      ),
                  onEditMessage: _editMessage,
                  onToggleSpeech: _toggleSpeech,
                  onCopyMessage: _copyMessage,
                  onRegenerate: _regenerate,
                  onUndoRules: _undoRules,
                  onViewRules: _viewRules,
                );
              },
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.error != null)
                  ChatErrorBanner(
                    error: state.error!,
                    onRetry: _retry,
                    onOpenSettings: openSettings,
                  ),
                MessageComposer(
                  controller: _input,
                  focusNode: _inputFocus,
                  state: state,
                  sttState: sttState,
                  voiceReady: voiceReady,
                  canSend: _canSend,
                  onSend: _send,
                  onStop: _stop,
                  onToggleMic: _toggleMic,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Long-press menu for the user's own messages.
  ///
  /// User bubbles stay clean; Copy (and Edit for the newest message) live
  /// behind a long press. The visible pencil beside the newest message is
  /// the direct edit shortcut.
  Future<void> _showUserMessageActions(
    ChatMessage message, {
    required Offset globalPosition,
    required bool canEdit,
  }) async {
    final UserMessageAction? action = await showUserMessageActionsMenu(
      context,
      globalPosition: globalPosition,
      canEdit: canEdit,
    );
    if (!mounted) {
      return;
    }
    switch (action) {
      case UserMessageAction.copy:
        await _copyMessage(message);
      case UserMessageAction.edit:
        await _editMessage(message);
      case null:
        return;
    }
  }

  Future<void> _copyMessage(ChatMessage message) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: message.content));
    if (mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Copied to clipboard.')),
      );
    }
  }

  Future<void> _regenerate() async {
    final int? id = conversationId;
    if (id == null) {
      return;
    }
    await ref.read(chatControllerProvider(id).notifier).regenerate();
    if (mounted) {
      await refreshTitle();
      scrollToBottom();
      await _maybeAutoPlay(id);
    }
  }

  Future<void> _editMessage(ChatMessage message) async {
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext context) {
        return EditMessageDialog(initialText: message.content);
      },
    );
    if (text == null || !mounted) {
      return;
    }
    await ref
        .read(chatControllerProvider(conversationId!).notifier)
        .editLastUserMessage(message.id, text);
    if (mounted) {
      await refreshTitle();
      scrollToBottom();
      await _maybeAutoPlay(conversationId!);
    }
  }

  Future<void> _undoRules(ChatMessage message, RulesUpdatedEvent event) async {
    if (event.versionId.isEmpty || _undoing.contains(message.id)) {
      return;
    }
    setState(() {
      _undoing.add(message.id);
    });
    try {
      final DocumentStore docs = ref.read(documentStoreProvider);
      await docs.restore(DocumentKind.rules, event.versionId);
      final String reverted = buildRulesUpdatedEvent(
        summary: event.summary,
        versionId: event.versionId,
        reverted: true,
      );
      await ref
          .read(chatRepositoryProvider)
          .updateMessageContent(message.id, reverted);
      final int? id = conversationId;
      if (id != null) {
        await ref.read(chatControllerProvider(id).notifier).refresh();
      }
      if (mounted) {
        setState(() {});
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not restore.')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _undoing.remove(message.id);
        });
      } else {
        _undoing.remove(message.id);
      }
    }
  }

  void _viewRules() {
    _inputFocus.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const DocumentScreen(kind: DocumentKind.rules),
      ),
    );
  }
}
