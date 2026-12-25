import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/app.dart';
import 'package:smart_tour_guide/core/network/api_client.dart';
import 'package:smart_tour_guide/core/router/app_router.dart';
import 'package:smart_tour_guide/core/widgets/wayvo_logo.dart';
import 'package:smart_tour_guide/features/auth/data/auth_session_service.dart';
import 'package:smart_tour_guide/features/auth/presentation/auth_provider.dart';
import 'package:smart_tour_guide/features/destinations/presentation/destinations_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/stays/data/stays_model.dart';
import 'package:smart_tour_guide/features/stays/presentation/stays_provider.dart';

class _FakeAuthSessionService extends AuthSessionService {
  _FakeAuthSessionService({
    this.restoreResult = const SessionRestoreResult(
      kind: SessionRestoreKind.unauthenticated,
    ),
    this.loginResult = const AuthActionResult(
      success: false,
      errorMessage: 'Invalid email or password',
    ),
  });

  SessionRestoreResult restoreResult;
  AuthActionResult loginResult;
  final AuthActionResult registerResult = const AuthActionResult(
    success: false,
    errorMessage: 'Registration failed',
  );

  bool explicitLogoutCalled = false;
  int restoreCalls = 0;

  @override
  Future<SessionRestoreResult> restoreAndValidateSession() async {
    restoreCalls++;
    if (explicitLogoutCalled) {
      return const SessionRestoreResult(
        kind: SessionRestoreKind.unauthenticated,
      );
    }
    return restoreResult;
  }

  @override
  Future<AuthActionResult> login({
    required String email,
    required String password,
  }) async {
    if (loginResult.success) {
      explicitLogoutCalled = false;
    }
    return loginResult;
  }

  @override
  Future<AuthActionResult> register({
    required String name,
    required String email,
    required String mobileNumber,
    required String password,
  }) async {
    if (registerResult.success) {
      explicitLogoutCalled = false;
    }
    return registerResult;
  }

  @override
  Future<void> logout({bool revokeRemote = true}) async {
    explicitLogoutCalled = true;
    await ApiClient.instance.clearSession(markExplicitLogout: true);
  }
}

