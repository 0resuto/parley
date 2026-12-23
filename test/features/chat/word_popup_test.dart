import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/models/unit.dart';
import 'package:parley/features/chat/word_popup.dart';
import 'package:parley/services/llm/llm_client.dart';
import 'package:parley/services/settings/secure_key_store.dart';
import 'package:parley/services/settings/settings_repository.dart';
import 'package:parley/services/translation/translation.dart';

import '../../helpers/fake_dictionary_service.dart';
import 'word_popup_harness.dart';

void main() {
  setUp(setUpWordPopupHarness);
  tearDown(tearDownWordPopupHarness);

  group('WordPopup 6.6', () {
    testWidgets('content scrolls in a short sheet at 2x text', (
      WidgetTester tester,
    ) async {
      dictionary = FakeDictionaryService({'cow': 'корова'});
      connectivity.setOnline(false);

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
        textScale: 2,
        height: 300,
      );

      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dictionary word shows the bundle meaning offline', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm(['{"lemma":"x","translation":"y","pos":"noun"}']);
      connectivity.setOnline(false);
      dictionary = FakeDictionaryService({'cow': 'корова'});
      final Unit created = await units.add(text: 'cow');

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
        initialUnit: created,
      );

      expect(find.byKey(const Key('wordPopupTitle')), findsOneWidget);
      expect(find.text('cow'), findsWidgets);
      expect(find.text('корова'), findsOneWidget);
      expect(find.byKey(const Key('wordPopupInDictionary')), findsOneWidget);
      expect(find.byKey(const Key('wordPopupAddButton')), findsNothing);
      expect(dictionary.lookups, greaterThanOrEqualTo(1));
      expect(llm.calls, isEmpty);
    });

    testWidgets('shows the transcription and examples from the dictionary', (
      WidgetTester tester,
    ) async {
      connectivity.setOnline(false);
      userDicts = FakeUserDictionaryLookup.withDetails(
        entries: {'cow': 'корова'},
        transcriptions: {'cow': 'kaʊ'},
        examples: {
          'cow': ['a cow in the field'],
        },
      );

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
      );

      expect(find.text('корова'), findsOneWidget);
      expect(find.byKey(const Key('wordPopupTranscription')), findsOneWidget);
      expect(find.text('kaʊ'), findsOneWidget);
      expect(find.text('a cow in the field'), findsOneWidget);
    });

    testWidgets('a user dictionary meaning wins over the bundle', (
      WidgetTester tester,
    ) async {
      connectivity.setOnline(false);
      dictionary = FakeDictionaryService({'cow': 'корова'});
      userDicts = FakeUserDictionaryLookup({'cow': 'бык'});

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
      );

      expect(find.text('бык'), findsOneWidget);
      expect(find.text('корова'), findsNothing);
      expect(dictionary.lookups, 0);
      expect(llm.calls, isEmpty);
    });

    testWidgets('the translate request uses the meaning language', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"heifer","translation":"Färse","pos":"noun"}',
      ]);

      await pumpPopup(
        tester,
        surface: 'heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
        settings: MemorySettingsRepository(
          MemorySecureKeyStore(),
          meaningLanguage: 'de',
        ),
      );

      expect(find.text('Färse'), findsOneWidget);
      expect(llm.calls.single.first.content, contains('English-German'));
    });

    testWidgets('unknown word fetches and caches', (WidgetTester tester) async {
      llm = FakeTranslateLlm([
        '{"lemma":"heifer","translation":"телка","pos":"noun"}',
      ]);

      await pumpPopup(
        tester,
        surface: 'heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
      );

      expect(find.text('телка'), findsOneWidget);
      expect(llm.calls, hasLength(1));
      // Translate request uses the verbatim system prompt and the sentence.
      final List<LlmMessage> first = llm.calls.single;
      expect(first, hasLength(2));
      expect(first[0].role, LlmRole.system);
      expect(first[0].content, translateSystemPrompt('ru'));
      expect(first[1].content, contains('Word: heifer'));
      expect(first[1].content, contains('I saw a heifer.'));
      expect(
        cache.get('heifer', 'I saw a heifer.', 'ru')?.translation,
        'телка',
      );
      // No contextual field in the reply: it falls back to the dictionary one.
      expect(
        cache.get('heifer', 'I saw a heifer.', 'ru')?.translationInContext,
        'телка',
      );

      // Second open (fresh state) with the same cache does not call the
      // LLM again.
      await tester.pumpWidget(const SizedBox());
      await pumpPopup(
        tester,
        surface: 'heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
      );
      expect(find.text('телка'), findsOneWidget);
      expect(llm.calls, hasLength(1));
    });

    testWidgets('the same word in another sentence is fetched again', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"bank","translation":"банк","translation_in_context":"берег","pos":"noun"}',
        '{"lemma":"bank","translation":"банк","translation_in_context":"банкомат","pos":"noun"}',
      ]);

      await pumpPopup(
        tester,
        surface: 'bank',
        wordKey: 'bank',
        sentence: 'We sat on the river bank.',
      );

      expect(find.text('In this sentence: берег'), findsOneWidget);
      expect(llm.calls, hasLength(1));

      await tester.pumpWidget(const SizedBox());
      await pumpPopup(
        tester,
        surface: 'bank',
        wordKey: 'bank',
        sentence: 'I need cash from the bank.',
      );

      expect(llm.calls, hasLength(2));
      expect(
        llm.calls.last.last.content,
        contains('I need cash from the bank.'),
      );
      expect(find.text('In this sentence: банкомат'), findsOneWidget);
      expect(find.text('In this sentence: берег'), findsNothing);
    });

    testWidgets('dictionary meaning first, in-sentence meaning second', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"bank","translation":"банк","translation_in_context":"берег","pos":"noun"}',
      ]);

      await pumpPopup(
        tester,
        surface: 'bank',
        wordKey: 'bank',
        sentence: 'We sat on the river bank.',
      );

      expect(find.text('банк'), findsOneWidget);
      expect(find.text('In this sentence: берег'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('wordPopupTranslation'))).dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const Key('wordPopupTranslationContext')))
              .dy,
        ),
      );
    });

    testWidgets('hides the in-sentence line when the meanings match', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"cow","translation":"корова","translation_in_context":"корова","pos":"noun"}',
      ]);

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
      );

      expect(find.text('корова'), findsOneWidget);
      expect(
        find.byKey(const Key('wordPopupTranslationContext')),
        findsNothing,
      );
    });

    testWidgets('bundle word shows offline without the LLM', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm(['{"lemma":"x","translation":"y","pos":"noun"}']);
      connectivity.setOnline(false);
      dictionary = FakeDictionaryService({'heifer': 'тёлка'});

      await pumpPopup(
        tester,
        surface: 'heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
      );

      expect(find.text('тёлка'), findsOneWidget);
      expect(find.text(wordPopupOfflineMessage), findsNothing);
      expect(find.byKey(const Key('wordPopupAiWarning')), findsNothing);
      expect(llm.calls, isEmpty);
      expect(dictionary.lookups, 1);
    });

    testWidgets('bundle word online adds the in-sentence line', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"bank","translation":"банк","translation_in_context":"берег","pos":"noun"}',
      ]);
      dictionary = FakeDictionaryService({'bank': 'банк, склад'});

      await pumpPopup(
        tester,
        surface: 'bank',
        wordKey: 'bank',
        sentence: 'We sat on the river bank.',
      );

      expect(find.text('банк, склад'), findsOneWidget);
      expect(find.text('In this sentence: берег'), findsOneWidget);
      expect(find.byKey(const Key('wordPopupAiWarning')), findsNothing);
      expect(llm.calls, hasLength(1));
    });

    testWidgets('bundle meaning shows before the AI context arrives', (
      WidgetTester tester,
    ) async {
      final Completer<void> gate = Completer<void>();
      llm = FakeTranslateLlm([
        '{"lemma":"bank","translation":"банк","translation_in_context":"берег","pos":"noun"}',
      ], gate: gate);
      dictionary = FakeDictionaryService({'bank': 'банк, склад'});

      await pumpPopup(
        tester,
        surface: 'bank',
        wordKey: 'bank',
        sentence: 'We sat on the river bank.',
      );

      expect(find.text('банк, склад'), findsOneWidget);
      expect(
        find.byKey(const Key('wordPopupTranslationContext')),
        findsNothing,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(llm.calls, hasLength(1));

      gate.complete();
      await tester.pumpAndSettle();

      expect(find.text('In this sentence: берег'), findsOneWidget);
    });

    testWidgets('context translation off skips the AI call for bundle words', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"bank","translation":"банк","translation_in_context":"берег","pos":"noun"}',
      ]);
      dictionary = FakeDictionaryService({'bank': 'банк, склад'});

      await pumpPopup(
        tester,
        surface: 'bank',
        wordKey: 'bank',
        sentence: 'We sat on the river bank.',
        settings: MemorySettingsRepository(
          MemorySecureKeyStore(),
          contextTranslation: false,
        ),
      );

      expect(find.text('банк, склад'), findsOneWidget);
      expect(
        find.byKey(const Key('wordPopupTranslationContext')),
        findsNothing,
      );
      expect(llm.calls, isEmpty);
    });

    testWidgets('context translation off hides the AI contextual line', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"heifer","translation":"тёлка","translation_in_context":"тёлочка","pos":"noun"}',
      ]);
      dictionary = FakeDictionaryService();

      await pumpPopup(
        tester,
        surface: 'heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
        settings: MemorySettingsRepository(
          MemorySecureKeyStore(),
          contextTranslation: false,
        ),
      );

      expect(find.text('тёлка'), findsOneWidget);
      expect(
        find.byKey(const Key('wordPopupTranslationContext')),
        findsNothing,
      );
      expect(llm.calls, hasLength(1));
    });

    testWidgets('missing word is marked AI-generated and explains on tap', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"heifer","translation":"тёлка","pos":"noun"}',
      ]);
      dictionary = FakeDictionaryService();

      await pumpPopup(
        tester,
        surface: 'heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
      );

      expect(find.text('тёлка'), findsOneWidget);
      expect(find.byKey(const Key('wordPopupAiWarning')), findsOneWidget);

      await tester.tap(find.byKey(const Key('wordPopupAiWarning')));
      await tester.pumpAndSettle();

      expect(find.text('AI-generated translation'), findsOneWidget);
      expect(
        find.textContaining('not in the bundled dictionary'),
        findsOneWidget,
      );
    });
  });
}
