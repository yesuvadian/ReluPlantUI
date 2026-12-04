// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/app.dart';
import 'package:relu_plant/app/config/app_config.dart';
import 'package:dio/dio.dart';
import 'package:relu_plant/app/navigation/nav_module.dart';
import 'package:relu_plant/app/navigation/role_info.dart';
import 'package:relu_plant/features/alerts/presentation/alerts_controller.dart';
import 'package:relu_plant/features/dashboard/presentation/dashboard_controller.dart';
import 'package:relu_plant/features/health/presentation/health_controller.dart';
import 'package:relu_plant/features/equipment/presentation/equipment_detail_controller.dart';
import 'package:relu_plant/features/notifications/presentation/inbox_controller.dart';
import 'package:relu_plant/infrastructure/api/api_client.dart';
import 'package:relu_plant/app/session/session_controller.dart';
import 'package:relu_plant/design_system/theme/theme_mode_provider.dart';

/// Pumps the full app already signed in with [modules], at a given logical [size].
Future<void> pumpShell(
  WidgetTester tester, {
  required List<NavModule> modules,
  required String home,
  required Size size,
  ThemeMode mode = ThemeMode.light,
  GlobalKey? boundary,
  String email = 'user@demo.local',
  List<RoleInfo> roles = const [],
  Set<String> privileges = const {},
  bool passwordChangeRequired = false,
  HttpClientAdapter? adapter,
  bool inbox = false,
  bool dashboard = false,
  bool equipment = false,
  bool alerts = false,
  bool health = false,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(overrides: [
    appConfigProvider.overrideWithValue(AppConfig.fromMap(const {'environment': 'test'})),
    if (adapter != null) httpAdapterProvider.overrideWithValue(adapter),
    // Most shell tests are not about notifications: no socket, no timers.
    inboxAutoStartProvider.overrideWithValue(inbox),
    // Likewise for the dashboard: only dashboard tests load it.
    dashboardAutoLoadProvider.overrideWithValue(dashboard),
    equipmentAutoLoadProvider.overrideWithValue(equipment),
    alertsAutoLoadProvider.overrideWithValue(alerts),
    healthAutoLoadProvider.overrideWithValue(health),
    ...overrides,
  ]);
  addTearDown(container.dispose);
  container.read(themeModeProvider.notifier).set(mode);
  container.read(sessionProvider.notifier).signedIn(
        accessToken: 't',
        refreshToken: 'r',
        email: email,
        homeModule: home,
        modules: modules,
        roles: roles,
        privileges: privileges,
        passwordChangeRequired: passwordChangeRequired,
      );
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: RepaintBoundary(key: boundary ?? GlobalKey(), child: const ReluPlantApp()),
  ));
  await tester.pumpAndSettle();
}

const phone = Size(390, 844);
const tablet = Size(800, 1024);
const desktop = Size(1280, 800);
const wide = Size(1600, 900);
