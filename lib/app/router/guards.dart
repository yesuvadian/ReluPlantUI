// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import '../session/session_controller.dart';

/// Route names. The menu itself comes from the backend (`modules` in the sign-in response, section 4.1).
abstract final class Routes {
  static const login = '/login';
  static const home = '/';
  static const changePassword = '/change-password';
}

/// Decides where a navigation goes. Pure, so every rule is unit-tested without widgets.
/// Returns null to allow the navigation, or the route to redirect to.
///
/// Order matters: signed-out users see only sign-in; a pending forced password change blocks everything else
/// (the API answers 403 to everything but the change itself); then home redirects and module guards apply.
String? redirectFor({required SessionState session, required String location, required String Function(SessionState) homeRoute}) {
  if (!session.isSignedIn) return location == Routes.login ? null : Routes.login;
  if (session.passwordChangeRequired) return location == Routes.changePassword ? null : Routes.changePassword;
  if (location == Routes.changePassword || location == Routes.login || location == Routes.home) return homeRoute(session);
  return null;
}
