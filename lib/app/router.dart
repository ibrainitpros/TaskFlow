import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/sign_in_page.dart';
import '../features/shell/app_shell.dart';

GoRouter createAppRouter({
  required Listenable refreshListenable,
  required bool Function() isAuthenticated,
  required bool Function() isAuthLoading,
}) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final onSignIn = state.matchedLocation == '/sign-in';

      if (isAuthLoading()) {
        return onSignIn ? null : '/sign-in';
      }

      final signedIn = isAuthenticated();

      if (!signedIn && !onSignIn) return '/sign-in';
      if (signedIn && onSignIn) return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => const SignInPage(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => const AppShell(),
      ),
    ],
  );
}
