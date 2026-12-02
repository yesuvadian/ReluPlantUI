import 'package:flutter/material.dart';

import '../tokens/industrial_colors.dart';

/// Material 3 light and dark themes (section 5.1).
abstract final class AppTheme {
  static const _seed = Color(0xFF0B5CAD);

  static ThemeData light() => _build(Brightness.light, IndustrialColors.light);

  static ThemeData dark() => _build(Brightness.dark, IndustrialColors.dark);

  static ThemeData _build(Brightness brightness, IndustrialColors industrial) {
    final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      extensions: [industrial],
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    );
  }
}

extension IndustrialColorsX on BuildContext {
  IndustrialColors get industrial => Theme.of(this).extension<IndustrialColors>()!;
}
