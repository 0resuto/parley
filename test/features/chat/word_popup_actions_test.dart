import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/models/unit.dart';
import 'package:parley/features/chat/word_popup.dart';

import '../../helpers/fake_dictionary_service.dart';
import 'word_popup_harness.dart';

void main() {
  setUp(setUpWordPopupHarness);
  tearDown(tearDownWordPopupHarness);

  group('WordPopup 6.6', () {
    testWidgets('Add saves the word spelling and forms, not a meaning', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"bank","translation":"банк","translation_in_context":"берег","pos":"noun"}',
      ]);

      await pumpPopup(
        tester,
        surface: 'banks',
        wordKey: 'banks',
        sentence: 'We sat on the river banks.',
      );

      await tester.tap(find.byKey(const Key('wordPopupAddButton')));
      await tester.pumpAndSettle();

      final Unit? created = await units.findByKey('banks');
      expect(created, isNotNull);
      expect(created!.text, 'bank');
      expect(created.forms, contains('banks'));
    });

    testWidgets('Add saves the bundle translation offline', (
      WidgetTester tester,
    ) async {
      connectivity.setOnline(false);
      dictionary = FakeDictionaryService({'banks': 'банки'});

      await pumpPopup(
        tester,
        surface: 'banks',
        wordKey: 'banks',
        sentence: 'We sat on the river banks.',
      );

      expect(find.text('банки'), findsOneWidget);
      await tester.tap(find.byKey(const Key('wordPopupAddButton')));
      await tester.pumpAndSettle();

      final Unit? created = await units.findByKey('banks');
      expect(created, isNotNull);
      expect(created!.text, 'banks');
      expect(llm.calls, isEmpty);
    });

    testWidgets('Add saves the bundle spelling, not the tapped capital', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"Nice","translation":"милый","translation_in_context":"милая","pos":"adj"}',
      ]);
      dictionary = FakeDictionaryService({
        'nice': 'милый, приятный, симпатичный',
      });

      await pumpPopup(
        tester,
        surface: 'Nice',
        wordKey: 'nice',
        sentence: 'Nice to meet you.',
      );

      expect(find.text('милый, приятный, симпатичный'), findsOneWidget);

      await tester.tap(find.byKey(const Key('wordPopupAddButton')));
      await tester.pumpAndSettle();

      final Unit? created = await units.findByKey('nice');
      expect(created, isNotNull);
      expect(created!.text, 'nice');
    });

    testWidgets('offline shows message and Add still works', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm(['{"lemma":"x","translation":"y","pos":"noun"}']);
      connectivity.setOnline(false);

      await pumpPopup(
        tester,
        surface: 'heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
      );

      expect(find.text(wordPopupOfflineMessage), findsOneWidget);
      expect(llm.calls, isEmpty);
      expect(find.byKey(const Key('wordPopupAddButton')), findsOneWidget);

      await tester.tap(find.byKey(const Key('wordPopupAddButton')));
      await tester.pumpAndSettle();

      final Unit? created = await units.findByKey('heifer');
      expect(created, isNotNull);
      expect(find.byKey(const Key('wordPopupInDictionary')), findsOneWidget);
    });

    testWidgets('Add waits for the dictionary lookup before saving', (
      WidgetTester tester,
    ) async {
      dictionary = FakeDictionaryService({'cows': 'коровы'});
      dictionary.gate = Completer<void>();

      await pumpPopup(
        tester,
        surface: 'COWS',
        wordKey: 'cows',
        sentence: 'I love COWS a lot.',
        settle: false,
      );

      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('wordPopupAddButton')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const Key('wordPopupMarkKnownButton')),
            )
            .onPressed,
        isNull,
      );

      dictionary.gate!.complete();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('wordPopupAddButton')));
      await tester.pumpAndSettle();

      final Unit? created = await units.findByKey('cows');
      expect(created, isNotNull);
      expect(created!.text, 'cows');
      expect(find.byKey(const Key('wordPopupInDictionary')), findsOneWidget);
    });

    testWidgets('Mark as known works on an existing unit while loading', (
      WidgetTester tester,
    ) async {
      final Unit created = await units.add(text: 'cow');
      dictionary = FakeDictionaryService({'cow': 'корова'});
      dictionary.gate = Completer<void>();

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
        initialUnit: created,
        settle: false,
      );

      final Finder button = find.byKey(const Key('wordPopupMarkKnownButton'));
      expect(tester.widget<TextButton>(button).onPressed, isNotNull);

      await tester.tap(button);
      await tester.pump();
      await tester.pump();

      final Unit? updated = await units.findByKey('cow');
      expect(statusOf(updated!), UnitStatus.known);

      dictionary.gate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('Add creates the unit with the right forms', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        '{"lemma":"cow","translation":"корова","pos":"noun"}',
      ]);

      await pumpPopup(
        tester,
        surface: 'COWS',
        wordKey: 'cows',
        sentence: 'I love COWS a lot.',
      );

      expect(find.text('корова'), findsOneWidget);

      await tester.tap(find.byKey(const Key('wordPopupAddButton')));
      await tester.pumpAndSettle();

      final Unit? byForm = await units.findByKey('cows');
      expect(byForm, isNotNull);
      expect(byForm!.text, 'cow');
      expect(byForm.forms, contains('cows'));
      final Unit? byLemma = await units.findByKey('cow');
      expect(byLemma, isNotNull);
      expect(byLemma!.id, byForm.id);
      expect(find.byKey(const Key('wordPopupInDictionary')), findsOneWidget);
    });

    testWidgets('Mark as known creates the unit straight into Known', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm(['unused']);
      connectivity.setOnline(false);
      dictionary = FakeDictionaryService({'heifer': 'тёлка'});

      await pumpPopup(
        tester,
        surface: 'Heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
      );

      await tester.tap(find.byKey(const Key('wordPopupMarkKnownButton')));
      await tester.pumpAndSettle();

      final Unit? created = await units.findByKey('heifer');
      expect(created, isNotNull);
      expect(created!.text, 'heifer');
      expect(statusOf(created), UnitStatus.known);
      expect(find.byKey(const Key('wordPopupInDictionary')), findsOneWidget);
      expect(find.text('Known'), findsOneWidget);
      expect(llm.calls, isEmpty);
    });

    testWidgets('Mark as known flips an existing unit', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm(['unused']);
      connectivity.setOnline(false);
      final Unit created = await units.add(text: 'cow');

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
        initialUnit: created,
      );

      expect(find.text('Mark as known'), findsOneWidget);

      await tester.tap(find.byKey(const Key('wordPopupMarkKnownButton')));
      await tester.pumpAndSettle();

      final Unit? updated = await units.findByKey('cow');
      expect(updated, isNotNull);
      expect(statusOf(updated!), UnitStatus.known);
      expect(find.text('Known'), findsOneWidget);
      expect(find.text('Mark as known'), findsNothing);
    });

    testWidgets('a Known word shows the disabled Known button', (
      WidgetTester tester,
    ) async {
      connectivity.setOnline(false);
      final Unit created = await units.add(text: 'cow');
      final Unit? known = await units.setKnown(created.id, true);

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
        initialUnit: known,
      );

      final Finder button = find.byKey(const Key('wordPopupMarkKnownButton'));
      expect(button, findsOneWidget);
      expect(tester.widget<TextButton>(button).onPressed, isNull);
      expect(find.text('Known'), findsOneWidget);
    });

    testWidgets('Speak calls TtsService with the tapped word', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm(['{"lemma":"x","translation":"y","pos":"noun"}']);
      connectivity.setOnline(false);
      final Unit created = await units.add(text: 'cow');

      await pumpPopup(
        tester,
        surface: 'cow',
        wordKey: 'cow',
        sentence: 'I see a cow.',
        initialUnit: created,
      );

      await tester.tap(find.byKey(const Key('wordPopupSpeakButton')));
      await tester.pumpAndSettle();

      expect(tts.spokenTexts, ['cow']);
    });
  });
}
