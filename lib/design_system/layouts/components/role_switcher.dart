// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../../../app/navigation/role_info.dart';

/// Switches the dashboard context between the roles the user holds. Shown only when there are several.
/// It changes the landing dashboard, never authorization: the token and privileges stay as the server issued them.
class RoleSwitcher extends StatelessWidget {
  const RoleSwitcher({super.key, required this.roles, required this.active, required this.onSelect});

  final List<RoleInfo> roles;
  final String? active;
  final ValueChanged<RoleInfo> onSelect;

  @override
  Widget build(BuildContext context) {
    if (roles.length < 2) return const SizedBox.shrink();
    final current = roles.where((r) => r.role == active);
    return PopupMenuButton<RoleInfo>(
      key: const Key('role-switcher'),
      tooltip: 'Switch role',
      icon: const Icon(Icons.swap_horiz),
      onSelected: onSelect,
      itemBuilder: (context) => [
        for (final r in roles)
          CheckedPopupMenuItem<RoleInfo>(
            key: Key('role-${r.role}'),
            value: r,
            checked: current.isNotEmpty && current.first.role == r.role,
            child: Text(r.label),
          ),
      ],
    );
  }
}
