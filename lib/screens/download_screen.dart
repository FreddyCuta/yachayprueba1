import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';

import '../models/model_config.dart';
import '../theme/app_theme.dart';
import '../widgets/mascota.dart';
import 'seleccion_screen.dart';

class DownloadScreen extends StatefulWidget {
  const DownloadScreen({super.key});

  @override
  State<DownloadScreen> createState() => _DownloadScreenState();
}

enum _DownloadStatus { checking, ready, downloading, error }

class _DownloadScreenState extends State<DownloadScreen> {
  _DownloadStatus _status = _DownloadStatus.checking;
  int _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() {
      _status = _DownloadStatus.checking;
      _error = null;
    });

    try {
      // Modelo único del proyecto: Gemma 4 E2B QAT (~2.6 GB, ver
      // kModelE2B). Si el modelo ya está descargado, install() omite la
      // descarga y solo lo re-registra como activo, luego vamos directo a
      // la selección.
      final isInstalled = await FlutterGemma.isModelInstalled(kModelE2B.fileName);

      if (isInstalled) {
        await _installModel();
        _navigateToSeleccion();
        return;
      }

      setState(() => _status = _DownloadStatus.downloading);
      await _installModel();
      _navigateToSeleccion();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _DownloadStatus.error;
        _error = e.toString();
      });
    }
  }

  Future<void> _installModel() async {
    await FlutterGemma.installModel(
      modelType: kModelE2B.modelType,
      fileType: ModelFileType.litertlm,
    ).fromNetwork(kModelE2B.url).withProgress((progress) {
      if (!mounted) return;
      setState(() => _progress = progress);
    }).install();
  }

  void _navigateToSeleccion() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const SeleccionScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(title: const Text('Yachay Tutor')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: switch (_status) {
            _DownloadStatus.checking => const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Mascota(size: 110),
                  SizedBox(height: 24),
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text(
                    'Verificando modelo...',
                    style: TextStyle(fontSize: 18),
                  ),
                ],
              ),
            _DownloadStatus.downloading => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Mascota(size: 110),
                  const SizedBox(height: 16),
                  Text(
                    'Descargando ${kModelE2B.displayName} (${kModelE2B.sizeLabel})',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Solo se descarga una vez',
                    style: TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 24),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: LinearProgressIndicator(
                      value: _progress / 100,
                      minHeight: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$_progress%',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Paleta.turquesa,
                    ),
                  ),
                ],
              ),
            _DownloadStatus.error => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Mascota(size: 110),
                  const SizedBox(height: 16),
                  const Text(
                    'Ups, no se pudo descargar el modelo',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _error ?? 'Error desconocido',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: errorColor, fontSize: 16),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _start,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar'),
                  ),
                ],
              ),
            _DownloadStatus.ready => const SizedBox.shrink(),
          },
        ),
      ),
    );
  }
}
