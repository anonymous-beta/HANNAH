import 'package:flutter_test/flutter_test.dart';
import 'package:hannah/core/provider_capabilities.dart';

void main() {
  group('Provider capabilities', () {
    test('recognizes image support', () {
      const capabilities = ProviderCapabilities(
        media: {
          MediaCapability.text,
          MediaCapability.image,
        },
        streaming: true,
      );

      expect(
        capabilities.supports(MediaCapability.image),
        true,
      );

      expect(
        capabilities.supports(MediaCapability.video),
        false,
      );

      expect(capabilities.streaming, true);
    });

    test('serializes and restores capabilities', () {
      const original = ProviderCapabilities(
        media: {
          MediaCapability.text,
          MediaCapability.image,
          MediaCapability.documents,
        },
        streaming: true,
        toolCalling: true,
        jsonMode: true,
      );

      final restored = ProviderCapabilities.fromJson(
        original.toJson(),
      );

      expect(restored.streaming, true);
      expect(restored.toolCalling, true);
      expect(restored.jsonMode, true);

      expect(
        restored.supports(MediaCapability.documents),
        true,
      );
    });
  });
}
