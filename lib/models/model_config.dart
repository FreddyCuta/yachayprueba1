import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException;
import 'package:flutter_gemma/flutter_gemma.dart' show ModelType;

/// Modelo único del proyecto: **Gemma 4 E2B QAT** (~2.6 GB).
///
/// Corresponde a la variante oficial `google/gemma-4-E2B-it-qat-mobile-ct`
/// (cuantización QAT 2/4/8-bit para móvil). Ese repo de Google expone
/// `model.safetensors` (formato PyTorch, no ejecutable por el plugin), por
/// lo que se usa el despliegue equivalente para LiteRT-LM de litert-community:
/// `gemma-4-E2B-it.litertlm`, mismo modelo en el único formato que el motor
/// LiteRT-LM carga en Android. Repositorio sin gating (descarga 200 OK sin
/// auth). Benchmarks oficiales: CPU ~1733 MB, GPU/ML Drift ~676 MB de
/// memoria de trabajo (S26 Ultra).
///
/// RESTRICCIÓN DEL PROYECTO: está prohibido migrar a otras familias o
/// generaciones de modelos (Gemma 3, Qwen, etc.).
class ModelConfig {
  const ModelConfig({
    required this.url,
    required this.fileName,
    required this.displayName,
    required this.sizeLabel,
    required this.modelType,
  });

  /// URL de descarga del archivo `.litertlm`.
  final String url;

  /// Nombre de archivo usado por el repositorio de modelos del plugin.
  final String fileName;

  final String displayName;

  /// Texto de tamaño para la UI (ej. "~2.6 GB").
  final String sizeLabel;

  final ModelType modelType;
}

const ModelConfig kModelE2B = ModelConfig(
  url: 'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/'
      'resolve/main/gemma-4-E2B-it.litertlm',
  fileName: 'gemma-4-E2B-it.litertlm',
  displayName: 'Gemma 4 E2B QAT',
  sizeLabel: '~2.6 GB',
  modelType: ModelType.gemmaIt,
);

/// Perfil de ejecución del modelo según la RAM del dispositivo.
class RamProfile {
  const RamProfile({
    required this.name,
    required this.maxTokens,
    required this.tokenBuffer,
    required this.gpuAllowed,
    required this.compactPrompt,
    required this.minAvailRamMb,
    required this.minTotalRamMb,
  });

  final String name;

  /// Ventana de contexto máxima: con menos tokens, la KV cache del motor y
  /// los buffers de prefill ocupan menos RAM.
  final int maxTokens;

  /// Margen que el plugin reserva para la respuesta antes de auto-recortar
  /// el contexto (`maxTokens - tokenBuffer` = umbral de recorte).
  final int tokenBuffer;

  /// Permite intentar el backend GPU (ML Drift/OpenCL). La GPU usa mucha
  /// menos RAM que la CPU (~676 MB vs ~1733 MB en la ficha oficial), por
  /// eso se permite incluso en perfil bajo: el flag write-ahead
  /// (`gpu_attempted`/`gpu_ok`) persiste cualquier OpenCL roto y deja de
  /// intentarlo después del primer fallo.
  final bool gpuAllowed;

  /// Prompt de sistema compacto para minimizar tokens de entrada.
  final bool compactPrompt;

  /// RAM libre mínima (MB) para intentar la carga.
  final int minAvailRamMb;

  /// RAM física total mínima (MB) para intentar la carga.
  final int minTotalRamMb;
}

/// Perfil estándar (>= 6 GB físicos): contexto normal, GPU permitida con WAL.
const RamProfile kProfileStandard = RamProfile(
  name: 'standard',
  maxTokens: 512,
  tokenBuffer: 256,
  gpuAllowed: true,
  compactPrompt: false,
  minAvailRamMb: 3000,
  minTotalRamMb: 6144,
);

