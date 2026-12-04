// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.

/// Width classes from section 4. Layouts use available width, never device identification.
enum ScreenClass {
  /// Under 600: bottom navigation and drawer.
  mobile,

  /// 600 to 1023: navigation rail.
  tablet,

  /// 1024 to 1439: persistent sidebar.
  desktop,

  /// 1440 and above: sidebar with an expanded workspace.
  wide;

  static const double tabletMin = 600;
  static const double desktopMin = 1024;
  static const double wideMin = 1440;

  static ScreenClass of(double width) {
    if (width >= wideMin) return ScreenClass.wide;
    if (width >= desktopMin) return ScreenClass.desktop;
    if (width >= tabletMin) return ScreenClass.tablet;
    return ScreenClass.mobile;
  }

  bool get usesSidebar => this == desktop || this == wide;
  bool get usesRail => this == tablet;
  bool get usesBottomBar => this == mobile;
}
