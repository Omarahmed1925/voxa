import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/splash_gate.dart';
import 'package:voxa/presentation/screens/ai_consent_screen.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/presentation/screens/gallery_screen.dart';
import 'package:voxa/presentation/screens/profile_screen.dart';
import 'package:voxa/presentation/screens/home_screen.dart';
import 'package:voxa/presentation/screens/login_screen.dart';
import 'package:voxa/presentation/screens/register_screen.dart';
import 'package:voxa/presentation/screens/splash_screen.dart';
import 'package:voxa/presentation/screens/talk/talk_screen.dart';

/// Where [auth] allows the user to be, given the current [location]:
/// `null` to stay, otherwise the path to go to.
///
/// Spec 012: while the splash animation runs ([splashReleased] false), a
/// known auth state waits on the splash, so the hand-off happens at
/// max(animation end, session ready). Nothing else changes.
String? authRedirect(
  AuthState auth,
  String location, {
  bool splashReleased = true,
}) {
  if (!splashReleased && location == AppRoutes.splash) return null;
  switch (auth) {
    case AuthUnknown():
      return location == AppRoutes.splash ? null : AppRoutes.splash;
    case Unauthenticated():
      return location == AppRoutes.splash ||
              location == AppRoutes.home ||
              location == AppRoutes.gallery ||
              location == AppRoutes.profile ||
              location == AppRoutes.aiConsent ||
              location.startsWith('/chat/')
          ? AppRoutes.login
          : null;
    case Authenticated(:final user):
      if (location == AppRoutes.splash ||
          location == AppRoutes.login ||
          location == AppRoutes.register) {
        return AppRoutes.home;
      }
      // Every AI request starts in a chat (typed, voice and images), so the
      // chat is where consent is asked (Apple 5.1.2(i)). The server refuses
      // AI requests without it too.
      if (!user.aiConsent && location.startsWith('/chat/')) {
        return AppRoutes.aiConsentPath(next: location);
      }
      return null;
  }
}

/// Only an in-app chat (or its Talk view) is followed after consent, never
/// another URL.
String? safeConsentNext(String? next) =>
    next != null && RegExp(r'^/chat/[^/?#]+(/talk)?$').hasMatch(next)
    ? next
    : null;

/// Pokes the router to re-run [authRedirect] when the auth state changes or
/// the splash releases.
class _AuthRefreshListenable extends ChangeNotifier {
  void authChanged() => notifyListeners();
}

// A provider (not a global) so each ProviderScope, including each test, gets a
// fresh router. Built once: the auth state is read in `redirect`, not watched
// here, because watching would recreate the router on every change.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefreshListenable();
  ref.listen<AuthState>(authStateProvider, (_, _) => refresh.authChanged());
  ref.listen<bool>(splashReleasedProvider, (_, _) => refresh.authChanged());

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(
      ref.read(authStateProvider),
      state.matchedLocation,
      splashReleased: ref.read(splashReleasedProvider),
    ),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.gallery,
        builder: (context, state) => const GalleryScreen(),
      ),
      GoRoute(
        path: AppRoutes.aiConsent,
        builder: (context, state) => AiConsentScreen(
          next: safeConsentNext(state.uri.queryParameters['next']),
        ),
      ),
      GoRoute(
        path: AppRoutes.chat,
        builder: (context, state) =>
            AssistantScreen(conversationId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: AppRoutes.talk,
            builder: (context, state) =>
                TalkScreen(conversationId: state.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
