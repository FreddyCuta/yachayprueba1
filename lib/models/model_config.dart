import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException;
import 'package:flutter_gemma/flutter_gemma.dart' show ModelType;

/// Configuración de un modelo de inferencia descargable (formato `.litertlm`).
class ModelConfig {
  const ModelConfig({
    required this.id,
    required this.url,
    required this.fileName,
    required this.displayName,
    required this.sizeLabel,
    required this.modelType,
    required this.cpuMinAvailMb,
    required this.cpuMinTotalMb,
    this.gpuMinAvailMb,
  });

  /// Identificador persistido en SharedPreferences (`active_model_id`).
  final String id;

  /// URL de descarga del archivo `.litertlm`.
  final String url;

  /// Nombre de archivo usado por el repositorio de modelos del plugin.
  final String fileName;

  final String displayName;

  /// Texto de tamaño para la UI (ej. "~2.6 GB").
  final String sizeLabel;

  final ModelType modelType;

  /// RAM libre mínima (MB) para cargar con el backend CPU.
  final int cpuMinAvailMb;

  /// RAM física total mínima (MB) para cargar con el backend CPU.
  final int cpuMinTotalMb;

  /// RAM libre mínima (MB) para cargar con el backend GPU. `null` deshabilita GPU.
  final int? gpuMinAvailMb;
}

/// Gemma 4 E2B (2.6 GB): el modelo principal de la demo.
///
/// Requisitos según benchmarks oficiales de LiteRT-LM (S26 Ultra):
/// CPU ~1733 MB, GPU ~676 MB. Los umbrales dejan margen para la app y el OS.
const ModelConfig kModelE2B = ModelConfig(
  id: 'gemma4_e2b',
  url: 'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/'
      'resolve/main/gemma-4-E2B-it.litertlm',
  fileName: 'gemma-4-E2B-it.litertlm',
  displayName: 'Gemma 4 E2B',
  sizeLabel: '~2.6 GB',
  modelType: ModelType.gemmaIt,
  cpuMinAvailMb: 3000,
  cpuMinTotalMb: 6144,
  gpuMinAvailMb: 1500,
);

/// Qwen3 0.6B (~586 MB): fallback para dispositivos con poca RAM.
///
/// Verificado en HuggingFace: repositorio sin gating (descarga 200 OK sin
/// auth), formato `.litertlm` (mismo motor LiteRT-LM), multilingüe (español).
const ModelConfig kModelQwen3 = ModelConfig(
  id: 'qwen3_06b',
  url: 'https://huggingface.co/litert-community/Qwen3-0.6B/'
      'resolve/main/Qwen3-0.6B.litertlm',
  fileName: 'Qwen3-0.6B.litertlm',
  displayName: 'Qwen3 0.6B',
  sizeLabel: '~586 MB',
  modelType: ModelType.qwen,
  cpuMinAvailMb: 800,
  cpuMinTotalMb: 3072,
  gpuMinAvailMb: null,
);

/// Prefijo de las preferencias del motor de modelos.
const String kPrefsActiveModelId = 'active_model_id';
const String kPrefsGpuAttempted = 'gpu_attempted';
const String kPrefsGpuOk = 'gpu_ok';

/// Decisión pura del modelo según la RAM medida. [availMb] es la RAM libre
/// (MB) y [totalMb] la RAM física total (MB).
ModelConfig modelForRam({required int availMb, required int totalMb}) {
  if (availMb >= kModelE2B.cpuMinAvailMb &&
      totalMb >= kModelE2B.cpuMinTotalMb) {
    return kModelE2B;
  }
  return kModelQwen3;
}

/// Resuelve la configuración por id persistido (desconocidos -> E2B).
ModelConfig modelById(String? id) =>
    id == kModelQwen3.id ? kModelQwen3 : kModelE2B;

const MethodChannel _deviceChannel = MethodChannel('yachay/device');

/// Lee una métrica de RAM del canal nativo con timeout de 3 s.
///
/// Fuera de Android (`MissingPluginException`) se asume RAM suficiente para
/// no bloquear el desarrollo en desktop; si el canal existe pero no responde
/// (timeout/error) se devuelve 0 = fallo seguro (elegir modelo liviano).
Future<int> _ramMetric(String method) async {
  try {
    final result = await _deviceChannel
        .invokeMethod<int>(method)
        .timeout(const Duration(seconds: 3));
    return result ?? 0;
  } on MissingPluginException {
    return 1 << 30;
  } catch (e) {
    debugPrint('[ModelConfig] No se pudo leer $method: $e');
    return 0;
  }
}

/// Elige el modelo a descargar según la RAM del dispositivo.
Future<ModelConfig> selectModelForDevice() async {
  final availMb = await _ramMetric('availableRamMB');
  final totalMb = await _ramMetric('totalRamMB');
  final config = modelForRam(availMb: availMb, totalMb: totalMb);
  debugPrint('[ModelConfig] RAM libre=$availMb MB, total=$totalMb MB '
      '-> ${config.displayName}');
  return config;
}

/// Lee una métrica numérica del canal `yachay/device` (ver [_ramMetric]
/// para la semántica de fallos). Usado por otras pantallas.
Future<int> deviceRamMetric(String method) => _ramMetric(method);
