import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/features/auth/presentation/auth_provider.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/destinations/presentation/home_screen.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/data/tour_repository.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';

Tour _buildTestTour({
  required String id,
  required TourStatus status,
  required String title,
  int totalDays = 2,
  int dayNo = 1,
  int completedStops = 1,
  bool riskyWeather = false,
}) {
  final dests = GujaratSampleData.destinations;
  final d1 = dests[0];
  final d2 = dests[1].copyWith(
    weather: dests[1].weather.copyWith(
          rainChance: riskyWeather ? 85 : 10,
          condition: riskyWeather ? 'Heavy Rain' : 'Clear',
        ),
  );
  return Tour(
    id: id,
    title: title,
    dateLabel: 'Today · $totalDays Days',
    status: status,
    totalKm: 240,
    totalMinutes: 270,
    totalDays: totalDays,
    backendTripId: 99,
    startedAt: status == TourStatus.planned ? null : DateTime(2026, 12, 21, 9),
    stops: [
      TourStop(
        id: 's1',
        destination: d1,
        seq: 1,
        dayNo: 1,
        etaLabel: 'Day 1 · 10:00 AM',
        driveKmFromPrev: 60,
        driveMinutesFromPrev: 75,
        status: completedStops >= 1 ? StopStatus.completed : StopStatus.upcoming,
      ),
      TourStop(
        id: 's2',
        destination: d2,
        seq: 2,
        dayNo: dayNo,
        etaLabel: 'Day $dayNo · 2:30 PM',
        driveKmFromPrev: 180,
        driveMinutesFromPrev: 195,
        status: completedStops >= 2 ? StopStatus.completed : StopStatus.upcoming,
      ),
    ],
  );
}

