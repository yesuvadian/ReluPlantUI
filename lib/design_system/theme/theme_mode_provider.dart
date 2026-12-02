import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Light / dark / system preference (section 5.3). F08 persists it with shared_preferences.
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);
