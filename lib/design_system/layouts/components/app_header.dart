// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../../tokens/app_dimensions.dart';

/// Top bar: page title, a label for the organization (a label, never a dropdown: section 4.2), the user and sign-out.
class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const AppHeader({
    super.key,
    required this.title,
    required this.userLabel,
    required this.onSignOut,
    this.contextLabel,
    this.leading,
    this.actions = const [],
  });

  final String title;
  final String userLabel;
  final String? contextLabel;
  final VoidCallback onSignOut;
  final Widget? leading;

  /// Extra header buttons, such as the role switcher.
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(AppDimensions.headerHeight);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: Container(
        // Minimum, not fixed: larger text sizes grow the header instead of overflowing it.
        constraints: const BoxConstraints(minHeight: AppDimensions.headerHeight),
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spacing, vertical: 4),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant))),
        child: Row(
          children: [
            if (leading != null) leading!,
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleLarge),
                  if (contextLabel != null)
                    Text(contextLabel!, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            Flexible(
              child: Text(userLabel,
                  key: const Key('header-user'), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
            ),
            ...actions,
            IconButton(tooltip: 'Sign out', icon: const Icon(Icons.logout), onPressed: onSignOut),
          ],
        ),
      ),
    );
  }
}
