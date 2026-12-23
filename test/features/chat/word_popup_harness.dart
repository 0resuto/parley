import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/core/failures.dart';
import 'package:parley/data/models/unit.dart';
import 'package:parley/features/chat/chat_controller.dart';
import 'package:parley/features/chat/word_popup.dart';
import 'package:parley/features/dictionary/dictionary_providers.dart';
import 'package:parley/features/settings/settings_providers.dart';
import 'package:parley/services/dictionary/dictionary_service.dart';
import 'package:parley/services/dictionary/meaning_resolver.dart';
import 'package:parley/services/dictionary/user_dictionary_lookup.dart';
import 'package:parley/services/llm/llm_client.dart';
import 'package:parley/services/settings/secure_key_store.dart';
import 'package:parley/services/settings/settings_repository.dart';
import 'package:parley/services/translation/translation.dart';
import 'package:parley/services/tts/tts_service.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/fake_connectivity_service.dart';
import '../../helpers/fake_dictionary_service.dart';
import '../../helpers/fake_unit_repository.dart';

// Shared fixtures for the WordPopup widget tests. Each test file runs in its
// own isolate; within a file `setUpWordPopupHarness` resets every fixture so
// tests never share state.

class FakeTranslateLlm implements LlmClient {
  FakeTranslateLlm(this.script, {this.gate});

  final List<Object> script;

  /// When set, [complete] waits for it before returning the reply.
  final Completer<void>? gate;

  final List<List<LlmMessage>> calls = [];
  int _index = 0;

  @override
  Future<String> complete(
    List<LlmMessage> messages, {
    double temperature = 0.2,
  }) async {
    calls.add(messages);
    if (gate != null) {
      await gate!.future;
    }
    if (_index >= script.length) {
      throw StateError('script exhausted');
    }
    final Object next = script[_index++];
    if (next is String) {
      return next;
    }
    if (next is AppFailure) {
      throw next;
    }
    throw StateError('Bad script entry: $next');
  }

  @override
  Stream<LlmEvent> streamChat(
    List<LlmMessage> messages, {
    List<Map<String, dynamic>>? tools,
    double temperature = 0.8,
  }) {
    throw UnimplementedError();
  }
}

/// In-memory user-dictionary lookup fake (SPEC 5.12).
class FakeUserDictionaryLookup implements UserDictionaryLookup {
  FakeUserDictionaryLookup([Map<String, String> entries = const {}])
    : this.withDetails(entries: entries);

  FakeUserDictionaryLookup.withDetails({
    Map<String, String> entries = const {},
    Map<String, String> transcriptions = const {},
    Map<String, List<String>> examples = const {},
  }) : _entries = Map<String, String>.of(entries),
       _transcriptions = Map<String, String>.of(transcriptions),
       _examples = Map<String, List<String>>.of(examples);

  final Map<String, String> _entries;
  final Map<String, String> _transcriptions;
  final Map<String, List<String>> _examples;

  @override
  Future<DictionaryEntry?> lookup(
    String wordKey, {
    required String targetLang,
  }) async {
    final String key = wordKey.trim().toLowerCase();
    final String? translation = _entries[key];
    if (key.isEmpty || translation == null) {
      return null;
    }
    return DictionaryEntry(
      textKey: key,
      translation: translation,
      transcription: _transcriptions[key],
      examples: _examples[key] ?? const [],
    );
  }
}

/// [MeaningResolver] double whose dictionary lookups are scripted (T-19).
class ScriptedMeaningResolver extends MeaningResolver {
  ScriptedMeaningResolver(this.handler)
    : super(
        dictionary: FakeDictionaryService(),
        llm: FakeTranslateLlm(['unused']),
        connectivity: FakeConnectivityService(),
        userDictionaries: FakeUserDictionaryLookup(),
        settings: MemorySettingsRepository(MemorySecureKeyStore()),
      );

  final Future<DictionaryEntry?> Function(String textKey) handler;

  @override
  Future<DictionaryEntry?> dictionaryEntry(String textKey) => handler(textKey);
}

late FakeClock clock;
late FakeUnitRepository units;
late FakeConnectivityService connectivity;
late FakeTranslateLlm llm;
late FakeDictionaryService dictionary;
late FakeUserDictionaryLookup userDicts;
late FakeTtsService tts;
late TranslationCache cache;

void setUpWordPopupHarness() {
  clock = FakeClock(DateTime.utc(2026, 4, 1, 12));
  units = FakeUnitRepository(clock: clock);
  connectivity = FakeConnectivityService();
  dictionary = FakeDictionaryService();
  userDicts = FakeUserDictionaryLookup();
  tts = FakeTtsService();
  cache = TranslationCache();
  llm = FakeTranslateLlm(['unused']);
}

Future<void> tearDownWordPopupHarness() async {
  await connectivity.dispose();
  await tts.dispose();
}

Future<void> pumpPopup(
  WidgetTester tester, {
  required String surface,
  required String wordKey,
  required String sentence,
  Unit? initialUnit,
  SettingsRepository? settings,
  bool settle = true,
  double textScale = 1,
  double? height,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        unitRepositoryProvider.overrideWithValue(units),
        clockProvider.overrideWithValue(clock),
        connectivityServiceProvider.overrideWithValue(connectivity),
        dictionaryServiceProvider.overrideWithValue(dictionary),
        userDictionaryLookupProvider.overrideWithValue(userDicts),
        llmClientProvider.overrideWithValue(llm),
        ttsServiceProvider.overrideWithValue(tts),
        translationCacheProvider.overrideWithValue(cache),
        settingsRepositoryProvider.overrideWithValue(
          settings ?? MemorySettingsRepository(MemorySecureKeyStore()),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) {
              final Widget popup = WordPopup(
                surface: surface,
                wordKey: wordKey,
                sentence: sentence,
                initialUnit: initialUnit,
              );
              return MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: height == null
                    ? popup
                    : SizedBox(height: height, child: popup),
              );
            },
          ),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}
