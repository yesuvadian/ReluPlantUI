// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// One applicable role from the sign-in response, with its own home module (for the role switcher).
class RoleInfo {
  const RoleInfo({required this.role, required this.scope, required this.homeModule});

  factory RoleInfo.fromJson(Map<String, dynamic> json) => RoleInfo(
        role: json['role'] as String,
        scope: json['scope'] as String? ?? 'ORGANIZATION',
        homeModule: json['home_module'] as String?,
      );

  final String role;
  final String scope;
  final String? homeModule;

  /// "ORG_ADMIN" -> "Org Admin".
  String get label => role.split('_').map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase()).join(' ');
}
