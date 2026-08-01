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

    test('libre baja en teléfono de 8 GB -> low', () {
      expect(ramTierFor(availMb: 2500, totalMb: 8192), RamTier.low);
    });

    test('teléfono de 4 GB con margen libre -> low', () {
      expect(ramTierFor(availMb: 2200, totalMb: 4096), RamTier.low);
    });

    test('límite del perfil low -> low', () {
      expect(ramTierFor(availMb: 2000, totalMb: 4096), RamTier.low);
    });

    test('memoria saturada -> saturated', () {
      expect(ramTierFor(availMb: 1300, totalMb: 4096), RamTier.saturated);
      expect(ramTierFor(availMb: 2400, totalMb: 3072), RamTier.saturated);
    });
  });

  group('profileForTier', () {
    test('standard: 512 tokens, GPU permitida, prompt completo', () {
      final profile = profileForTier(RamTier.standard);
      expect(profile.maxTokens, 512);
      expect(profile.forceCpu, isFalse);
      expect(profile.compactPrompt, isFalse);
      expect(profile.minAvailRamMb, 3000);
      expect(profile.minTotalRamMb, 6144);
    });

    test('low: 256 tokens, solo CPU, prompt compacto', () {
      final profile = profileForTier(RamTier.low);
      expect(profile.maxTokens, 256);
      expect(profile.forceCpu, isTrue);
      expect(profile.compactPrompt, isTrue);
      expect(profile.minAvailRamMb, 2000);
      expect(profile.minTotalRamMb, 4096);
    });

    test('saturated nunca se carga: ramProfileForDevice lanza StateError', () {
      expect(ramTierFor(availMb: 1500, totalMb: 3072), RamTier.saturated);
    });
  });
}
