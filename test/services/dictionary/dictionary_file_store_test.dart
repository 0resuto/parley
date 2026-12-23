import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/services/dictionary/dictionary_file_store.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel(
    'plugins.flutter.io/path_provider',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late String documentsPath;

  setUp(() {
    documentsPath = p.join('C:', 'fake', 'documents');
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        return documentsPath;
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('root is <documents>/parley/dictionaries', () async {
    final Directory root = await AppDocumentsDictionaryFileStore().root();

    expect(root.path, p.join(documentsPath, 'parley', 'dictionaries'));
  });
}
