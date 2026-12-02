import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/authentication/presentation/login_page.dart';
import '../../features/dashboard/presentation/home_page.dart';
import '../../shared/pages/not_found_page.dart';
import '../session/session_controller.dart';

/// Route names. The menu itself comes from `GET /me/navigation` (backend-driven navigation, section 4.1).
abstract final class Routes {
  static const login = '/login';
  static const home = '/';
}

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionProvider);
  return GoRouter(
    initialLocation: Routes.home,
    redirect: (context, state) {
      final signedIn = session.isSignedIn;
      final atLogin = state.matchedLocation == Routes.login;
      if (!signedIn && !atLogin) return Routes.login;
      if (signedIn && atLogin) return Routes.home;
      return null;
    },
    routes: [
      GoRoute(path: Routes.login, builder: (context, state) => const LoginPage()),
      GoRoute(path: Routes.home, builder: (context, state) => const HomePage()),
    ],
    errorBuilder: (context, state) => const NotFoundPage(),
  );
});
