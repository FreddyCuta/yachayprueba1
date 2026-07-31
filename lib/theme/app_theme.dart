import 'package:flutter/material.dart';

/// Paleta de la app: 4 colores base vivos pero no saturados.
abstract final class Paleta {
  /// Ámbar soleado (amarillo cálido).
  static const Color ambar = Color(0xFFFFC24B);

  /// Turquesa océano (verde azulado).
  static const Color turquesa = Color(0xFF2EC4B6);

  /// Coral suave (naranja rosado).
  static const Color coral = Color(0xFFFF9472);

  /// Uva (violeta apagado).
  static const Color uva = Color(0xFF8E7CC3);

  /// Crema de fondo (neutro claro).
  static const Color crema = Color(0xFFFFF6E5);

  /// Blanco para superficies.
  static const Color blanco = Color(0xFFFFFFFF);

  /// Tinta cálida para el texto.
  static const Color tinta = Color(0xFF463F3A);

  /// Tinta suave para textos secundarios.
  static const Color tintaSuave = Color(0xFF8C8378);
}

/// Variantes oscuras de cada color base (para gradientes y botones).
abstract final class PaletaOscura {
  static const Color ambar = Color(0xFFE8A020);
  static const Color turquesa = Color(0xFF1FA296);
  static const Color coral = Color(0xFFE96B4A);
  static const Color uva = Color(0xFF6C5BA7);
}

ThemeData buildAppTheme() {
  const colorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Paleta.turquesa,
    onPrimary: Paleta.blanco,
    secondary: Paleta.ambar,
    onSecondary: Paleta.tinta,
    tertiary: Paleta.coral,
    onTertiary: Paleta.blanco,
    error: Color(0xFFD95548),
    onError: Paleta.blanco,
    surface: Paleta.blanco,
    onSurface: Paleta.tinta,
    surfaceContainerHighest: Paleta.crema,
    onSurfaceVariant: Paleta.tintaSuave,
    outline: Paleta.tintaSuave,
    outlineVariant: Color(0xFFE8DCC8),
    shadow: Color(0x1F463F3A),
    scrim: Color(0x66463F3A),
    inverseSurface: Paleta.tinta,
    onInverseSurface: Paleta.crema,
    inversePrimary: Color(0xFF7FDCD3),
  );

  const rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(20)),
  );

  const baseTextStyle = TextStyle(fontFamily: 'Baloo2');

  final textTheme = Typography.material2021().black.apply(
        fontFamily: 'Baloo2',
        bodyColor: Paleta.tinta,
        displayColor: Paleta.tinta,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: Paleta.crema,
    fontFamily: 'Baloo2',
    textTheme: textTheme.copyWith(
      displaySmall: textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700),
      headlineMedium: textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodyLarge: textTheme.bodyLarge?.copyWith(fontSize: 18),
      bodyMedium: textTheme.bodyMedium?.copyWith(fontSize: 17),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Paleta.crema,
      foregroundColor: Paleta.tinta,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontFamily: 'Baloo2',
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: Paleta.tinta,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 56),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: rounded,
        textStyle: const TextStyle(
          fontFamily: 'Baloo2',
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(0, 56),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: rounded,
        textStyle: const TextStyle(
          fontFamily: 'Baloo2',
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 56),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: rounded,
        textStyle: const TextStyle(
          fontFamily: 'Baloo2',
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      labelStyle: const TextStyle(
        fontFamily: 'Baloo2',
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: Paleta.tinta,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      backgroundColor: Paleta.blanco,
      selectedColor: Paleta.ambar,
      side: BorderSide(color: Paleta.turquesa.withValues(alpha: 0.4)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Paleta.blanco,
      hintStyle: baseTextStyle.copyWith(color: Paleta.tintaSuave, fontSize: 18),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide.none,
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Paleta.turquesa,
      linearTrackColor: Color(0xFFE8DCC8),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Paleta.blanco,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      margin: EdgeInsets.zero,
    ),
  );
}
