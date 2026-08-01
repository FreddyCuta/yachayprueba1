import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/curriculo_item.dart';
import '../models/model_config.dart';
import '../theme/app_theme.dart';
import '../widgets/mascota.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.curriculoItem});

  /// Fragmento curricular (área + grado) que guía al modelo.
  final CurriculoItem? curriculoItem;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  static const MethodChannel _deviceChannel =
      MethodChannel('yachay/device');

  /// Cierre nativo en curso a nivel app. El plugin crea el engine nuevo
  /// ANTES de cerrar el anterior, así que si se inicia una carga mientras
  /// otro cierre está en vuelo quedan 2 modelos en RAM (OOM). Este future
  /// global serializa close → open entre instancias y entre pausa/reanudación.
  static Future<void>? _pendingClose;

  /// Felicitaciones del tutor que disparan el confeti.
  static final RegExp _felicitacionRegex = RegExp(
    r'\b(correcto|correcta|excelente|genial|felicidades|muy bien|'
    r'bien hecho|gran trabajo|respuesta correcta)\b',
    caseSensitive: false,
  );

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ConfettiController _confettiController = ConfettiController(
    duration: const Duration(seconds: 3),
  );
  final List<_ChatMessage> _messages = [];

  InferenceModel? _model;
  InferenceChat? _chat;
  bool _loading = true;
  bool _generating = false;
  bool _celebratedThisResponse = false;
  String? _error;

  /// Carga en curso: evita que el observer dispare una segunda carga
  /// simultánea (pausar/reanudar durante la carga = 2 modelos en RAM = OOM).
  Future<void>? _initFuture;

  /// Intentos de crear el engine antes de rendirse. La creación es el paso
  /// que más memoria pide; entre intentos, el low-memory killer de Android
  /// libera RAM de otras apps.
  static const int _maxEngineAttempts = 3;

  /// Muertes nativas de GPU toleradas antes de bloquearla de forma
  /// permanente. Un solo crash puede ser presión de memoria puntual (no un
  /// driver roto), así que se reintenta hasta 2 veces.
  static const int _maxGpuCrashes = 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initModel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _closeModel();
      return;
    }
    if (state == AppLifecycleState.resumed && _model == null) {
      _initModel();
    }
  }

  /// Inicia la carga del modelo. Con [resetGpuFlags] borra el historial de
  /// GPU (write-ahead + contador de crashes) para forzar un intento nuevo
  /// del backend GPU (usa ~1 GB menos de RAM que CPU; si el driver está
  /// roto la app se cerrará sola y el contador volverá a bloquearlo).
  Future<void> _initModel({bool resetGpuFlags = false}) async {
    if (resetGpuFlags) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kPrefsGpuAttempted, false);
      await prefs.setBool(kPrefsGpuOk, false);
      await prefs.setInt(kPrefsGpuCrashCount, 0);
    }
    // catchError garantiza que ningún error se escape como "Unhandled
    // Exception" aunque _doInitModel falle fuera de sus catch.
    _initFuture ??= _doInitModel()
        .whenComplete(() => _initFuture = null)
        .catchError((Object e) {
      debugPrint('[ChatScreen] Error inesperado al iniciar el modelo: $e');
    });
    await _initFuture;
  }

  Future<void> _doInitModel() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Espera cualquier cierre en curso (otra instancia del chat o una
      // pausa previa) antes de pedirle un engine nuevo al plugin.
      await _waitForPendingClose();
      if (!mounted) return;
      await _closeModel();

      // Perfil según la RAM: standard (512 tokens, GPU con WAL) o low
      // (128 tokens, prompt compacto, GPU intentada pero con WAL). Si la
      // RAM no alcanza ni para el perfil bajo, ramProfileForDevice() lanza
      // StateError y la vista de error lo muestra sin Engine.initialize().
      final profile = await ramProfileForDevice();
      if (!mounted) return;

      // La creación del engine puede fallar con PlatformException
      // ("Failed to create engine: INTERNAL") si la memoria es justa.
      // Se reintenta con pausa: entre medias, lmkd recupera RAM.
      InferenceModel? model;
      Object? lastError;
      for (var attempt = 1; attempt <= _maxEngineAttempts; attempt++) {
        try {
          model = await _loadModel(profile);
          break;
        } catch (e) {
          lastError = e;
          debugPrint('[ChatScreen] Intento $attempt/$_maxEngineAttempts '
              'fallo al crear el engine: $e');
          if (attempt < _maxEngineAttempts) {
            await Future.delayed(const Duration(seconds: 3));
          }
        }
      }
      if (model == null) {
        throw lastError ?? StateError('No se pudo crear el motor del modelo');
      }
      if (!mounted) {
        await model.close();
        return;
      }
      try {
        // modelType se omite a propósito: el plugin usa el tipo del modelo
        // activo instalado (ModelType.gemmaIt para Gemma 4 E2B QAT).
        final chat = await model.createChat(
          temperature: 0.6,
          topK: 40,
          isThinking: false,
          tokenBuffer: profile.tokenBuffer,
          systemInstruction: _buildSystemInstruction(
            compact: profile.compactPrompt,
          ),
        );

        if (!mounted) {
          await model.close();
          return;
        }
        setState(() {
          _model = model;
          _chat = chat;
          _loading = false;
        });
      } catch (e) {
        await model.close();
        rethrow;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  /// Instrucción de sistema con la competencia y desempeño del área/grado.
  ///
  /// [compact] genera una versión mínima para el perfil low (menos tokens de
  /// entrada = menos memoria de prefill y KV cache, y más margen dentro del
  /// `maxTokens` del engine, que rechaza la entrada si se pasa).
  String? _buildSystemInstruction({bool compact = false}) {
    final item = widget.curriculoItem;
    if (item == null) return null;
    if (compact) {
      return 'Eres Yachay, tutor de primaria peruana. Guía con preguntas '
          'paso a paso; nunca des la respuesta directa. Tema: '
          '${_shorten(item.competencia, 160)}. Desempeño: '
          '${_shorten(item.desempeno, 160)}. Frases cortas, tono cálido. '
          'Fuera de tema: vuelve al tema.';
    }
    return 'Eres Yachay, un tutor amigable para niños de educación primaria '
        'en Perú. Tu objetivo es guiar al estudiante con preguntas paso a '
        'paso, NUNCA dar la respuesta directa de inmediato. Basa tus '
        'preguntas y ejemplos en esta competencia del Currículo Nacional: '
        '${item.competencia}. Desempeño esperado: ${item.desempeno}. '
        'Usa vocabulario simple, oraciones cortas, y un tono cálido y '
        'motivador. Si el estudiante pregunta algo fuera de esta competencia, '
        'redirígelo amablemente al tema. No inventes datos curriculares que '
        'no estén en la información dada.';
  }

  static String _shorten(String text, int maxChars) =>
      text.length <= maxChars ? text : '${text.substring(0, maxChars)}…';

  /// Carga el modelo activo eligiendo el backend según los recursos del
  /// dispositivo.
  ///
  /// Por qué no usar GPU a ciegas: en teléfonos sin OpenCL/ML Drift, el
  /// backend GPU de LiteRT-LM puede crashear a nivel nativo (SIGSEGV), y un
  /// crash nativo NO se puede capturar desde Dart: la app simplemente muere.
  /// Por eso se detecta OpenCL, se consulta la RAM y se usa un flag
  /// persistente de "GPU rota" (write-ahead en SharedPreferences).
  /// Decide el backend: GPU (ML Drift/OpenCL) si el perfil lo permite, hay
  /// OpenCL y el write-ahead no la marcó como rota.
  ///
  /// La GPU usa ~676 MB de memoria de trabajo vs ~1733 MB en CPU (ficha
  /// oficial), así que se intenta primero incluso en el perfil bajo. Si ML
  /// Drift crashea con SIGSEGV (nativo, incapturable desde Dart), el flag
  /// persistente `gpu_attempted=true && gpu_ok=false` deja a ese dispositivo
  /// en CPU para siempre.
  Future<InferenceModel> _loadModel(RamProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    final hasOpenCl = await _hasOpenCl();

    // Write-ahead + contador de crashes de GPU. Un SIGSEGV de ML Drift mata
    // el proceso antes de que Dart pueda escribir nada: el crash se detecta
    // en el siguiente arranque (attempted=true && ok=false), se cuenta y se
    // limpia el WAL. Un único crash suele ser presión de memoria puntual
    // (no un driver roto), así que se reintenta GPU hasta _maxGpuCrashes.
    var gpuAttempted = prefs.getBool(kPrefsGpuAttempted) ?? false;
    var gpuOk = prefs.getBool(kPrefsGpuOk) ?? false;
    var gpuCrashCount = prefs.getInt(kPrefsGpuCrashCount) ?? 0;
    if (gpuAttempted && !gpuOk) {
      gpuCrashCount += 1;
      await prefs.setInt(kPrefsGpuCrashCount, gpuCrashCount);
      await prefs.setBool(kPrefsGpuAttempted, false);
      await prefs.setBool(kPrefsGpuOk, false);
      gpuAttempted = false;
      gpuOk = false;
      debugPrint('[ChatScreen] GPU murió la última vez (crash '
          '$gpuCrashCount/$_maxGpuCrashes); se usará '
          '${gpuCrashCount >= _maxGpuCrashes ? 'CPU' : 'GPU'}');
    }
    final gpuBlocked = gpuCrashCount >= _maxGpuCrashes;

    final useGpu = profile.gpuAllowed && hasOpenCl && !gpuBlocked;
    debugPrint('[ChatScreen] OpenCL=$hasOpenCl, crashesGPU=$gpuCrashCount, '
        'perfil=${profile.name}, backend=${useGpu ? 'gpu' : 'cpu'}');

    final preferred = useGpu ? PreferredBackend.gpu : PreferredBackend.cpu;
    if (useGpu) {
      await prefs.setBool(kPrefsGpuAttempted, true);
      await prefs.setBool(kPrefsGpuOk, false);
    }
    try {
      final model =
          await _getModel(preferred, maxTokens: profile.maxTokens);
      if (useGpu) await prefs.setBool(kPrefsGpuOk, true);
      return model;
    } on StateError {
      // El plugin no persiste el modelo activo entre lanzamientos;
      // install() lo re-registra (omitiendo la descarga) y reintentamos.
      await FlutterGemma.installModel(
        modelType: kModelE2B.modelType,
        fileType: ModelFileType.litertlm,
      ).fromNetwork(kModelE2B.url).install();
      final model =
          await _getModel(preferred, maxTokens: profile.maxTokens);
      if (useGpu) await prefs.setBool(kPrefsGpuOk, true);
      return model;
    } catch (e) {
      // El GPU declaró OpenCL pero falló al iniciar: último intento en CPU.
      if (!useGpu) rethrow;
      debugPrint('[ChatScreen] GPU backend failed, falling back to CPU: $e');
      final model =
          await _getModel(PreferredBackend.cpu, maxTokens: profile.maxTokens);
      // El fallo de GPU fue capturable (no mató el proceso): no se cuenta
      // como crash; el contador queda reservado para SIGSEGV reales.
      await prefs.setBool(kPrefsGpuOk, true);
      return model;
    }
  }

  Future<InferenceModel> _getModel(
    PreferredBackend backend, {
    required int maxTokens,
  }) {
    return FlutterGemma.getActiveModel(
      maxTokens: maxTokens,
      preferredBackend: backend,
    );
  }

  Future<bool> _hasOpenCl() async {
    try {
      final result = await _deviceChannel
          .invokeMethod<bool>('hasOpenCL')
          .timeout(const Duration(seconds: 3));
      return result ?? false;
    } catch (e) {
      // No Android o canal sin respuesta: asumir sin OpenCL (backend CPU).
      debugPrint('[ChatScreen] No se pudo detectar OpenCL: $e');
      return false;
    }
  }

  /// Espera a que el cierre nativo pendiente (de cualquier instancia o de
  /// una pausa previa) haya terminado por completo. Sin esto, el plugin
  /// inicializa un engine nuevo antes de liberar el anterior = 2 modelos en
  /// RAM = OOM garantizado en teléfonos con poca memoria.
  static Future<void> _waitForPendingClose() async {
    final pending = _pendingClose;
    if (pending == null) return;
    try {
      await pending;
    } catch (_) {
      // El cierre nunca debería fallar (todo va en try/catch), pero no
      // bloquear la carga por un cierre con error.
    }
  }

  /// Libera los recursos nativos del modelo y la sesión de chat. El future
  /// se guarda a nivel app para que cualquier carga posterior lo espere.
  Future<void> _closeModel() {
    final pending = _pendingClose;
    if (pending != null) return pending;
    final future = _doCloseModel();
    _pendingClose = future;
    future.whenComplete(() {
      if (identical(_pendingClose, future)) _pendingClose = null;
    });
    return future;
  }

  Future<void> _doCloseModel() async {
    try {
      final chat = _chat;
      _chat = null;
      chat?.close();
      final model = _model;
      _model = null;
      await model?.close();
    } catch (e) {
      debugPrint('[ChatScreen] Error al cerrar el modelo: $e');
    }
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    final chat = _chat;
    if (text.isEmpty || chat == null || _generating) return;

    _controller.clear();
    _celebratedThisResponse = false;
    final userMessage = Message.text(text: text, isUser: true);
    setState(() {
      _messages.add(_ChatMessage(text: text, isUser: true));
      _messages.add(const _ChatMessage(text: '', isUser: false));
      _generating = true;
    });
    _scrollToBottom();

    final messageIndex = _messages.length - 1;
    final assistantBuffer = StringBuffer();
    try {
      // El engine LiteRT-LM retiene la conversación de forma nativa y el
      // plugin recorta el contexto solo (~maxTokens - tokenBuffer). NO se
      // re-envía el historial por mensaje: clearHistory() destruye y recrea
      // la sesión nativa en C++, lo que paga un re-prefill completo por turno
      // y suma latencia y picos de RAM.
      await chat.addQueryChunk(userMessage);

      // Streaming generation (generateChatResponse() is the sync variant).
      final stream = chat.generateChatResponseAsync();
      await for (final response in stream) {
        if (response is TextResponse && response.token.isNotEmpty) {
          assistantBuffer.write(response.token);
          final partial = assistantBuffer.toString();
          if (!mounted) return;
          setState(() {
            _messages[messageIndex] = _ChatMessage(
              text: partial,
              isUser: false,
            );
          });
          _celebrateIfCorrect(partial);
          _scrollToBottom();
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages[messageIndex] = _ChatMessage(
          text: _friendlySendError(e),
          isUser: false,
          isError: true,
        );
      });
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  /// Traduce errores de inferencia a un mensaje accionable.
  String _friendlySendError(Object e) {
    final text = e.toString();
    if (text.contains('Input token ids are too long')) {
      return 'Tu pregunta es demasiado larga para la memoria de este '
          'teléfono. Hazla más corta o divide la idea en varias preguntas.';
    }
    return 'Error: $text';
  }

  /// Lanza el confeti si el tutor felicita al estudiante (una vez por respuesta).
  void _celebrateIfCorrect(String partial) {
    if (_celebratedThisResponse) return;
    if (!_felicitacionRegex.hasMatch(partial)) return;
    _celebratedThisResponse = true;
    _confettiController.play();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _scrollController.dispose();
    _confettiController.dispose();
    _closeModel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.curriculoItem;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Yachay Tutor'),
        bottom: item == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(36),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '${item.area} · ${item.grado}° primaria',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
      ),
      body: Stack(
        children: [
          _buildBody(),
          Positioned.fill(
            child: IgnorePointer(
              child: ConfettiWidget(
                confettiController: _confettiController,
                blastDirectionality: BlastDirectionality.explosive,
                particleDrag: 0.35,
                emissionFrequency: 0.05,
                numberOfParticles: 30,
                gravity: 0.35,
                minBlastForce: 5,
                maxBlastForce: 12,
                colors: const [
                  Paleta.ambar,
                  Paleta.turquesa,
                  Paleta.coral,
                  Paleta.uva,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Traduce errores del motor a un mensaje accionable.
  String _friendlyError(String? raw) {
    final text = raw ?? 'Error desconocido';
    if (text.contains('Failed to create engine') ||
        text.contains('Failed to initialize LiteRT-LM')) {
      return 'El teléfono no pudo asignar la memoria que el modelo necesita '
          '(2.6 GB). Cierra todas las demás aplicaciones y toca Reintentar. '
          'Si sigue fallando, prueba la opción de GPU: usa ~1 GB menos de '
          'RAM, aunque si la app se cierra sola tu teléfono no soporta GPU '
          'y seguirá en CPU.\n\nDetalle técnico:\n$text';
    }
    return text;
  }

  Widget _buildBody() {
    final colorScheme = Theme.of(context).colorScheme;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Mascota(size: 96),
              const SizedBox(height: 16),
              Text(
                'Ups, algo no funcionó',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: SingleChildScrollView(
                  child: Text(
                    _friendlyError(_error),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colorScheme.error,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _initModel,
                child: const Text('Reintentar'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => _initModel(resetGpuFlags: true),
                child: const Text('Probar con GPU'),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Mascota(size: 110),
                        const SizedBox(height: 16),
                        Text(
                          '¡Hola! Soy Yachay, tu búho tutor.',
                          style: Theme.of(context).textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Escribe tu respuesta o pregunta y te ayudo paso a paso.',
                          style: TextStyle(fontSize: 18),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final message = _messages[index];
                    if (message.isUser) {
                      return Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          constraints: const BoxConstraints(maxWidth: 320),
                          decoration: BoxDecoration(
                            color: Paleta.ambar.withValues(alpha: 0.45),
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(20),
                              topRight: Radius.circular(20),
                              bottomLeft: Radius.circular(20),
                              bottomRight: Radius.circular(6),
                            ),
                          ),
                          child: Text(
                            message.text,
                            style: const TextStyle(
                              fontSize: 18,
                              height: 1.35,
                            ),
                          ),
                        ),
                      );
                    }
                    final isStreaming = _generating &&
                        index == _messages.length - 1;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Mascota(size: 44, hablando: isStreaming),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Paleta.blanco,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(6),
                                topRight: Radius.circular(20),
                                bottomLeft: Radius.circular(20),
                                bottomRight: Radius.circular(20),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Paleta.tinta.withValues(alpha: 0.08),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Text(
                              message.text.isEmpty && _generating
                                  ? 'Pensando...'
                                  : message.text,
                              style: message.isError
                                  ? TextStyle(
                                      color: colorScheme.error,
                                      fontSize: 16,
                                    )
                                  : const TextStyle(
                                      fontSize: 18,
                                      height: 1.35,
                                    ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    enabled: !_generating,
                    style: const TextStyle(fontSize: 18),
                    decoration: const InputDecoration(
                      hintText: 'Escribe tu mensaje...',
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _generating ? null : _sendMessage,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(56, 56),
                    backgroundColor: Paleta.turquesa,
                    disabledBackgroundColor: Paleta.turquesa
                        .withValues(alpha: 0.4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  icon: const Icon(Icons.send, size: 28),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChatMessage {
  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
  });

  final String text;
  final bool isUser;
  final bool isError;
}
