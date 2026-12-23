import 'package:flutter_test/flutter_test.dart';
import 'package:hannah/main.dart';

void main() {
  group('HANNAH application', () {
    test('application widget can be constructed', () {
      const app = HannahApp();

      expect(app, isA<HannahApp>());
    });

    test('provider configuration preserves its settings', () {
      final provider = ProviderConfig(
        id: 'test-provider',
        name: 'Test connection',
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'test-key',
        model: 'test-model',
        kind: ApiKind.openai,
      );

      final restored = ProviderConfig.fromJson(
        provider.toJson(),
      );

      expect(restored.id, 'test-provider');
      expect(restored.name, 'Test connection');
      expect(restored.baseUrl, 'https://api.example.com/v1');
      expect(restored.apiKey, 'test-key');
      expect(restored.model, 'test-model');
      expect(restored.kind, ApiKind.openai);
    });

    test('provider labels are available', () {
      expect(
        ApiKind.openai.label,
        'OpenAI-compatible',
      );

      expect(
        ApiKind.anthropic.label,
        'Anthropic Messages',
      );

      expect(
        ApiKind.gemini.label,
        'Google Gemini',
      );

      expect(
        ApiKind.custom.label,
        'Custom OpenAI-compatible',
      );
    });
  });
}
