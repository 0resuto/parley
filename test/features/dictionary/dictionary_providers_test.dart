import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/db/database.dart';
import 'package:parley/data/repositories/user_dictionary_repository.dart';
import 'package:parley/features/dictionary/dictionary_providers.dart';
import 'package:parley/services/dictionary/dictionary_importer.dart';
import 'package:parley/services/dictionary/dictionary_service.dart';
import 'package:parley/services/dictionary/import/import_runner.dart';
import 'package:parley/services/dictionary/user_dictionary_lookup.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
  });

  tearDown(() async {
    container.dispose();
    await pumpEventQueue();
    await db.close();
  });

  test(
    'default lookup providers use the repository and empty fallbacks',
    () async {
      final UserDictionaryLookup lookup = container.read(
        userDictionaryLookupProvider,
      );
      expect(lookup, isA<UserDictionaryRepository>());
      expect(await lookup.lookup('cow', targetLang: 'ru'), isNull);

      expect(
        container.read(dictionaryServiceProvider),
        isA<EmptyDictionaryService>(),
      );
      expect(
        container.read(dictionaryImportRunnerProvider),
        isA<IsolateImportRunner>(),
      );
      expect(
        container.read(dictionaryImporterProvider),
        isA<FileDictionaryImporter>(),
      );
    },
  );
}
