import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Área curricular con metadatos para la UI (nombre, ícono y color).
class AreaCurricular {
  const AreaCurricular({
    required this.key,
    required this.nombre,
    required this.icon,
    required this.color,
    required this.dark,
  });

  /// Clave usada en `curriculo_nacional.json`.
  final String key;
  final String nombre;
  final IconData icon;

  /// Color base (paleta de la app).
  final Color color;

  /// Variante oscura para gradientes y botones.
  final Color dark;
}

const List<AreaCurricular> kAreasCurriculares = [
  AreaCurricular(
    key: 'personal_social',
    nombre: 'Personal Social',
    icon: Icons.diversity_3,
    color: Paleta.uva,
    dark: PaletaOscura.uva,
  ),
  AreaCurricular(
    key: 'matematica',
    nombre: 'Matemática',
    icon: Icons.calculate,
    color: Paleta.ambar,
    dark: PaletaOscura.ambar,
  ),
  AreaCurricular(
    key: 'comunicacion',
    nombre: 'Comunicación',
    icon: Icons.auto_stories,
    color: Paleta.coral,
    dark: PaletaOscura.coral,
  ),
  AreaCurricular(
    key: 'ciencia_y_tecnologia',
    nombre: 'Ciencia y Tecnología',
    icon: Icons.science,
    color: Paleta.turquesa,
    dark: PaletaOscura.turquesa,
  ),
];
