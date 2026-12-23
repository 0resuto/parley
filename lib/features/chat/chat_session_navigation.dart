import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:parley/data/models/chat.dart';
import 'package:parley/data/repositories/chat_repository.dart';
import 'package:parley/features/settings/settings_screen.dart';

import '../../debug/demo_chat.dart';
import 'chat_controller.dart';
import 'chat_session_store.dart';
import 'conversations_screen.dart';

/// Conversation session lifecycle for the chat screen.
///
/// Owns which conversation is open ([conversationId], [title]), the initial
/// load state ([starting], [loadError]) and the stale-switch guard. Handles
/// the initial load, new chats, history, conversation switching, settings
/// and the demo chat. The host state supplies composer, speech and scroll
/// hooks and renders the active conversation.
mixin ChatSessionNavigation<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  /// Id of the open conversation, or null while the screen is starting.
  int? conversationId;

  /// App-bar title of the open conversation.
  String title = 'Chat';

  /// True until the initial conversation load finishes.
  bool starting = true;

  /// Error text shown when the initial load failed, or null.
  String? loadError;

  /// Preselects a conversation on first load.
  int? get initialConversationId;

  /// Clears the composer draft when switching conversations.
  void clearComposer();

  /// Stops voice input without waiting for a final result.
  void cancelStt();

  /// Drops composer focus when leaving for another route.
  void dismissKeyboard();

  /// Resets the bottom-anchoring state for a newly opened conversation.
  void resetScrollAnchor();

  /// Scrolls the message list to the newest message.
  void scrollToBottom({bool jump = false});

  /// Keeps the current conversation's controller alive while the screen
  /// switches between conversations (the controller is auto-disposed,
  /// A-31). Closed on switch and in [disposeSession].
  ProviderSubscription<ChatState>? _chatSubscription;

  /// Monotonic token: only the newest conversation switch or creation may
  /// apply its result, so a slower earlier one cannot win (A-35).
  int _switchToken = 0;

  /// Releases the controller subscription; call from the host's dispose.
  void disposeSession() {
    _chatSubscription?.close();
  }

  /// Listens to the controller of [id] (and stops listening to the
  /// previous one), so `refresh` can run before the next frame watches it.
  void _watchConversation(int id) {
    _chatSubscription?.close();
    _chatSubscription = ref.listenManual(chatControllerProvider(id), (_, _) {});
  }

  /// Best-effort scheduler trigger when leaving a conversation (7.4).
  void _notifyConversationLeft() {
    try {
      unawaited(ref.read(tutorSchedulerProvider).onConversationLeft());
    } catch (_) {
      // Scheduler never throws; UI must never break.
    }
  }

  /// Best-effort scheduler trigger when starting a new chat (7.4).
  void _notifyNewConversation() {
    try {
      unawaited(ref.read(tutorSchedulerProvider).onNewConversation());
    } catch (_) {
      // Scheduler never throws; UI must never break.
    }
  }

  /// Loads the initial conversation: the preset, the remembered one or the
  /// most recent one (creating a new one when history is empty).
  Future<void> start() async {
    if (mounted) {
      setState(() {
        starting = true;
        loadError = null;
      });
    }
    try {
      final ChatRepository chats = ref.read(chatRepositoryProvider);
      final ChatSessionStore session = ref.read(chatSessionStoreProvider);
      Conversation? chosen;
      final int? preset = initialConversationId;
      if (preset != null) {
        chosen = await chats.getConversation(preset);
      }
      chosen ??= await _lastOpened(chats, session);
      chosen ??= await _mostRecentOrNew(chats);
      if (!mounted) {
        return;
      }
      setState(() {
        conversationId = chosen!.id;
        title = chosen.title;
      });
      resetScrollAnchor();
      unawaited(_rememberConversation(chosen.id));
      _watchConversation(chosen.id);
      await ref.read(chatControllerProvider(chosen.id).notifier).refresh();
      if (!mounted) {
        return;
      }
      await refreshTitle();
      if (!mounted) {
        return;
      }
      setState(() {
        starting = false;
      });
      scrollToBottom(jump: true);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        starting = false;
        loadError = 'Something went wrong.';
      });
    }
  }

  Future<Conversation?> _lastOpened(
    ChatRepository chats,
    ChatSessionStore session,
  ) async {
    final int? id = session.lastConversationId;
    if (id == null) {
      return null;
    }
    try {
      return await chats.getConversation(id);
    } catch (_) {
      return null;
    }
  }

  Future<void> _rememberConversation(int id) async {
    try {
      await ref.read(chatSessionStoreProvider).setLastConversationId(id);
    } catch (_) {
      // Remembering the session is best-effort.
    }
  }

  Future<Conversation> _mostRecentOrNew(ChatRepository chats) async {
    final List<Conversation> all = await chats.listConversations();
    if (all.isEmpty) {
      return chats.createConversation();
    }
    return all.first;
  }

  /// Refreshes [title] from the repository (best effort).
  Future<void> refreshTitle() async {
    final int? id = conversationId;
    if (id == null) {
      return;
    }
    try {
      final Conversation? current = await ref
          .read(chatRepositoryProvider)
          .getConversation(id);
      if (!mounted || current == null) {
        return;
      }
      if (current.title != title) {
        setState(() {
          title = current.title;
        });
      }
    } catch (_) {
      // Title refresh is best-effort; the list already shows messages.
    }
  }

  /// Creates a new conversation unless the open chat is still empty.
  Future<void> newChat() async {
    dismissKeyboard();
    final int token = ++_switchToken;
    final int? currentId = conversationId;
    if (currentId != null) {
      final ChatState current = ref.read(chatControllerProvider(currentId));
      // An empty conversation is already a new chat: keep it (and the
      // draft) instead of stacking duplicate empty rows in history
      // (PLAN 21.1). The token bump above still cancels an in-flight
      // slower switch.
      if (current.messages.isEmpty &&
          !current.isStreaming &&
          !current.isLoading) {
        return;
      }
    }
    _notifyNewConversation();
    cancelStt();
    try {
      final Conversation created = await ref
          .read(chatRepositoryProvider)
          .createConversation();
      if (!mounted || token != _switchToken) {
        return;
      }
      setState(() {
        conversationId = created.id;
        title = created.title;
      });
      resetScrollAnchor();
      unawaited(_rememberConversation(created.id));
      clearComposer();
      _watchConversation(created.id);
      await ref.read(chatControllerProvider(created.id).notifier).refresh();
      if (!mounted || token != _switchToken) {
        return;
      }
      setState(() {});
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not create a chat.')));
    }
  }

  /// Opens history and switches to the picked conversation.
  Future<void> openHistory() async {
    dismissKeyboard();
    final int? currentId = conversationId;
    final int? selected = await Navigator.of(
      context,
    ).push<int>(MaterialPageRoute(builder: (_) => const ConversationsScreen()));
    if (!mounted) {
      return;
    }
    if (selected != null) {
      await _openConversation(selected);
      return;
    }
    if (currentId == null) {
      return;
    }
    // Returning without a pick: the current conversation may have been
    // deleted from history, so fall back to the most recent one.
    try {
      final Conversation? existing = await ref
          .read(chatRepositoryProvider)
          .getConversation(currentId);
      if (!mounted) {
        return;
      }
      if (existing == null) {
        await _openMostRecentOrNew();
      }
    } catch (_) {
      // Best-effort; the open chat stays as it is.
    }
  }

  Future<void> _openConversation(int id) async {
    final int token = ++_switchToken;
    _notifyConversationLeft();
    cancelStt();
    try {
      final Conversation? conversation = await ref
          .read(chatRepositoryProvider)
          .getConversation(id);
      if (!mounted || token != _switchToken) {
        return;
      }
      if (conversation == null) {
        await _openMostRecentOrNew();
        return;
      }
      setState(() {
        conversationId = conversation.id;
        title = conversation.title;
      });
      resetScrollAnchor();
      unawaited(_rememberConversation(conversation.id));
      clearComposer();
      _watchConversation(conversation.id);
      await ref
          .read(chatControllerProvider(conversation.id).notifier)
          .refresh();
      if (!mounted || token != _switchToken) {
        return;
      }
      await refreshTitle();
      if (!mounted || token != _switchToken) {
        return;
      }
      setState(() {});
      scrollToBottom(jump: true);
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open the chat.')));
    }
  }

  Future<void> _openMostRecentOrNew() async {
    final int token = ++_switchToken;
    cancelStt();
    try {
      final ChatRepository chats = ref.read(chatRepositoryProvider);
      final Conversation chosen = await _mostRecentOrNew(chats);
      if (!mounted || token != _switchToken) {
        return;
      }
      setState(() {
        conversationId = chosen.id;
        title = chosen.title;
      });
      resetScrollAnchor();
      unawaited(_rememberConversation(chosen.id));
      clearComposer();
      _watchConversation(chosen.id);
      await ref.read(chatControllerProvider(chosen.id).notifier).refresh();
      if (!mounted) {
        return;
      }
      await refreshTitle();
      if (!mounted || token != _switchToken) {
        return;
      }
      setState(() {});
      scrollToBottom(jump: true);
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open the chat.')));
    }
  }

  /// Opens the settings screen.
  void openSettings() {
    dismissKeyboard();
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  /// Creates (or reuses) the demo chat and opens it.
  Future<void> openDemoChat() async {
    dismissKeyboard();
    try {
      final int id = await ensureDemoChat(ref.read(chatRepositoryProvider));
      if (!mounted) {
        return;
      }
      await _openConversation(id);
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create the demo chat.')),
      );
    }
  }
}
