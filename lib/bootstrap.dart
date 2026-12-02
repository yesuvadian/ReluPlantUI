import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/config/app_config.dart';

/// Starts the application: bindings, API configuration, then the provider scope around the app.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = await AppConfig.load();
  runApp(ProviderScope(
    overrides: [appConfigProvider.overrideWithValue(config)],
    child: const ReluPlantApp(),
  ));
}
