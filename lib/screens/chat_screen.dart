import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';

import '../models/curriculo_item.dart';
import '../theme/app_theme.dart';
import '../widgets/mascota.dart';
import 'download_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.curriculoItem});

  /// Fragmento curricular (área + grado) que guía al modelo.
  final CurriculoItem? curriculoItem;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  static const int _maxHistoryMessages = 6; // 3 turns (user + model)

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
  final List<Message> _history = [];

  InferenceModel? _model;
  InferenceChat? _chat;
  bool _loading = true;
  bool _generating = false;
  bool _celebratedThisResponse = false;
  String? _error;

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

  Future<void> _initModel() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _closeModel();
      final model = await _loadModel();
      try {
        final chat = await model.createChat(
          temperature: 0.6,
          topK: 40,
          isThinking: false,
          modelType: ModelType.gemmaIt,
          systemInstruction: _buildSystemInstruction(),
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
  String? _buildSystemInstruction() {
    final item = widget.curriculoItem;
    if (item == null) return null;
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

  /// Loads the active model with GPU preferred and automatic CPU fallback.
  Future<InferenceModel> _loadModel() async {
    try {
      return await FlutterGemma.getActiveModel(
        maxTokens: 1024,
        preferredBackend: PreferredBackend.gpu,
      );
    } on StateError {
      // The plugin does not persist the active model between launches;
      // install() re-registers it (skipping the download) so we can retry.
      await FlutterGemma.installModel(
        modelType: ModelType.gemmaIt,
        fileType: ModelFileType.litertlm,
      ).fromNetwork(kModelUrl).install();
      return await FlutterGemma.getActiveModel(
        maxTokens: 1024,
        preferredBackend: PreferredBackend.gpu,
      );
    } catch (e) {
      // GPU backend unavailable (e.g. no OpenCL) → fall back to CPU.
      debugPrint('[ChatScreen] GPU backend failed, falling back to CPU: $e');
      return FlutterGemma.getActiveModel(
        maxTokens: 1024,
        preferredBackend: PreferredBackend.cpu,
      );
    }
  }

  /// Libera los recursos nativos del modelo y la sesión de chat, evitando
  /// que queden handles huérfanos en RAM al pausar la app o reintentar la carga.
  Future<void> _closeModel() async {
    _chat?.close();
    _chat = null;
    await _model?.close();
    _model = null;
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
      // Keep the context sent to the model short for fast responses:
      // replay only the last 5 completed messages, then send the new one,
      // so the model sees at most 6 messages (3 turns) at a time.
      _trimHistory(_maxHistoryMessages - 1);
      if (_history.isNotEmpty) {
        await chat.clearHistory(replayHistory: List.of(_history));
      }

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

      _history.add(userMessage);
      _history.add(Message(text: assistantBuffer.toString(), isUser: false));
      _trimHistory(_maxHistoryMessages);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages[messageIndex] = _ChatMessage(
          text: 'Error: $e',
          isUser: false,
          isError: true,
        );
      });
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  /// Lanza el confeti si el tutor felicita al estudiante (una vez por respuesta).
  void _celebrateIfCorrect(String partial) {
    if (_celebratedThisResponse) return;
    if (!_felicitacionRegex.hasMatch(partial)) return;
    _celebratedThisResponse = true;
    _confettiController.play();
  }

  /// Keeps only the last [maxLength] messages in [_history].
  void _trimHistory(int maxLength) {
    if (_history.length <= maxLength) return;
    _history.removeRange(0, _history.length - maxLength);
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
    _chat?.close();
    _model?.close();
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
              Text(
                '$_error',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colorScheme.error,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _initModel,
                child: const Text('Reintentar'),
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
