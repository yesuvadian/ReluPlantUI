// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// Spacing, radius and layout sizes (section 5 token table).
abstract final class AppDimensions {
  static const double radius = 12;
  static const double spacing = 16;
  static const double spacingSmall = 8;
  static const double sidebarExpanded = 248;
  static const double sidebarCollapsed = 72;
  static const double headerHeight = 64;
  static const double contentMaxWidth = 1440;
  static const double wideContentMaxWidth = 1800;

  /// A phone shows at most this many items in the bottom bar; the rest go into the drawer.
  static const int bottomBarMax = 5;
}
