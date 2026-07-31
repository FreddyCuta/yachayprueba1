import 'package:flutter/material.dart';

import '../models/area_curricular.dart';
import '../models/curriculo_item.dart';
import 'chat_screen.dart';

class SeleccionScreen extends StatefulWidget {
  const SeleccionScreen({super.key});

  @override
  State<SeleccionScreen> createState() => _SeleccionScreenState();
}

class _SeleccionScreenState extends State<SeleccionScreen> {
  CurriculoNacional? _curriculo;
  String? _selectedArea;
  String _selectedGrado = '3';

  @override
  void initState() {
    super.initState();
    _loadCurriculo();
  }

  Future<void> _loadCurriculo() async {
    try {
      final curriculo = await CurriculoNacional.loadFromAsset();
      if (!mounted) return;
      setState(() => _curriculo = curriculo);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al cargar el currículo: $e')),
      );
    }
  }

  void _confirmar() {
    final area = _selectedArea;
    final curriculo = _curriculo;
    if (area == null || curriculo == null) return;

    final item = curriculo.find(area, _selectedGrado);
    if (item == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se encontró el ítem curricular para esta área y grado.'),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ChatScreen(curriculoItem: item)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Elige tu área')),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.95,
                children: [
                  for (final area in kAreasCurriculares)
                    _AreaCard(
                      area: area,
                      selected: _selectedArea == area.key,
                      onTap: () => setState(() => _selectedArea = area.key),
                    ),
                ],
              ),
            ),
          ),
          if (_selectedArea != null) _GradeSelector(
            key: ValueKey(_selectedArea),
            area: kAreasCurriculares.firstWhere((a) => a.key == _selectedArea),
            selectedGrado: _selectedGrado,
            onGradoChanged: (grado) => setState(() => _selectedGrado = grado),
            onConfirm: _confirmar,
          ),
        ],
      ),
    );
  }
}

class _AreaCard extends StatelessWidget {
  const _AreaCard({
    required this.area,
    required this.selected,
    required this.onTap,
  });

  final AreaCurricular area;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  area.color,
                  area.dark,
                ],
              ),
            ),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(area.icon, size: 56, color: Colors.white),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          area.nombre,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.check_circle,
                        color: area.dark,
                        size: 26,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GradeSelector extends StatelessWidget {
  const _GradeSelector({
    super.key,
    required this.area,
    required this.selectedGrado,
    required this.onGradoChanged,
    required this.onConfirm,
  });

  final AreaCurricular area;
  final String selectedGrado;
  final ValueChanged<String> onGradoChanged;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Material(
        elevation: 8,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${area.nombre} · Elige el grado',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final grado in ['3', '4', '5', '6']) ...[
                    Expanded(
                      child: ChoiceChip(
                        label: Text('$grado°'),
                        labelStyle: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                        selected: selectedGrado == grado,
                        selectedColor: area.color.withValues(alpha: 0.35),
                        onSelected: (_) => onGradoChanged(grado),
                      ),
                    ),
                    if (grado != '6') const SizedBox(width: 8),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onConfirm,
                icon: const Icon(Icons.chat),
                label: const Text('Ir al chat'),
                style: FilledButton.styleFrom(
                  backgroundColor: area.dark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
