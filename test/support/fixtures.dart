// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:relu_plant/app/navigation/nav_module.dart';
import 'package:relu_plant/app/navigation/role_info.dart';

Map<String, Object?> _m(String code, String name, String kind, String scope, {bool menu = true}) =>
    {'code': code, 'name': name, 'kind': kind, 'scope': scope, 'module_class': 'CORE', 'is_menu': menu};

/// The modules the real API returned at sign-in for dev.author@demo.local (SUPER_ADMIN).
final platformModulesJson = [
  _m('SUPER_ADMIN_DASHBOARD', 'Super Admin Dashboard', 'DASHBOARD', 'PLATFORM'),
  _m('ORGANIZATIONS', 'Organizations', 'SCREEN', 'PLATFORM'),
  _m('USERS', 'Users', 'SCREEN', 'PLATFORM'),
  _m('DEVICE_CATALOG', 'Device types and hardware', 'SCREEN', 'PLATFORM'),
  _m('DEVICES', 'All devices', 'SCREEN', 'PLATFORM'),
  _m('RULES', 'Rules', 'SCREEN', 'PLATFORM'),
  _m('NOTIFICATION_SETUP', 'Notification setup', 'SCREEN', 'PLATFORM'),
  _m('PLATFORM_HEALTH', 'Platform health', 'SCREEN', 'PLATFORM'),
  _m('AUDIT', 'Audit trail', 'SCREEN', 'PLATFORM'),
  _m('INBOX', 'Notifications', 'SCREEN', 'ANY'),
  _m('PROFILE', 'Profile', 'SCREEN', 'ANY'),
];

/// The modules the real API returned for dev.orgadmin@demo.local (ORG_ADMIN).
final orgModulesJson = [
  _m('ORG_ADMIN_DASHBOARD', 'Org Admin Dashboard', 'DASHBOARD', 'ORGANIZATION'),
  _m('ORG_DEVICES', 'Devices', 'SCREEN', 'ORGANIZATION'),
  _m('ORG_ALERTS', 'Alerts', 'SCREEN', 'ORGANIZATION'),
  _m('ORG_HEALTH', 'Health', 'SCREEN', 'ORGANIZATION'),
  _m('ORG_MAINTENANCE', 'Maintenance', 'SCREEN', 'ORGANIZATION'),
  _m('ORG_REPORTS', 'Reports', 'SCREEN', 'ORGANIZATION'),
  _m('ORG_USERS', 'Users', 'SCREEN', 'ORGANIZATION'),
  _m('INBOX', 'Notifications', 'SCREEN', 'ANY'),
  _m('PROFILE', 'Profile', 'SCREEN', 'ANY'),
];

List<NavModule> modulesOf(List<Map<String, Object?>> json) => [for (final m in json) NavModule.fromJson(m)];
final platformModules = modulesOf(platformModulesJson.cast());
final orgModules = modulesOf(orgModulesJson.cast());

const adminRolesJson = [
  {'role': 'SUPER_ADMIN', 'scope': 'PLATFORM', 'home_module': 'SUPER_ADMIN_DASHBOARD'},
];
const orgRolesJson = [
  {'role': 'ORG_ADMIN', 'scope': 'ORGANIZATION', 'home_module': 'ORG_ADMIN_DASHBOARD'},
];

/// A user holding two roles, to exercise the role switcher.
const twoRolesJson = [
  {'role': 'ORG_ADMIN', 'scope': 'ORGANIZATION', 'home_module': 'ORG_ADMIN_DASHBOARD'},
  {'role': 'MAINTENANCE_ENGINEER', 'scope': 'ORGANIZATION', 'home_module': 'MAINTENANCE_DASHBOARD'},
];

List<RoleInfo> rolesOf(List<Map<String, Object?>> json) => [for (final r in json) RoleInfo.fromJson(r)];

const orgPrivileges = {'INBOX.VIEW', 'ORG_ALERTS.VIEW', 'ORG_ALERTS.ACKNOWLEDGE', 'ORG_ALERTS.RESOLVE', 'ORG_USERS.MANAGE'};
const viewerPrivileges = {'INBOX.VIEW', 'ORG_ALERTS.VIEW'};
