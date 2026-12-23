import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/db/database.dart';
import 'package:parley/data/repositories/unit_repository.dart';
import 'package:parley/features/dictionary/dictionary_providers.dart';
import 'package:parley/features/settings/settings_providers.dart';
import 'package:parley/services/documents/document_store.dart';
import 'package:parley/services/export/csv_importer.dart';
import 'package:parley/services/export/export_service.dart';
import 'package:parley/services/export/file_picker_service.dart';
import 'package:parley/services/export/share_service.dart';
import 'package:parley/services/llm/llm_client.dart';
import 'package:parley/services/llm/model_catalog.dart';
import 'package:parley/services/settings/secure_key_store.dart';
import 'package:parley/services/settings/settings_repository.dart';
import 'package:parley/services/settings/stt_settings.dart';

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
    await db.close();
  });

  test('document store and secure key store default to memory', () async {
    final DocumentStore documents = container.read(documentStoreProvider);
    expect(documents, isA<MemoryDocumentStore>());
    await documents.write(DocumentKind.rules, 'rules');
    expect(await documents.read(DocumentKind.rules), 'rules');

    final SecureKeyStore keys = container.read(secureKeyStoreProvider);
    expect(keys, isA<MemorySecureKeyStore>());
    expect(await keys.readApiKey(), isNull);
    await keys.writeApiKey('secret');
    expect(await keys.readApiKey(), 'secret');
    await keys.deleteApiKey();
    expect(await keys.readApiKey(), isNull);
  });

  test('settings repository uses the shared memory key store', () async {
    final SettingsRepository settings = container.read(
      settingsRepositoryProvider,
    );
    expect(settings, isA<MemorySettingsRepository>());
    expect(await settings.isLlmConfigured(), isFalse);

    await container.read(secureKeyStoreProvider).writeApiKey('secret');
    expect(await settings.isLlmConfigured(), isFalse);

    await settings.setModel('test-model');
    expect(await settings.isLlmConfigured(), isTrue);
  });

  test('stt settings, llm client and model catalog are wired', () {
    expect(container.read(sttSettingsProvider), isA<MemorySttSettings>());
    expect(container.read(llmClientProvider), isA<DioLlmClient>());
    expect(container.read(modelCatalogProvider), isA<ModelCatalog>());
  });

  test('export and CSV import services are constructed', () {
    expect(container.read(exportServiceProvider), isA<ExportService>());
    expect(container.read(csvImporterProvider), isA<CsvImporter>());
  });

  test('share and file picker services use the system implementations', () {
    expect(container.read(shareServiceProvider), isA<TempFileShareService>());
    expect(
      container.read(filePickerServiceProvider),
      isA<SystemFilePickerService>(),
    );
  });

  test('default repositories are constructed from the app database', () {
    expect(container.read(unitRepositoryProvider), isA<UnitRepository>());
  });
}
