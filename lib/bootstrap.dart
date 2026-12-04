import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/config/app_config.dart';
import 'infrastructure/storage/token_store.dart';

/// Starts the application: bindings, API configuration, then the provider scope around the app.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = await AppConfig.load();
  runApp(ProviderScope(
    overrides: [
      appConfigProvider.overrideWithValue(config),
      // Browser storage is not secure (section 8): on web the refresh token stays in memory.
      tokenStoreProvider.overrideWithValue(kIsWeb ? MemoryTokenStore() : SecureTokenStore()),
    ],
    child: const ReluPlantApp(),
  ));
}
