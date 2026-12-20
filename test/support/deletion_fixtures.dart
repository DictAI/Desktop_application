import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> flush(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(Duration.zero);
  }
}

class MemorySecrets implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class EmptyPreferences implements LegacyPreferences {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
}
