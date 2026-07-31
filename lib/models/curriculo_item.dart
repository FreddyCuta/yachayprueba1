import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Un ítem del currículo nacional: competencia y desempeño de un área y grado.
class CurriculoItem {
  const CurriculoItem({
    required this.area,
    required this.grado,
    required this.competencia,
    required this.desempeno,
  });

  factory CurriculoItem.fromJson({
    required String area,
    required String grado,
    required Map<String, dynamic> json,
  }) {
    return CurriculoItem(
      area: area,
      grado: grado,
      competencia: json['competencia'] as String? ?? '',
      desempeno: json['desempeno'] as String? ?? '',
    );
  }

  final String area;
  final String grado;
  final String competencia;
  final String desempeno;

  @override
  String toString() =>
      'CurriculoItem(area: $area, grado: $grado, competencia: $competencia)';
}

/// Contenedor parseado del archivo `curriculo_nacional.json`.
class CurriculoNacional {
  const CurriculoNacional({required this.items});

  factory CurriculoNacional.fromJsonString(String source) {
    final decoded = jsonDecode(source) as Map<String, dynamic>;
    final items = <CurriculoItem>[];
    decoded.forEach((area, grados) {
      final gradosMap = grados as Map<String, dynamic>;
      gradosMap.forEach((grado, data) {
        items.add(
          CurriculoItem.fromJson(
            area: area,
            grado: grado,
            json: data as Map<String, dynamic>,
          ),
        );
      });
    });
    return CurriculoNacional(items: items);
  }

  /// Carga y parsea el currículo declarado como asset en `pubspec.yaml`.
  static Future<CurriculoNacional> loadFromAsset() async {
    final source =
        await rootBundle.loadString('lib/data/curriculo_nacional.json');
    return CurriculoNacional.fromJsonString(source);
  }

  final List<CurriculoItem> items;

  List<CurriculoItem> byArea(String area) =>
      items.where((item) => item.area == area).toList();

  CurriculoItem? find(String area, String grado) {
    for (final item in items) {
      if (item.area == area && item.grado == grado) return item;
    }
    return null;
  }
}
