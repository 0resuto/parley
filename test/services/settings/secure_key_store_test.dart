import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:parley/services/settings/secure_key_store.dart';

class _MockSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  group('FlutterSecureKeyStore', () {
    late _MockSecureStorage storage;
    late FlutterSecureKeyStore keyStore;

    setUp(() {
      storage = _MockSecureStorage();
      keyStore = FlutterSecureKeyStore(storage);
    });

    test('reads the API key from secure storage', () async {
      when(
        () => storage.read(key: 'api_key'),
      ).thenAnswer((_) async => 'secret');

      expect(await keyStore.readApiKey(), 'secret');
      verify(() => storage.read(key: 'api_key')).called(1);
    });

    test('writes the API key under api_key', () async {
      when(
        () => storage.write(key: 'api_key', value: 'secret'),
      ).thenAnswer((_) async {});

      await keyStore.writeApiKey('secret');

      verify(() => storage.write(key: 'api_key', value: 'secret')).called(1);
    });

    test('deletes the API key from secure storage', () async {
      when(() => storage.delete(key: 'api_key')).thenAnswer((_) async {});

      await keyStore.deleteApiKey();

      verify(() => storage.delete(key: 'api_key')).called(1);
    });
  });

  group('MemorySecureKeyStore', () {
    test('reads, writes and deletes the API key', () async {
      final MemorySecureKeyStore keyStore = MemorySecureKeyStore('initial');

      expect(await keyStore.readApiKey(), 'initial');

      await keyStore.writeApiKey('updated');
      expect(await keyStore.readApiKey(), 'updated');

      await keyStore.deleteApiKey();
      expect(await keyStore.readApiKey(), isNull);
    });
  });
}
