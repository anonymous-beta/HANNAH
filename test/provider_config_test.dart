
import 'package:flutter_test/flutter_test.dart';
import 'package:hannah/main.dart';

void main() {
  group('HANNAH provider configuration', () {

    test('creates a provider configuration', () {
      final provider = ProviderConfig(
        name: 'My AI',
        baseUrl: 'https://example.com/v1',
        apiKey: 'test-key',
        model: 'example-model',
        kind: ApiKind.openai,
      );

      expect(provider.name, 'My AI');
      expect(provider.model, 'example-model');
      expect(provider.kind, ApiKind.openai);
      expect(provider.id.isNotEmpty, true);
    });

    test('serializes and restores provider configuration', () {
      final original = ProviderConfig(
        name: 'Test AI',
        baseUrl: 'https://example.com/v1',
        apiKey: 'test-key',
        model: 'test-model',
        kind: ApiKind.custom,
      );

      final restored = ProviderConfig.fromJson(
        original.toJson(),
      );

      expect(restored.id, original.id);
      expect(restored.name, original.name);
      expect(restored.baseUrl, original.baseUrl);
      expect(restored.apiKey, original.apiKey);
      expect(restored.model, original.model);
      expect(restored.kind, original.kind);
    });

    test('restores unknown provider formats safely', () {
      final provider = ProviderConfig.fromJson({
        'id': 'test-id',
        'name': 'Unknown',
        'kind': 'unsupported-provider',
      });

      expect(provider.kind, ApiKind.openai);
    });

  });
}
