// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// One module from the sign-in response or GET /me/navigation (section 4.1). The list arrives in display order.
class NavModule {
  const NavModule({
    required this.code,
    required this.name,
    required this.kind,
    required this.scope,
    required this.moduleClass,
    required this.isMenu,
  });

  factory NavModule.fromJson(Map<String, dynamic> json) => NavModule(
        code: json['code'] as String,
        name: json['name'] as String? ?? json['code'] as String,
        kind: json['kind'] as String? ?? 'SCREEN',
        scope: json['scope'] as String? ?? 'ANY',
        moduleClass: json['module_class'] as String? ?? 'CORE',
        isMenu: json['is_menu'] as bool? ?? true,
      );

  final String code;
  final String name;

  /// DASHBOARD or SCREEN.
  final String kind;

  /// PLATFORM, ORGANIZATION or ANY.
  final String scope;
  final String moduleClass;
  final bool isMenu;

  bool get isDashboard => kind == 'DASHBOARD';
}
