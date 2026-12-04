// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:relu_plant/app/config/app_config.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';
import 'package:relu_plant/infrastructure/api/token_refresher.dart';
import 'package:relu_plant/infrastructure/storage/token_store.dart';

import 'scripted_adapter.dart';

/// The production providers (session, refresher, interceptor chain) over one scripted network adapter.
/// Both the API client and the refresh client share [adapter], so a test sees every request in order.
class Rig {
  Rig(this.adapter, {TokenStore? store}) : store = store ?? MemoryTokenStore() {
    container = ProviderContainer(overrides: [
      appConfigProvider.overrideWithValue(AppConfig.fromMap(const {'api_base_url': 'http://test.local'})),
      tokenStoreProvider.overrideWithValue(this.store),
      httpAdapterProvider.overrideWithValue(adapter),
    ]);
  }

  final ScriptedAdapter adapter;
  final TokenStore store;
  late final ProviderContainer container;

  Dio get dio => container.read(dioProvider);
  SessionState get session => container.read(sessionProvider);
  TokenRefresher get refresher => container.read(tokenRefresherProvider);

  void signIn({String access = 'access-1', String refresh = 'refresh-1', int expiresIn = 900}) =>
      container.read(sessionProvider.notifier).signedIn(
          accessToken: access, refreshToken: refresh, expiresInSeconds: expiresIn, email: 'a@b.c');

  void dispose() => container.dispose();
}
