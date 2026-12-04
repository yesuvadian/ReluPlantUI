// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Personal appearance (section 5.3): Light is the default; Dark and System are choices. Stored locally as a
/// non-sensitive preference; an invalid stored value falls back to Light; a storage failure never disrupts the app.
abstract final class ThemePreference {
  static const key = 'appearance.theme_mode';

  static ThemeMode parse(String? stored) => switch (stored) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };

  static String encode(ThemeMode mode) => mode.name;
}

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    _load();
    return ThemeMode.light;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final loaded = ThemePreference.parse(prefs.getString(ThemePreference.key));
      if (loaded != state) state = loaded;
    } catch (_) {
      // Storage unavailable: keep Light.
    }
  }

  /// Switches at once (no restart, no route change), then persists.
  Future<void> set(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(ThemePreference.key, ThemePreference.encode(mode));
    } catch (_) {
      // Not persisted this time; the choice still applies for the session.
    }
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);
