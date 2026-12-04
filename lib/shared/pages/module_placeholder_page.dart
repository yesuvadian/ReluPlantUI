// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

/// Stands in for a feature screen until its phase is built. Shows the module name so navigation can be verified.
class ModulePlaceholderPage extends StatelessWidget {
  const ModulePlaceholderPage({super.key, required this.name, required this.route});

  final String name;
  final String route;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(name, key: const Key('page-title'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(route, style: theme.textTheme.bodySmall),
      ]),
    );
  }
}
