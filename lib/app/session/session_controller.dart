// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../infrastructure/storage/token_store.dart';
import '../navigation/nav_module.dart';
import '../navigation/role_info.dart';

/// Signed-in state. The access token and the refresh token live in memory; only the refresh token is also
/// written to the [TokenStore] (secure storage on native). Nothing here is ever logged.
class SessionState {
  const SessionState({
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.email,
    this.name,
    this.homeModule,
    this.modules = const [],
    this.roles = const [],
    this.privileges = const {},
    this.activeRole,
    this.passwordChangeRequired = false,
  });

  final String? accessToken;
  final String? refreshToken;

  /// When the access token stops working (from `expires_in`).
  final DateTime? expiresAt;
  final String? email;

  /// Display name (My settings can change it).
  final String? name;
  final String? homeModule;
  final List<NavModule> modules;

  /// Every applicable role, for the role switcher. Switching changes the dashboard context, never authorization.
  final List<RoleInfo> roles;

  /// `MODULE.VIEW` for every module plus action privileges such as `ORG_ALERTS.ACKNOWLEDGE`. The backend enforces
  /// them; the app only uses them to show or hide buttons.
  final Set<String> privileges;

  /// The role whose dashboard is open now.
  final String? activeRole;

  /// While true the API answers 403 PASSWORD_CHANGE_REQUIRED to everything but the password change (F05-F06).
  final bool passwordChangeRequired;

  bool get isSignedIn => accessToken != null;

  /// Whether a button or action may be offered (for example `ORG_ALERTS.ACKNOWLEDGE`).
  bool can(String privilege) => privileges.contains(privilege);

  bool get hasSeveralRoles => roles.length > 1;

  /// Platform users get the Super Admin shell, organization users the organization shell.
  bool get isPlatform => modules.any((m) => m.scope == 'PLATFORM');

  SessionState copyWith({
    String? homeModule,
    List<NavModule>? modules,
    List<RoleInfo>? roles,
    Set<String>? privileges,
    String? activeRole,
    String? name,
    bool? passwordChangeRequired,
  }) =>
      SessionState(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: expiresAt,
        email: email,
        name: name ?? this.name,
        homeModule: homeModule ?? this.homeModule,
        modules: modules ?? this.modules,
        roles: roles ?? this.roles,
        privileges: privileges ?? this.privileges,
        activeRole: activeRole ?? this.activeRole,
        passwordChangeRequired: passwordChangeRequired ?? this.passwordChangeRequired,
      );

  /// True when the access token ends within [margin]; the app refreshes before this point (for example on resume).
  bool expiresWithin(Duration margin, {DateTime? now}) =>
      expiresAt != null && !(now ?? DateTime.now()).add(margin).isBefore(expiresAt!);
}

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() => const SessionState();

  /// Starts a session. [expiresInSeconds] is the API's `expires_in`.
  void signedIn({
    required String accessToken,
    required String email,
    String? refreshToken,
    int? expiresInSeconds,
    String? homeModule,
    List<NavModule> modules = const [],
    List<RoleInfo> roles = const [],
    Set<String> privileges = const {},
    bool passwordChangeRequired = false,
  }) {
    state = SessionState(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresInSeconds == null ? null : DateTime.now().add(Duration(seconds: expiresInSeconds)),
      email: email,
      homeModule: homeModule,
      modules: modules,
      roles: roles,
      privileges: privileges,
      activeRole: _roleOfHome(roles, homeModule),
      passwordChangeRequired: passwordChangeRequired,
    );
    if (refreshToken != null) ref.read(tokenStoreProvider).writeRefreshToken(refreshToken);
  }

  /// A refresh succeeded: new tokens, and the menu is rebuilt because modules can change between refreshes.
  void tokensRefreshed({
    required String accessToken,
    required String refreshToken,
    required int expiresInSeconds,
    String? homeModule,
    List<NavModule>? modules,
    List<RoleInfo>? roles,
    Set<String>? privileges,
    bool? passwordChangeRequired,
  }) {
    state = SessionState(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: DateTime.now().add(Duration(seconds: expiresInSeconds)),
      email: state.email,
      name: state.name,
      homeModule: homeModule ?? state.homeModule,
      modules: modules ?? state.modules,
      roles: roles ?? state.roles,
      privileges: privileges ?? state.privileges,
      activeRole: state.activeRole,
      passwordChangeRequired: passwordChangeRequired ?? state.passwordChangeRequired,
    );
    ref.read(tokenStoreProvider).writeRefreshToken(refreshToken);
  }

  /// The user changed their display name and the backend confirmed it.
  void nameChanged(String name) => state = state.copyWith(name: name);

  /// The backend answered 403 PASSWORD_CHANGE_REQUIRED: the router sends the user to the password change page.
  void requirePasswordChange() {
    if (!state.isSignedIn || state.passwordChangeRequired) return;
    state = state.copyWith(passwordChangeRequired: true);
  }

  /// The password was changed: normal navigation is allowed again, with the menu the server now returns.
  void passwordChanged({String? homeModule, List<NavModule>? modules, List<RoleInfo>? roles, Set<String>? privileges}) {
    state = state.copyWith(
      passwordChangeRequired: false,
      homeModule: homeModule,
      modules: modules,
      roles: roles,
      privileges: privileges,
      activeRole: homeModule == null ? null : _roleOfHome(roles ?? state.roles, homeModule),
    );
  }

  /// Role switcher: opens another role's dashboard. Modules and privileges stay as the server issued them.
  void switchRole(String role) {
    final match = state.roles.where((r) => r.role == role);
    if (match.isEmpty) return;
    state = state.copyWith(activeRole: role, homeModule: match.first.homeModule);
  }

  static String? _roleOfHome(List<RoleInfo> roles, String? home) {
    for (final r in roles) {
      if (r.homeModule == home) return r.role;
    }
    return roles.isEmpty ? null : roles.first.role;
  }

  /// Clears memory first (synchronously, so the UI leaves the shell at once), then stored tokens.
  Future<void> signOut() async {
    state = const SessionState();
    await ref.read(tokenStoreProvider).clear();
  }
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);
