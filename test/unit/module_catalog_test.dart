// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/navigation/module_catalog.dart';
import 'package:relu_plant/app/navigation/nav_module.dart';

import '../support/fixtures.dart';

void main() {
  group('ModuleCatalog (mock)', () {
    test('every module the real API returns maps to a route', () {
      for (final m in [...platformModules, ...orgModules]) {
        expect(ModuleCatalog.of(m.code), isNotNull, reason: m.code);
      }
    });

    test('menu keeps the backend order and the home module comes first', () {
      final menu = ModuleCatalog.menu(platformModules);
      expect(menu.first.code, 'SUPER_ADMIN_DASHBOARD');
      expect(menu.map((i) => i.code).toList(), platformModules.map((m) => m.code).toList());
      expect(menu.first.route, '/admin/dashboard');
    });

    test('dashboard modules show the short label Dashboard but keep the full title', () {
      final first = ModuleCatalog.menu(orgModules).first;
      expect(first.label, 'Dashboard');
      expect(first.title, 'Org Admin Dashboard');
      expect(ModuleCatalog.menu(orgModules)[1].label, 'Devices');
    });

    test('organization menu uses organization routes', () {
      final menu = ModuleCatalog.menu(orgModules);
      expect(menu.first.route, '/org/dashboard');
      expect(menu.any((i) => i.route.startsWith('/admin')), isFalse);
    });

    test('unknown module codes are ignored, not fatal', () {
      final modules = [
        ...orgModules,
        NavModule.fromJson({'code': 'FUTURE_ADDON', 'name': 'Future', 'kind': 'SCREEN', 'scope': 'ORGANIZATION'}),
      ];
      expect(ModuleCatalog.menu(modules).length, orgModules.length);
      expect(ModuleCatalog.allowedRoutes(modules).contains('/future'), isFalse);
    });

    test('modules with is_menu false open from links but stay out of the menu', () {
      final hidden = NavModule.fromJson({'code': 'ORG_REPORTS', 'name': 'Reports', 'is_menu': false});
      expect(ModuleCatalog.menu([hidden]), isEmpty);
      expect(ModuleCatalog.allowedRoutes([hidden]), contains('/org/reports'));
    });

    test('the four organization dashboards share one route', () {
      final routes = {
        for (final c in ['ORG_ADMIN_DASHBOARD', 'OPERATOR_DASHBOARD', 'MAINTENANCE_DASHBOARD', 'VIEWER_DASHBOARD'])
          ModuleCatalog.of(c)!.route
      };
      expect(routes, {'/org/dashboard'});
    });

    test('NavModule.fromJson tolerates missing optional fields', () {
      final m = NavModule.fromJson({'code': 'X'});
      expect(m.name, 'X');
      expect(m.isMenu, isTrue);
      expect(m.isDashboard, isFalse);
    });
  });
}
