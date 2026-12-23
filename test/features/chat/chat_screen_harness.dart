import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/models/chat.dart';
import 'package:parley/data/repositories/chat_repository.dart';
import 'package:parley/features/chat/chat_controller.dart';
import 'package:parley/features/chat/chat_screen.dart';
import 'package:parley/features/chat/chat_session_store.dart';
import 'package:parley/features/dictionary/dictionary_providers.dart';
import 'package:parley/features/settings/settings_providers.dart';
import 'package:parley/features/settings/stt_models_controller.dart';
import 'package:parley/services/documents/document_store.dart';
import 'package:parley/services/llm/llm_client.dart';
import 'package:parley/services/settings/settings_repository.dart';
import 'package:parley/services/settings/stt_settings.dart';
import 'package:parley/services/stt/stt_engine.dart';
import 'package:parley/services/stt/stt_model_manager.dart';
import 'package:parley/services/stt/stt_providers.dart';
import 'package:parley/services/tts/tts_service.dart';

import '../../helpers/fake_chat_repository.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_connectivity_service.dart';
import '../../helpers/fake_stt_service.dart';
import '../../helpers/fake_unit_repository.dart';

// Shared fixtures for the ChatScreen widget tests. Each test file runs in its
// own isolate; within a file `setUpChatScreenHarness` resets every fixture so
// tests never share state.

class FakeChatSettings implements SettingsRepository {
  @override
  String get meaningLanguage => 'ru';

  @override
  Future<void> setMeaningLanguage(String value) async {}

  FakeChatSettings({this.configured = true});

  bool configured;

  @override
  String get baseUrl => 'https://example.com/v1';

  @override
  String get model => 'test-model';

  @override
  int get newWordPercent => 10;

  @override
  bool get autoPlay => false;

  @override
  double get speechSpeed => 1.0;

  @override
  Future<void> setBaseUrl(String value) async {}

  @override
  Future<void> setModel(String value) async {}

  @override
  Future<void> setNewWordPercent(int value) async {}

  @override
  Future<void> setAutoPlay(bool value) async {}

  @override
  Future<void> setSpeechSpeed(double value) async {}

  @override
  bool get contextTranslation => true;

  @override
  Future<void> setContextTranslation(bool value) async {}

  @override
  Future<bool> isLlmConfigured() async => configured;
}

/// [FakeChatRepository] double that always fails the initial load (9.1).
class FailingChatLoadRepository extends FakeChatRepository {
  FailingChatLoadRepository({required super.clock});

  @override
  Future<List<Conversation>> listConversations() async {
    throw StateError('db unavailable');
  }
}

/// [FakeChatRepository] double that fails once, then works (for Retry).
class FlakyChatLoadRepository extends FakeChatRepository {
  FlakyChatLoadRepository({required super.clock});

  bool failNext = true;

  @override
  Future<List<Conversation>> listConversations() async {
    if (failNext) {
      failNext = false;
      throw StateError('db unavailable');
    }
    return super.listConversations();
  }
}

/// [FakeChatRepository] whose [getConversation] can be held open (A-35).
class GatedChatRepository extends FakeChatRepository {
  GatedChatRepository({required super.clock});

  int? gatedId;
  Completer<void>? gate;

  @override
  Future<Conversation?> getConversation(int id) async {
    if (id == gatedId) {
      final Completer<void>? blocker = gate;
      if (blocker != null) {
        await blocker.future;
      }
    }
    return super.getConversation(id);
  }
}

class FakeChatLlmClient implements LlmClient {
  FakeChatLlmClient({this.streamHandler});

  Stream<LlmEvent> Function(List<LlmMessage> messages)? streamHandler;
  final List<List<LlmMessage>> streamCalls = [];

  @override
  Future<String> complete(
    List<LlmMessage> messages, {
    double temperature = 0.2,
  }) {
    throw UnimplementedError();
  }

