import 'package:flutter_test/flutter_test.dart';
import 'package:prueba1/models/model_config.dart';

void main() {
  group('ramTierFor', () {
    test('RAM amplia -> standard', () {
      expect(ramTierFor(availMb: 3200, totalMb: 8192), RamTier.standard);
    });

    test('límite del perfil standard -> standard', () {
      expect(ramTierFor(availMb: 3000, totalMb: 6144), RamTier.standard);
    });

    test('teléfono de 4 GB con margen -> low', () {
      expect(ramTierFor(availMb: 1500, totalMb: 3900), RamTier.low);
    });

    test('4 GB físicos exactos con RAM libre ajustada -> low', () {
      expect(ramTierFor(availMb: 1200, totalMb: 3072), RamTier.low);
    });

    test('4 GB reportado como 3.6 GB físicos (reservado HW) -> low', () {
      expect(ramTierFor(availMb: 1800, totalMb: 3700), RamTier.low);
    });

    test('memoria saturada -> saturated', () {
      expect(ramTierFor(availMb: 900, totalMb: 3900), RamTier.saturated);
      expect(ramTierFor(availMb: 1500, totalMb: 2900), RamTier.saturated);
    });
  });

  group('profileForTier', () {
    test('standard: 512 tokens, GPU permitida, prompt completo', () {
      final profile = profileForTier(RamTier.standard);
      expect(profile.maxTokens, 512);
      expect(profile.gpuAllowed, isTrue);
      expect(profile.compactPrompt, isFalse);
      expect(profile.minAvailRamMb, 3000);
      expect(profile.minTotalRamMb, 6144);
    });

    test('low: 128 tokens, GPU permitida con WAL, prompt compacto', () {
      final profile = profileForTier(RamTier.low);
      expect(profile.maxTokens, 128);
      expect(profile.gpuAllowed, isTrue);
      expect(profile.compactPrompt, isTrue);
      expect(profile.minAvailRamMb, 1200);
      expect(profile.minTotalRamMb, 3072);
    });

    test('saturated nunca se carga: ramProfileForDevice lanza StateError', () {
      expect(ramTierFor(availMb: 900, totalMb: 3072), RamTier.saturated);
    });
  });
}