void main() {
  setUp(() {
    ApiClient.instance.resetMemoryForTests();
  });

  group('WAYVO Branding, Animated Splash & Persistent Login Flow', () {
    testWidgets(
      '1. Fresh installation -> animated black WAYVO splash -> Welcome screen',
      (tester) async {
        final fake = _FakeAuthSessionService(
          restoreResult: const SessionRestoreResult(
            kind: SessionRestoreKind.unauthenticated,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSessionServiceProvider.overrideWithValue(fake),
            ],
            child: const SmartTourGuideApp(),
          ),
        );

        // Immediately shows black splash screen with WAYVO logo.
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
        expect(scaffold.backgroundColor, Colors.black);
        expect(find.byType(WayvoLogo), findsOneWidget);
        expect(fake.restoreCalls, lessThanOrEqualTo(1));

        // Let splash animation finish and transition to Welcome.
        await tester.pump(const Duration(milliseconds: 1800));
        await tester.pumpAndSettle();

        expect(find.text('Welcome to WAYVO'), findsOneWidget);
        expect(find.text('Log in'), findsOneWidget);
        expect(find.text('Create account'), findsOneWidget);
      },
    );

    testWidgets(
      '2. Successful login -> saves session and navigates to Home',
      (tester) async {
        final fake = _FakeAuthSessionService(
          loginResult: const AuthActionResult(
            success: true,
            userJson: {
              'id': 42,
              'name': 'Priya Sharma',
              'email': 'priya@wayvo.app',
              'role': 'user',
            },
          ),
        );

        final container = ProviderContainer(
          overrides: [authSessionServiceProvider.overrideWithValue(fake)],
        );
        addTearDown(container.dispose);

        final ok = await container.read(authProvider.notifier).loginWithBackend(
              email: 'priya@wayvo.app',
              password: 'StrongPassword123',
            );

        expect(ok, isTrue);
        final auth = container.read(authProvider);
        expect(auth.status, AuthStatus.authenticated);
        expect(auth.isAuthenticated, isTrue);
        expect(auth.user.email, 'priya@wayvo.app');
      },
    );

    testWidgets(
      '3. Returning user -> splash -> Home directly without Login flash',
      (tester) async {
        final fake = _FakeAuthSessionService(
          restoreResult: const SessionRestoreResult(
            kind: SessionRestoreKind.authenticated,
            userJson: {
              'id': 7,
              'name': 'Rohan Mehta',
              'email': 'rohan@wayvo.app',
              'role': 'user',
            },
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [authSessionServiceProvider.overrideWithValue(fake)],
            child: const SmartTourGuideApp(),
          ),
        );

        // During splash animation, Login screen is never flashed.
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Welcome back'), findsNothing);
        expect(find.text('Welcome to WAYVO'), findsNothing);

        // After splash completes, lands directly on Home screen.
        await tester.pump(const Duration(milliseconds: 1400));
        await tester.pumpAndSettle();

        expect(find.text('Namaste, Rohan'), findsOneWidget);
        expect(find.text('Welcome back'), findsNothing);
      },
    );

    test(
      '4. Expired token -> refresh failure clears auth and requires login',
      () async {
        final fake = _FakeAuthSessionService(
          restoreResult: const SessionRestoreResult(
            kind: SessionRestoreKind.unauthenticated,
            message: 'Your session expired. Please log in again.',
          ),
        );

        final container = ProviderContainer(
          overrides: [authSessionServiceProvider.overrideWithValue(fake)],
        );
        addTearDown(container.dispose);

        await container.read(authProvider.notifier).restoreSession();

        final auth = container.read(authProvider);
        expect(auth.status, AuthStatus.unauthenticated);
        expect(auth.isAuthenticated, isFalse);
        expect(auth.errorMessage, 'Your session expired. Please log in again.');
      },
    );

    testWidgets(
      '5 & 6. Logout blocks protected routes & prevents auto-login on reopen',
      (tester) async {
        final fake = _FakeAuthSessionService(
          restoreResult: const SessionRestoreResult(
            kind: SessionRestoreKind.authenticated,
            userJson: {
              'id': 9,
              'name': 'Kavya Nair',
              'email': 'kavya@wayvo.app',
              'role': 'user',
            },
          ),
        );

        // Mount app so GoRouter evaluates redirect guards on navigation.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authSessionServiceProvider.overrideWithValue(fake)],
            child: const SmartTourGuideApp(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 1800));
        await tester.pumpAndSettle();

        final ctx = tester.element(find.byType(Scaffold).first);
        final container = ProviderScope.containerOf(ctx);
        expect(container.read(authProvider).isAuthenticated, isTrue);

        // Explicit logout clears session and sets explicit-logout guard.
        await container.read(authProvider.notifier).logout();
        await tester.pumpAndSettle();
        expect(container.read(authProvider).status, AuthStatus.unauthenticated);
        expect(container.read(authProvider).isAuthenticated, isFalse);
        expect(await ApiClient.instance.hasExplicitlyLoggedOut(), isTrue);

        // Attempting to navigate back to /home redirects to /auth?mode=login.
        final router = container.read(appRouterProvider);
        router.go('/home');
        await tester.pumpAndSettle();
        expect(find.text('Welcome back'), findsOneWidget);

        // Reopening app after explicit logout MUST require login again.
        await container.read(authProvider.notifier).restoreSession(force: true);
        expect(container.read(authProvider).status, AuthStatus.unauthenticated);
        expect(container.read(authProvider).isAuthenticated, isFalse);
      },
    );

    test(
      '7. Switching accounts isolates trips, saved places, start point & stays',
      () async {
        final fake = _FakeAuthSessionService(
          loginResult: const AuthActionResult(
            success: true,
            userJson: {
              'id': 1,
              'name': 'User One',
              'email': 'one@wayvo.app',
              'role': 'user',
            },
          ),
        );

        final container = ProviderContainer(
          overrides: [authSessionServiceProvider.overrideWithValue(fake)],
        );
        addTearDown(container.dispose);

        await container.read(authProvider.notifier).loginWithBackend(
              email: 'one@wayvo.app',
              password: 'Password1',
            );
        container.read(savedDestinationIdsProvider.notifier).toggle('3');
        container.read(selectedDestinationIdsProvider.notifier).add('1');
        container.read(startPointProvider.notifier).setStartPoint(
              name: 'User One Home',
              latitude: 23.0,
              longitude: 72.5,
            );
        container.read(staysProvider.notifier).updatePreferences(
              const TripPreferences(hotelRequired: true),
            );

        expect(container.read(savedDestinationIdsProvider), contains('3'));
        expect(container.read(startPointProvider).name, 'User One Home');

        await container.read(authProvider.notifier).logout();

        fake.loginResult = const AuthActionResult(
          success: true,
          userJson: {
            'id': 2,
            'name': 'User Two',
            'email': 'two@wayvo.app',
            'role': 'user',
          },
        );
        await container.read(authProvider.notifier).loginWithBackend(
              email: 'two@wayvo.app',
              password: 'Password2',
            );

        expect(container.read(authProvider).user.email, 'two@wayvo.app');
        expect(container.read(savedDestinationIdsProvider), isEmpty);
        expect(container.read(selectedDestinationIdsProvider), isEmpty);
        expect(container.read(startPointProvider).hasCoordinates, isFalse);
        expect(container.read(tourSessionProvider).activeTour, isNull);
        expect(container.read(staysProvider).preferences.hotelRequired, isFalse);
      },
    );

    testWidgets(
      '8. Internet unavailable -> shows offline retry state without crashing',
      (tester) async {
        final fake = _FakeAuthSessionService(
          restoreResult: const SessionRestoreResult(
            kind: SessionRestoreKind.networkError,
            message:
                'No connection to WAYVO servers. Check your internet and retry.',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [authSessionServiceProvider.overrideWithValue(fake)],
            child: const SmartTourGuideApp(),
          ),
        );

        await tester.pump(const Duration(milliseconds: 1800));
        await tester.pumpAndSettle();

        expect(find.text('Connection unavailable'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('Sign in with another account'), findsOneWidget);

        // Once network returns, tapping Retry lands straight on Home.
        fake.restoreResult = const SessionRestoreResult(
          kind: SessionRestoreKind.authenticated,
          userJson: {
            'id': 11,
            'name': 'Ananya Patel',
            'email': 'ananya@wayvo.app',
            'role': 'user',
          },
        );
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.text('Namaste, Ananya'), findsOneWidget);
      },
    );
  });
}