  @override
  Stream<LlmEvent> streamChat(
    List<LlmMessage> messages, {
    List<Map<String, dynamic>>? tools,
    double temperature = 0.8,
  }) {
    streamCalls.add(messages);
    if (streamHandler != null) {
      return streamHandler!(messages);
    }
    return Stream.value(const StreamDone());
  }
}

class TestModelsController extends SttModelsController {
  TestModelsController({this.ready = true});

  static const SttModelsState _ready =
      SttModelsState(<SttEngineKind, SttModelStatus>{
        SttEngineKind.moonshine: SttModelStatus(phase: SttModelPhase.ready),
        SttEngineKind.whisper: SttModelStatus(
          phase: SttModelPhase.ready,
          progress: 1,
        ),
      });
  static const SttModelsState _empty =
      SttModelsState(<SttEngineKind, SttModelStatus>{
        SttEngineKind.moonshine: SttModelStatus(),
        SttEngineKind.whisper: SttModelStatus(),
      });

  bool ready;

  @override
  SttModelsState build() => ready ? _ready : _empty;

  void setReady(bool value) {
    ready = value;
    state = value ? _ready : _empty;
  }

  @override
  Future<void> ensureRequired() async {}
}

late FakeClock clock;
late FakeChatRepository chats;
late FakeUnitRepository units;
late FakeChatSettings settings;
late FakeConnectivityService connectivity;
late FakeChatLlmClient llm;
late MemoryDocumentStore docs;
late FakeSttService stt;
late MemorySttSettings sttSettings;
late FakeTtsService tts;
late MemoryChatSessionStore session;
late TestModelsController models;
final DateTime initial = DateTime.utc(2026, 4, 1, 12);

void setUpChatScreenHarness() {
  clock = FakeClock(initial);
  chats = FakeChatRepository(clock: clock);
  units = FakeUnitRepository(clock: clock);
  settings = FakeChatSettings();
  connectivity = FakeConnectivityService();
  llm = FakeChatLlmClient();
  docs = MemoryDocumentStore();
  stt = FakeSttService();
  sttSettings = MemorySttSettings();
  tts = FakeTtsService();
  session = MemoryChatSessionStore();
  models = TestModelsController();
}

Future<void> tearDownChatScreenHarness() async {
  await connectivity.dispose();
  await stt.dispose();
  await tts.dispose();
}

Future<void> pumpChat(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        chatRepositoryProvider.overrideWithValue(chats),
        unitRepositoryProvider.overrideWithValue(units),
        clockProvider.overrideWithValue(clock),
        settingsRepositoryProvider.overrideWithValue(settings),
        documentStoreProvider.overrideWithValue(docs),
        connectivityServiceProvider.overrideWithValue(connectivity),
        llmClientProvider.overrideWithValue(llm),
        sttServiceProvider.overrideWithValue(stt),
        sttSettingsProvider.overrideWithValue(sttSettings),
        chatSessionStoreProvider.overrideWithValue(session),
        sttModelsControllerProvider.overrideWith(() => models),
        ttsServiceProvider.overrideWithValue(tts),
      ],
      child: const MaterialApp(home: ChatScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

/// [pumpChat] with the real reply hook replaced: it opens the app
/// database, which leaves a pending timer in the fake-async zone.
Future<void> pumpChatNoHook(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        chatRepositoryProvider.overrideWithValue(chats),
        unitRepositoryProvider.overrideWithValue(units),
        clockProvider.overrideWithValue(clock),
        settingsRepositoryProvider.overrideWithValue(settings),
        documentStoreProvider.overrideWithValue(docs),
        connectivityServiceProvider.overrideWithValue(connectivity),
        llmClientProvider.overrideWithValue(llm),
        sttServiceProvider.overrideWithValue(stt),
        sttSettingsProvider.overrideWithValue(sttSettings),
        chatSessionStoreProvider.overrideWithValue(session),
        sttModelsControllerProvider.overrideWith(() => models),
        ttsServiceProvider.overrideWithValue(tts),
        chatReplyHookProvider.overrideWithValue((_) async {}),
      ],
      child: const MaterialApp(home: ChatScreen()),
    ),
  );
  await tester.pumpAndSettle();
}
