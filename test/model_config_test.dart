import 'package:flutter_test/flutter_test.dart';

import 'package:prueba1/models/model_config.dart';

void main() {
  group('modelForRam', () {
    test('RAM suficiente -> Gemma 4 E2B', () {
      expect(modelForRam(availMb: 3200, totalMb: 8192), kModelE2B);
    });

    test('RAM libre en el límite exacto -> E2B', () {
      expect(modelForRam(availMb: 3000, totalMb: 6144), kModelE2B);
    });

    test('RAM física insuficiente (4 GB) -> Qwen3', () {
      expect(modelForRam(availMb: 4200, totalMb: 4096), kModelQwen3);
    });

    test('RAM libre insuficiente -> Qwen3', () {
      expect(modelForRam(availMb: 2400, totalMb: 8192), kModelQwen3);
    });

    test('gama baja con apps abiertas -> Qwen3', () {
      expect(modelForRam(availMb: 1300, totalMb: 4096), kModelQwen3);
    });
  });

  group('modelById', () {
    test('id qwen3_06b -> Qwen3', () {
      expect(modelById('qwen3_06b'), kModelQwen3);
    });

    test('id gemma4_e2b -> E2B', () {
      expect(modelById('gemma4_e2b'), kModelE2B);
    });

    test('id desconocido o null -> E2B (default)', () {
      expect(modelById(null), kModelE2B);
      expect(modelById('otro_modelo'), kModelE2B);
    });
  });
}
