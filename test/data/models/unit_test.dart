import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/models/unit.dart';
import 'package:parley/services/srs/srs_service.dart';

Unit _unit({
  bool known = false,
  CardPhase phase = CardPhase.isNew,
  double? stability,
}) {
  final DateTime now = DateTime.utc(2026, 1, 1, 12);
  return Unit(
    id: 1,
    text: 'Cow',
    textKey: 'cow',
    forms: const [],
    description: null,
    knownManual: known,
    phase: phase,
    due: now,
    stability: stability,
    fsrsJson: '{}',
    createdAt: now,
    lastReview: null,
  );
}

void main() {
  group('normalizeKey', () {
    test('lowercases, trims and collapses spaces', () {
      expect(normalizeKey('  Cow  '), 'cow');
      expect(normalizeKey('COW'), 'cow');
      expect(normalizeKey('a  b   c'), 'a b c');
      expect(normalizeKey('  a\tb\nc  '), 'a b c');
    });

    test('replaces curly apostrophe', () {
      expect(normalizeKey('don\u2019t'), "don't");
      expect(normalizeKey('DON\u2019T'), "don't");
    });

    test('keeps inner apostrophes and hyphens', () {
      expect(normalizeKey("mother-in-law's"), "mother-in-law's");
    });

    test('blank input stays blank', () {
      expect(normalizeKey('   '), isEmpty);
    });
  });

  group('statusOf', () {
    test('known_manual true is Known regardless of phase', () {
      expect(
        statusOf(_unit(known: true, phase: CardPhase.review, stability: 30)),
        UnitStatus.known,
      );
      expect(
        statusOf(_unit(known: true, phase: CardPhase.isNew)),
        UnitStatus.known,
      );
    });

    test('new phase is New', () {
      expect(statusOf(_unit(phase: CardPhase.isNew)), UnitStatus.newUnit);
    });

    test('learning and relearning phases are Learning', () {
      expect(statusOf(_unit(phase: CardPhase.learning)), UnitStatus.learning);
      expect(statusOf(_unit(phase: CardPhase.relearning)), UnitStatus.learning);
    });

    test('review below 21 days stability is Young', () {
      expect(
        statusOf(_unit(phase: CardPhase.review, stability: 5)),
        UnitStatus.young,
      );
      expect(
        statusOf(_unit(phase: CardPhase.review, stability: 20.9)),
        UnitStatus.young,
      );
    });

    test('review at or above 21 days stability is Mature', () {
      expect(
        statusOf(_unit(phase: CardPhase.review, stability: 21)),
        UnitStatus.mature,
      );
      expect(
        statusOf(_unit(phase: CardPhase.review, stability: 30)),
        UnitStatus.mature,
      );
    });

    test('review with null stability is Young', () {
      expect(statusOf(_unit(phase: CardPhase.review)), UnitStatus.young);
    });
  });

  group('isTargetWord', () {
    test('New, Learning and Young are targets', () {
      expect(isTargetWord(_unit(phase: CardPhase.isNew)), isTrue);
      expect(isTargetWord(_unit(phase: CardPhase.learning)), isTrue);
      expect(
        isTargetWord(_unit(phase: CardPhase.review, stability: 5)),
        isTrue,
      );
    });

    test('Mature and Known are not targets', () {
      expect(
        isTargetWord(_unit(phase: CardPhase.review, stability: 30)),
        isFalse,
      );
      expect(isTargetWord(_unit(known: true)), isFalse);
    });
  });

  group('forms codec', () {
    test('round trip', () {
      expect(decodeForms(encodeForms(['cows', 'cow'])), ['cows', 'cow']);
      expect(decodeForms('[]'), isEmpty);
    });

    test('invalid input gives empty list', () {
      expect(decodeForms(''), isEmpty);
      expect(decodeForms('not json'), isEmpty);
      expect(decodeForms('{}'), isEmpty);
    });
  });

  group('Unit value behavior', () {
    test('toString reports the derived status', () {
      expect(
        _unit(phase: CardPhase.learning).toString(),
        'Unit(id: 1, text: Cow, status: UnitStatus.learning)',
      );
    });

    test('copyWith replaces only the provided fields', () {
      final DateTime due = DateTime.utc(2026, 1, 1, 12);
      final Unit unit = Unit(
        id: 1,
        text: 'Cow',
        textKey: 'cow',
        forms: const ['cows', 'cow'],
        description: 'an animal',
        knownManual: false,
        phase: CardPhase.learning,
        due: due,
        stability: 1.5,
        fsrsJson: '{}',
        createdAt: due,
        lastReview: null,
      );

      final Unit same = unit.copyWith();
      expect(identical(unit, same), isFalse);
      expect(same, unit);
      expect(same.hashCode, unit.hashCode);

      final DateTime later = DateTime.utc(2026, 1, 5, 12);
      final Unit changed = unit.copyWith(
        id: 2,
        text: 'Dog',
        textKey: 'dog',
        forms: const ['dogs'],
        description: 'a pet',
        knownManual: true,
        phase: CardPhase.review,
        due: later,
        stability: 30,
        fsrsJson: '{"stability":30}',
        createdAt: later,
        lastReview: later,
      );
      expect(changed.id, 2);
      expect(changed.text, 'Dog');
      expect(changed.textKey, 'dog');
      expect(changed.forms, ['dogs']);
      expect(changed.description, 'a pet');
      expect(changed.knownManual, isTrue);
      expect(changed.phase, CardPhase.review);
      expect(changed.due, later);
      expect(changed.stability, 30);
      expect(changed.fsrsJson, '{"stability":30}');
      expect(changed.createdAt, later);
      expect(changed.lastReview, later);
      expect(changed, isNot(unit));
    });

    test('equality compares every field and the forms list', () {
      final Unit unit = _unit(
        phase: CardPhase.review,
        stability: 5,
      ).copyWith(forms: const ['cows', 'cow']);

      expect(unit == unit, isTrue);
      expect(
        unit ==
            _unit(
              phase: CardPhase.review,
              stability: 5,
            ).copyWith(forms: const ['cows', 'cow']),
        isTrue,
      );
      expect(unit == Object(), isFalse);
      expect(unit == unit.copyWith(id: 2), isFalse);
      expect(unit == unit.copyWith(text: 'Dog'), isFalse);
      expect(unit == unit.copyWith(textKey: 'dog'), isFalse);
      expect(unit == unit.copyWith(forms: const ['cows']), isFalse);
      expect(unit == unit.copyWith(forms: const ['cows', 'cowx']), isFalse);
      expect(unit == unit.copyWith(knownManual: true), isFalse);
      expect(unit == unit.copyWith(phase: CardPhase.isNew), isFalse);
      expect(unit == unit.copyWith(due: DateTime.utc(2026, 1, 2, 12)), isFalse);
      expect(unit == unit.copyWith(stability: 10), isFalse);
      expect(unit == unit.copyWith(fsrsJson: '{"x":1}'), isFalse);
      expect(
        unit == unit.copyWith(createdAt: DateTime.utc(2026, 1, 2, 12)),
        isFalse,
      );
      expect(
        unit == unit.copyWith(lastReview: DateTime.utc(2026, 1, 2, 12)),
        isFalse,
      );
    });
  });
}