Widget _wrapHome(ProviderContainer container, {List<String>? pushedRoutes}) {
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: '/live-map',
        builder: (_, _) {
          pushedRoutes?.add('/live-map');
          return const Scaffold(body: Center(child: Text('LIVE_MAP_VIEW')));
        },
      ),
      GoRoute(
        path: '/tour-summary',
        builder: (_, _) {
          pushedRoutes?.add('/tour-summary');
          return const Scaffold(body: Center(child: Text('SUMMARY_VIEW')));
        },
      ),
      GoRoute(
        path: '/plan',
        builder: (_, _) => const Scaffold(body: Center(child: Text('PLAN_VIEW'))),
      ),
      GoRoute(
        path: '/explore',
        builder: (_, _) => const Scaffold(body: Center(child: Text('EXPLORE_VIEW'))),
      ),
      GoRoute(
        path: '/trips',
        builder: (_, _) => const Scaffold(body: Center(child: Text('TRIPS_VIEW'))),
      ),
      GoRoute(
        path: '/profile',
        builder: (_, _) => const Scaffold(body: Center(child: Text('PROFILE_VIEW'))),
      ),
    ],
  );

  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  group('WAYVO Conditional Resume Trip Feature', () {
    testWidgets(
      'hides Resume Trip card completely when user has no trip started',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(authProvider.notifier).login(
              email: 'alice@wayvo.app',
              name: 'Alice',
            );

        await tester.pumpWidget(_wrapHome(container));
        await tester.pumpAndSettle();

        expect(container.read(tourSessionProvider).resumableTrip, isNull);
        expect(find.text('Resume Trip'), findsNothing);
        expect(find.textContaining('Active Trip'), findsNothing);
        expect(find.textContaining('Paused Trip'), findsNothing);
      },
    );

    testWidgets(
      'hides Resume Trip card for planned, completed, and cancelled trips',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(authProvider.notifier).login(
              email: 'alice@wayvo.app',
              name: 'Alice',
            );

        // Planned trip (created, NOT started)
        container.read(tourSessionProvider.notifier).setDirectTour(
              _buildTestTour(
                id: 't_planned',
                status: TourStatus.planned,
                title: 'Planned Tour',
                completedStops: 0,
              ),
              fetchOsrm: false,
            );
        await tester.pumpWidget(_wrapHome(container));
        await tester.pumpAndSettle();

        expect(container.read(tourSessionProvider).resumableTrip, isNull);
        expect(find.text('Planned Tour'), findsNothing);
        expect(find.text('Resume Trip'), findsNothing);

        // Start trip -> becomes active and appears on Home
        container.read(tourSessionProvider.notifier).startPlannedTour();
        await tester.pumpAndSettle();
        expect(find.text('Planned Tour'), findsOneWidget);
        expect(find.text('Active Trip (1/2)'.replaceAll('1', '0')), findsOneWidget);

        // Complete trip -> disappears from Home
        container.read(tourSessionProvider.notifier).endActiveTour();
        await tester.pumpAndSettle();
        expect(find.text('Resume Trip'), findsNothing);
        expect(find.text('Planned Tour'), findsNothing);

        // New active trip then cancel -> disappears from Home
        container.read(tourSessionProvider.notifier).setDirectTour(
              _buildTestTour(
                id: 't_cancel',
                status: TourStatus.active,
                title: 'Cancel Me Tour',
              ),
              fetchOsrm: false,
            );
        await tester.pumpAndSettle();
        expect(find.text('Cancel Me Tour'), findsOneWidget);

        container.read(tourSessionProvider.notifier).cancelActiveTour();
        await tester.pumpAndSettle();
        expect(find.text('Cancel Me Tour'), findsNothing);
        expect(find.text('Resume Trip'), findsNothing);
      },
    );

    testWidgets(
      'displays real details for active/paused multi-day trip with weather risk & resumes cleanly',
      (tester) async {
        final pushed = <String>[];
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(authProvider.notifier).login(
              email: 'bob@wayvo.app',
              name: 'Bob',
            );

        final tour = _buildTestTour(
          id: 't_live',
          status: TourStatus.active,
          title: 'Dwarka & Somnath Tour',
          totalDays: 2,
          dayNo: 2,
          completedStops: 1,
          riskyWeather: true,
        );
        container
            .read(tourSessionProvider.notifier)
            .setDirectTour(tour, fetchOsrm: false);

        await tester.pumpWidget(_wrapHome(container, pushedRoutes: pushed));
        await tester.pumpAndSettle();

        expect(find.text('Active Trip (1/2)'), findsOneWidget);
        expect(find.text('Dwarka & Somnath Tour'), findsOneWidget);
        expect(find.textContaining('Day 2'), findsOneWidget);
        expect(find.text('Weather risk'), findsOneWidget);
        expect(find.text('Resume Trip'), findsOneWidget);
        expect(find.text('Summary'), findsOneWidget);

        // Pause -> card updates to Paused Trip
        container.read(tourSessionProvider.notifier).pauseActiveTour();
        await tester.pumpAndSettle();
        expect(find.text('Paused Trip (1/2)'), findsOneWidget);

        // Tap Resume Trip -> transitions back to active & opens live map without duplicating trip
        await tester.tap(find.text('Resume Trip'));
        await tester.pumpAndSettle();

        final activeAfterResume = container.read(tourSessionProvider).activeTour;
        expect(activeAfterResume?.id, 't_live');
        expect(activeAfterResume?.status, TourStatus.active);
        expect(activeAfterResume?.gpsTrackingEnabled, isTrue);
        expect(pushed, contains('/live-map'));
      },
    );

    testWidgets(
      'isolates active trips across user accounts',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        container.read(authProvider.notifier).login(
              email: 'user1@wayvo.app',
              name: 'User One',
            );
        container.read(tourSessionProvider.notifier).setDirectTour(
              _buildTestTour(
                id: 'u1_trip',
                status: TourStatus.active,
                title: 'User One Secret Tour',
              ),
              fetchOsrm: false,
            );

        await tester.pumpWidget(_wrapHome(container));
        await tester.pumpAndSettle();
        expect(find.text('User One Secret Tour'), findsOneWidget);

        // Switch to User Two -> User One's active trip must vanish
        container.read(authProvider.notifier).login(
              email: 'user2@wayvo.app',
              name: 'User Two',
            );
        await tester.pumpAndSettle();
        expect(find.text('User One Secret Tour'), findsNothing);
        expect(find.text('Resume Trip'), findsNothing);
      },
    );

    test(
      'deserializeBackendTrip restores active/paused trip & polyline, ignores planned/completed/cancelled',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final repo = container.read(tourRepositoryProvider);

        final planned = repo.deserializeBackendTrip({
          'id': 1,
          'title': 'Planned Only',
          'status': 'upcoming',
          'stops': [
            {'id': 10, 'name': 'Stop A', 'latitude': 21.0, 'longitude': 70.0, 'seq': 1, 'status': 'upcoming'},
          ],
        });
        expect(planned, isNull);

        final completed = repo.deserializeBackendTrip({
          'id': 2,
          'title': 'Done',
          'status': 'completed',
          'stops': [
            {'id': 11, 'name': 'Stop A', 'latitude': 21.0, 'longitude': 70.0, 'seq': 1, 'status': 'completed'},
          ],
        });
        expect(completed, isNull);

        final active = repo.deserializeBackendTrip({
          'id': 3,
          'title': 'Restored Gujarat Tour',
          'status': 'paused',
          'startName': 'Ahmedabad',
          'startLat': 23.0225,
          'startLng': 72.5714,
          'plannedDistanceKm': 410.5,
          'estimatedDurationMin': 480,
          'startAt': '2026-12-21T03:30:00.000Z',
          'routePolyline': [
            [23.0225, 72.5714],
            [21.8380, 73.7191],
          ],
          'stops': [
            {'id': 21, 'destinationId': 1, 'name': 'Statue of Unity', 'latitude': 21.838, 'longitude': 73.7191, 'seq': 1, 'dayNo': 1, 'status': 'completed', 'distanceFromPrevKm': 198.0},
            {'id': 22, 'destinationId': 3, 'name': 'Somnath Temple', 'latitude': 20.888, 'longitude': 70.401, 'seq': 2, 'dayNo': 2, 'status': 'upcoming', 'distanceFromPrevKm': 212.5},
          ],
        });

        expect(active, isNotNull);
        expect(active!.backendTripId, 3);
        expect(active.status, TourStatus.paused);
        expect(active.title, 'Restored Gujarat Tour');
        expect(active.totalDays, 2);
        expect(active.completedVisibleCount, 1);
        expect(active.currentStop?.name, 'Somnath Temple');
        expect(active.routePolyline, hasLength(2));
        expect(active.startedAt, isNotNull);
      },
    );
  });
}
