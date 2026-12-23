import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/core/failures.dart';
import 'package:parley/data/models/user_dictionary.dart';
import 'package:parley/features/dictionary/dictionary_providers.dart';
import 'package:parley/features/dictionary/word_meaning.dart';
import 'package:parley/services/dictionary/dictionary_service.dart';

import 'word_popup_harness.dart';

/// Rebuilds [WordMeaning] with the listenable's value, so a textKey change
/// updates the existing state (didUpdateWidget) instead of remounting it.
class _WordMeaningHost extends StatelessWidget {
  const _WordMeaningHost(this.textKey);

  final ValueListenable<String> textKey;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: textKey,
      builder: (BuildContext context, String value, Widget? child) {
        return WordMeaning(textKey: value);
      },
    );
  }
}

void main() {
  setUp(setUpWordPopupHarness);
  tearDown(tearDownWordPopupHarness);

  group('WordPopup 6.6', () {
    testWidgets('wordPopupRetryButton refetches a failed translation', (
      WidgetTester tester,
    ) async {
      llm = FakeTranslateLlm([
        const ServerFailure(),
        '{"lemma":"heifer","translation":"тёлка","pos":"noun"}',
      ]);

      await pumpPopup(
        tester,
        surface: 'heifer',
        wordKey: 'heifer',
        sentence: 'I saw a heifer.',
      );

      expect(find.text(const ServerFailure().userMessage), findsOneWidget);
      expect(find.byKey(const Key('wordPopupRetryButton')), findsOneWidget);
      expect(llm.calls, hasLength(1));

      await tester.tap(find.byKey(const Key('wordPopupRetryButton')));
      await tester.pumpAndSettle();

      // The retry refetches and shows the successful translation (T-19).
      expect(find.text('тёлка'), findsOneWidget);
      expect(find.text(const ServerFailure().userMessage), findsNothing);
      expect(find.byKey(const Key('wordPopupRetryButton')), findsNothing);
      expect(llm.calls, hasLength(2));
    });

    testWidgets('WordMeaning refetches on word and dictionary changes', (
      WidgetTester tester,
    ) async {
      final List<String> lookups = [];
      String? nextTranslation;
      final ScriptedMeaningResolver resolver = ScriptedMeaningResolver((
        String textKey,
      ) async {
        lookups.add(textKey);
        return DictionaryEntry(
          textKey: textKey,
          translation:
              nextTranslation ?? (textKey == 'cow' ? 'корова' : 'молоко'),
        );
      });
      final ValueNotifier<String> textKey = ValueNotifier<String>('cow');
      final StreamController<List<UserDictionary>> dictionaries =
          StreamController<List<UserDictionary>>.broadcast();
      addTearDown(() async {
        await dictionaries.close();
        textKey.dispose();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            meaningResolverProvider.overrideWithValue(resolver),
            userDictionariesProvider.overrideWith((ref) => dictionaries.stream),
          ],
          child: MaterialApp(home: Scaffold(body: _WordMeaningHost(textKey))),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('корова'), findsOneWidget);
      expect(lookups, ['cow']);

      // A different word in the same widget state refetches, never
      // keeping the old meaning (T-19).
      textKey.value = 'milk';
      await tester.pumpAndSettle();

      expect(find.text('молоко'), findsOneWidget);
      expect(find.text('корова'), findsNothing);
      expect(lookups, ['cow', 'milk']);

      // Import/enable/remove/reorder: the shown meaning follows the
      // active sources (T-19).
      nextTranslation = 'другое';
      dictionaries.add(<UserDictionary>[
        UserDictionary(
          id: 1,
          name: 'Test',
          format: 'stardict',
          path: '/tmp/dict',
          targetLang: 'ru',
          enabled: true,
          position: 0,
          wordCount: 1,
          importedAt: DateTime.utc(2026, 1, 10),
        ),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('другое'), findsOneWidget);
      expect(lookups, ['cow', 'milk', 'milk']);
    });
  });
}