/// Perfil agresivo (4 GB físicos): umbrales relajados, prompt compacto y
/// ventana mínima (256 tokens: el prompt de sistema + la pregunta del
/// estudiante deben caber en ella; por debajo de 256 el engine rechaza la
/// entrada con "Input token ids are too long"). Se intenta GPU primero
/// (mitad de RAM); si ML Drift crashea, un contador persistente deja de
/// intentarlo tras 2 muertes.
const RamProfile kProfileLow = RamProfile(
  name: 'low',
  maxTokens: 256,
  tokenBuffer: 0,
  gpuAllowed: true,
  compactPrompt: true,
  minAvailRamMb: 1200,
  minTotalRamMb: 3072,
);

/// Clasificación del dispositivo según la RAM medida.
enum RamTier { standard, low, saturated }

/// Decisión pura del perfil según la RAM. [availMb] es la RAM libre (MB) y
/// [totalMb] la RAM física total (MB). `saturated` significa que ni el perfil
/// bajo tiene margen: NO se debe intentar `Engine.initialize()`.
RamTier ramTierFor({required int availMb, required int totalMb}) {
  if (availMb >= kProfileStandard.minAvailRamMb &&
      totalMb >= kProfileStandard.minTotalRamMb) {
    return RamTier.standard;
  }
  if (availMb >= kProfileLow.minAvailRamMb &&
      totalMb >= kProfileLow.minTotalRamMb) {
    return RamTier.low;
  }
  return RamTier.saturated;
}

RamProfile profileForTier(RamTier tier) =>
    tier == RamTier.low ? kProfileLow : kProfileStandard;

/// Prefijos de preferencias del motor de modelos (write-ahead GPU).
const String kPrefsGpuAttempted = 'gpu_attempted';
const String kPrefsGpuOk = 'gpu_ok';

/// Cuenta de crashes nativos de GPU (SIGSEGV de ML Drift) detectados entre
/// lanzamientos. El WAL (`gpu_attempted`/`gpu_ok`) marca la última vez que
/// se intentó GPU; si quedó sin `gpu_ok`, el proceso murió y se cuenta.
/// Tras [kMaxGpuCrashes] se deja de intentar GPU automáticamente.
const String kPrefsGpuCrashCount = 'gpu_crash_count';

const MethodChannel _deviceChannel = MethodChannel('yachay/device');

/// Lee una métrica de RAM del canal nativo con timeout de 3 s.
///
/// Fuera de Android (`MissingPluginException`) se asume RAM suficiente para
/// no bloquear el desarrollo en desktop; si el canal existe pero no responde
/// (timeout/error) se devuelve 0 = fallo seguro (memoria saturada).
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

/// Lee una métrica numérica del canal `yachay/device` (ver [_ramMetric]
/// para la semántica de fallos). Usado por otras pantallas.
Future<int> deviceRamMetric(String method) => _ramMetric(method);

/// Resuelve el perfil de ejecución según la RAM actual.
///
/// Lanza [StateError] con mensaje amigable si el dispositivo no tiene margen
/// para el modelo (memoria saturada). Eso evita intentar `Engine.initialize()`
/// y que el Low Memory Killer cierre la app de golpe.
Future<RamProfile> ramProfileForDevice() async {
  final availMb = await _ramMetric('availableRamMB');
  final totalMb = await _ramMetric('totalRamMB');
  final tier = ramTierFor(availMb: availMb, totalMb: totalMb);
  debugPrint('[ModelConfig] RAM libre=$availMb MB, total=$totalMb MB '
      '-> tier ${tier.name}');
  if (tier == RamTier.saturated) {
    throw StateError(
      'Memoria de sistema saturada. ${kModelE2B.displayName} '
      '(${kModelE2B.sizeLabel}) necesita al menos '
      '${kProfileLow.minAvailRamMb} MB libres y '
      '${kProfileLow.minTotalRamMb} MB de RAM total en modo mínimo; tu '
      'teléfono reporta $availMb MB libres de $totalMb MB. Cierra otras '
      'aplicaciones y reintenta.',
    );
  }
  return profileForTier(tier);
}
