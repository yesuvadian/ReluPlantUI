// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design_system/layouts/adaptive_scaffold.dart';
import '../../design_system/layouts/components/role_switcher.dart';
import '../../features/authentication/presentation/change_password_page.dart';
import '../../features/authentication/presentation/login_page.dart';
import '../../features/alerts/presentation/alerts_page.dart';
import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/equipment/presentation/equipment_detail_page.dart';
import '../../features/health/presentation/health_page.dart';
import '../../features/equipment/presentation/equipment_list_page.dart';
import '../../features/notifications/presentation/critical_banner.dart';
import '../../features/notifications/presentation/inbox_controller.dart';
import '../../features/notifications/presentation/inbox_page.dart';
import '../../features/profile/presentation/my_settings_page.dart';
import '../../shared/pages/access_denied_page.dart';
import '../../shared/pages/module_placeholder_page.dart';
import '../../shared/pages/not_found_page.dart';
import '../navigation/module_catalog.dart';
import '../session/session_controller.dart';
import '../session/sign_out.dart';
import 'guards.dart';

export 'guards.dart' show Routes;

/// Where a signed-in user lands: the route of the backend's home module.
String homeRouteFor(SessionState session) {
  final home = session.homeModule == null ? null : ModuleCatalog.of(session.homeModule!);
  if (home != null) return home.route;
  final menu = ModuleCatalog.menu(session.modules);
  return menu.isEmpty ? Routes.login : menu.first.route;
}

/// Notifies go_router when the session changes, so one router instance lives for the whole run and keeps its
/// navigation state (a new router per session change would reset the route and could not be redirected cleanly).
class _SessionRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _SessionRefresh();
  ref.listen<SessionState>(sessionProvider, (_, __) => refresh.ping());
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: Routes.home,
    refreshListenable: refresh,
    redirect: (context, state) => redirectFor(
      session: ref.read(sessionProvider),
      location: state.matchedLocation,
      homeRoute: homeRouteFor,
    ),
    routes: [
      GoRoute(path: Routes.login, builder: (context, state) => const LoginPage()),
      GoRoute(path: Routes.changePassword, builder: (context, state) => const ChangePasswordPage()),
      ShellRoute(
        // Consumer, not ref.watch on the provider's own ref: watching here would rebuild the whole router on every
        // session change and reset the navigation state.
        builder: (context, state, child) => Consumer(builder: (context, ref, _) {
          final session = ref.watch(sessionProvider);
          final menu = ModuleCatalog.menu(session.modules);
          final route = state.matchedLocation;
          final current = menu.where((i) => i.route == route);
          return AdaptiveScaffold(
            items: menu,
            selectedRoute: route,
            title: current.isEmpty ? 'ReluPlant' : current.first.title,
            userLabel: session.email ?? '',
            contextLabel: session.isPlatform ? 'Platform' : 'Organization',
            headerActions: [
              RoleSwitcher(
                roles: session.roles,
                active: session.activeRole,
                onSelect: (role) {
                  ref.read(sessionProvider.notifier).switchRole(role.role);
                  context.go(homeRouteFor(ref.read(sessionProvider)));
                },
              ),
            ],
            onSelect: (item) => context.go(item.route),
            onSignOut: () => ref.read(signOutProvider)(),
            unreadByRoute: {'/inbox': ref.watch(inboxProvider.select((s) => s.unread))},
            body: _ShellBody(child: child),
          );
        }),
        routes: [
          GoRoute(
            path: '/org/equipment/:id',
            builder: (context, state) => Consumer(builder: (context, ref, _) {
              final session = ref.watch(sessionProvider);
              if (!ModuleCatalog.allowedRoutes(session.modules).contains('/org/equipment')) return const AccessDeniedPage();
              return EquipmentDetailPage(deviceId: state.pathParameters['id']!, onBack: () => context.go('/org/equipment'));
            }),
          ),
          for (final route in ModuleCatalog.routes)
            GoRoute(
              path: route,
              builder: (context, state) => Consumer(builder: (context, ref, _) {
                final session = ref.watch(sessionProvider);
                if (!ModuleCatalog.allowedRoutes(session.modules).contains(route)) return const AccessDeniedPage();
                if (route == '/org/dashboard') return DashboardPage(onOpenAlerts: ({severity}) => context.go(severity == null ? '/org/alerts' : '/org/alerts?severity=$severity'), onOpenEquipment: ({health}) => context.go(health == null ? '/org/equipment' : '/org/equipment?health=$health'));
                if (route == '/org/health') return HealthPage(onOpenDevice: (id) => context.go('/org/equipment/$id'));
                if (route == '/org/alerts') return AlertsPage(initialSeverity: state.uri.queryParameters['severity'], onOpenDevice: (id) => context.go('/org/equipment/$id'));
                if (route == '/org/equipment') return EquipmentListPage(initialHealth: state.uri.queryParameters['health'], onOpen: (row) => context.go('/org/equipment/${row.id}'));
                if (route == '/inbox') return InboxPage(onOpenAlert: (id) => context.go('/org/alerts'));
                if (route == '/profile') return const MySettingsPage();
                final item = ModuleCatalog.menu(session.modules).where((i) => i.route == route);
                return ModulePlaceholderPage(name: item.isEmpty ? route : item.first.title, route: route);
              }),
            ),
        ],
      ),
    ],
    errorBuilder: (context, state) => const NotFoundPage(),
  );
});

/// The shell body: the persistent critical banner above the page, and the inbox socket tied to the session.
class _ShellBody extends ConsumerStatefulWidget {
  const _ShellBody({required this.child});
  final Widget child;

  @override
  ConsumerState<_ShellBody> createState() => _ShellBodyState();
}

class _ShellBodyState extends ConsumerState<_ShellBody> {
  @override
  void initState() {
    super.initState();
    // One socket per session: started when the shell first appears, stopped by the controller on sign-out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(inboxAutoStartProvider)) ref.read(inboxProvider.notifier).start();
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    return Column(children: [
      CriticalAlertBanner(
        canAcknowledge: session.can('ORG_ALERTS.ACKNOWLEDGE'),
        onOpen: (item) {
          ref.read(inboxProvider.notifier).markRead(item.deliveryId);
          GoRouter.of(context).go(item.isAlert && !session.isPlatform ? '/org/alerts' : '/inbox');
        },
      ),
      Expanded(child: widget.child),
    ]);
  }
}
