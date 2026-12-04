// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../tokens/app_colors.dart';
import '../tokens/app_dimensions.dart';
import '../tokens/industrial_colors.dart';

/// Material 3 light and dark themes (section 5.1) built from the shared tokens.
abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light, IndustrialColors.light);

  static ThemeData dark() => _build(Brightness.dark, IndustrialColors.dark);

  static ThemeData _build(Brightness brightness, IndustrialColors industrial) {
    final isLight = brightness == Brightness.light;
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.primary, brightness: brightness).copyWith(
      primary: isLight ? AppColors.primary : const Color(0xFF8AB4F8),
      surface: isLight ? AppColors.lightCard : AppColors.darkCard,
      onSurface: isLight ? AppColors.lightText : AppColors.darkText,
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimensions.radius));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: isLight ? AppColors.lightBackground : AppColors.darkBackground,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      extensions: [industrial],
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: shape.copyWith(side: BorderSide(color: scheme.outlineVariant)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppDimensions.radius)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: shape)),
      dialogTheme: DialogThemeData(shape: shape),
    );
  }
}

extension IndustrialColorsX on BuildContext {
  IndustrialColors get industrial => Theme.of(this).extension<IndustrialColors>()!;
}
