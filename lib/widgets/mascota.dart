import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Mascota búho de la app. Muestra un búho ilustrado (emoji) sobre un
/// círculo suave, con un pequeño movimiento cuando [hablando] es true.
class Mascota extends StatelessWidget {
  const Mascota({super.key, this.size = 48, this.hablando = false});

  final double size;
  final bool hablando;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: hablando ? 1.12 : 1.0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Paleta.ambar, PaletaOscura.ambar],
          ),
          border: Border.all(
            color: Paleta.blanco,
            width: 3,
          ),
          boxShadow: [
            BoxShadow(
              color: Paleta.tinta.withValues(alpha: 0.15),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Center(
          child: Text(
            '🦉',
            style: TextStyle(fontSize: size * 0.55),
          ),
        ),
      ),
    );
  }
}
