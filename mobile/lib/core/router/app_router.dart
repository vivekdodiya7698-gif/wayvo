import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../features/auth/presentation/auth_provider.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/onboarding_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/destinations/presentation/destination_details_screen.dart';
import '../../features/destinations/presentation/explore_india_screen.dart';
import '../../features/destinations/presentation/home_screen.dart';
import '../../features/destinations/presentation/india_map_screen.dart';
import '../../features/planner/presentation/arrival_screen.dart';
import '../../features/planner/presentation/live_map_screen.dart';
import '../../features/planner/presentation/live_navigation_screen.dart';
import '../../features/planner/presentation/my_trips_screen.dart';
import '../../features/planner/presentation/nearby_places_screen.dart';
import '../../features/planner/presentation/plan_tour_screen.dart';
import '../../features/planner/presentation/safe_alternatives_screen.dart';
import '../../features/planner/presentation/skip_stop_screen.dart';
import '../../features/planner/presentation/tour_summary_screen.dart';
import '../../features/privacy/presentation/permissions_intro_screen.dart';
import '../../features/privacy/presentation/permissions_privacy_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/weather/presentation/weather_alert_testing_screen.dart';
import '../../features/weather/presentation/weather_details_screen.dart';
import '../../shared/widgets/main_shell_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

const Set<String> _publicPaths = {
  '/',
  '/welcome',
  '/onboarding',
  '/auth',
};

CustomTransitionPage<void> _fadePage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 280),
    transitionsBuilder: (context, animation, secondaryAnimation, widget) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ),
        child: widget,
      );
    },
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();

  // Only re-evaluate redirects on meaningful auth status changes — never recreate
  // the GoRouter instance (prevents navigation flicker and preserves tab state).
  ref.listen<AuthState>(authProvider, (prev, next) {
    if (prev?.status != next.status ||
        prev?.isAuthenticated != next.isAuthenticated ||
        prev?.isGuest != next.isGuest) {
      refreshNotifier.refresh();
    }
  });

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final location = state.matchedLocation;
      final isPublic = _publicPaths.contains(location);
      final hasAccess = auth.isAuthenticated || auth.isGuest;

      // Never flicker Login while splash is validating a saved session.
      if (auth.status == AuthStatus.checking) {
        return location == '/' ? null : '/';
      }

      // Block access to authenticated screens when logged out or session expired.
      if (!hasAccess && !isPublic) {
        if (auth.status == AuthStatus.networkError) {
          return '/';
        }
        return '/auth?mode=login';
      }

      // If an authenticated user hits /welcome or /auth, send straight to Home.
      if (auth.status == AuthStatus.authenticated &&
          (location == '/welcome' || location == '/auth')) {
        return '/home';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => _fadePage(state, const SplashScreen()),
      ),
      GoRoute(
        path: '/welcome',
        pageBuilder: (context, state) => _fadePage(state, const WelcomeScreen()),
      ),
      GoRoute(
        path: '/onboarding',
        pageBuilder: (context, state) =>
            _fadePage(state, const OnboardingScreen()),
      ),
      GoRoute(
        path: '/auth',
        pageBuilder: (context, state) {
          final isRegister = state.uri.queryParameters['mode'] == 'register';
          return _fadePage(state, AuthScreen(initialRegister: isRegister));
        },
      ),
      GoRoute(
        path: '/permissions-intro',
        builder: (context, state) => const PermissionsIntroScreen(),
      ),
      GoRoute(
        path: '/privacy-settings',
        builder: (context, state) => const PermissionsPrivacyScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShellScreen(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (context, state) => const ExploreIndiaScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/plan',
                builder: (context, state) => const PlanTourScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/trips',
                builder: (context, state) => const MyTripsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/live-map',
        builder: (context, state) => const LiveMapScreen(),
      ),
      GoRoute(
        path: '/navigation',
        builder: (context, state) => const LiveNavigationScreen(),
      ),
      GoRoute(
        path: '/arrival',
        builder: (context, state) => const ArrivalScreen(),
      ),
      GoRoute(
        path: '/skip-stop/:stopId',
        builder: (context, state) => SkipStopScreen(
          stopId: state.pathParameters['stopId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/destination/:id',
        builder: (context, state) => DestinationDetailsScreen(
          destinationId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/weather/coords',
        builder: (context, state) => WeatherDetailsScreen(
          latitude: double.tryParse(state.uri.queryParameters['lat'] ?? ''),
          longitude: double.tryParse(
            state.uri.queryParameters['lon'] ??
                state.uri.queryParameters['lng'] ??
                '',
          ),
          placeName: state.uri.queryParameters['name'],
        ),
      ),
      GoRoute(
        path: '/weather-testing',
        builder: (context, state) => WeatherAlertTestingScreen(
          initialLocationName: state.uri.queryParameters['name'],
          latitude: double.tryParse(state.uri.queryParameters['lat'] ?? ''),
          longitude: double.tryParse(
            state.uri.queryParameters['lon'] ??
                state.uri.queryParameters['lng'] ??
                '',
          ),
        ),
      ),
      GoRoute(
        path: '/weather/:id',
        builder: (context, state) => WeatherDetailsScreen(
          destinationId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/tour-summary',
        builder: (context, state) => TourSummaryScreen(
          tourId: state.uri.queryParameters['tourId'],
        ),
      ),
      GoRoute(
        path: '/india-map',
        builder: (context, state) => const IndiaMapScreen(),
      ),
      GoRoute(
        path: '/nearby',
        builder: (context, state) {
          final lat = double.tryParse(state.uri.queryParameters['lat'] ?? '');
          final lng = double.tryParse(state.uri.queryParameters['lng'] ?? '');
          final name = state.uri.queryParameters['name'];
          final routeMode = state.uri.queryParameters['mode'] == 'route';
          return NearbyPlacesScreen(
            lat: lat,
            lng: lng,
            locationLabel: name,
            routeRestaurantsMode: routeMode,
          );
        },
      ),
      GoRoute(
        path: '/alternatives/:stopId',
        builder: (context, state) => SafeAlternativesScreen(
          stopId: state.pathParameters['stopId'] ?? '',
        ),
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });

  return router;
});
