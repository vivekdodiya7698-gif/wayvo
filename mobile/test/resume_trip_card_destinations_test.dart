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

Widget _wrapHome(ProviderContainer container) {
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: '/live-map',
        builder: (_, _) => const Scaffold(body: Text('LIVE_MAP')),
      ),
      GoRoute(
        path: '/tour-summary',
        builder: (_, _) => const Scaffold(body: Text('SUMMARY')),
      ),
      GoRoute(
        path: '/plan',
        builder: (_, _) => const Scaffold(body: Text('PLAN')),
      ),
      GoRoute(
        path: '/explore',
        builder: (_, _) => const Scaffold(body: Text('EXPLORE')),
      ),
      GoRoute(
        path: '/trips',
        builder: (_, _) => const Scaffold(body: Text('TRIPS')),
      ),
      GoRoute(
        path: '/profile',
        builder: (_, _) => const Scaffold(body: Text('PROFILE')),
      ),
    ],
  );
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets(
    'Resume Trip card displays the exact selected final destination for all 5 approved destinations',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(authProvider.notifier).login(
            email: 'tester@wayvo.app',
            name: 'Tester',
          );

      await tester.pumpWidget(_wrapHome(container));
      await tester.pumpAndSettle();

      // Test all 5 approved destinations: Somnath Temple, Taj Mahal,
      // Statue of Unity, Gir National Park, Dwarkadhish Temple.
      for (final dest in GujaratSampleData.destinations) {
        container.read(startPointProvider.notifier).setStartPoint(
              name: 'Ahmedabad, Gujarat',
              latitude: 23.0225,
              longitude: 72.5714,
            );
        container.read(tourSessionProvider.notifier).startTourWithDestinations(
              [dest],
              fetchOsrm: false,
              optimizeStopOrder: false,
            );
        await tester.pumpAndSettle();

        final expectedDay =
            container.read(tourSessionProvider).activeTour!.currentDayNo;
        expect(find.text('Active Trip (0/1)'), findsOneWidget);
        expect(find.text('Ahmedabad to ${dest.name}'), findsOneWidget);
        expect(find.text('From: Ahmedabad → ${dest.name}'), findsOneWidget);
        expect(
          find.text('Next: ${dest.name} · Day $expectedDay'),
          findsOneWidget,
        );

        // Must never show hardcoded Ekta Nagar unless Statue of Unity itself is selected
        if (dest.id != '1') {
          expect(find.textContaining('Ekta Nagar'), findsNothing);
        }
      }
    },
  );

  testWidgets(
    'Multi-stop paused trip shows start, final destination, next unvisited stop, current day & progress',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(authProvider.notifier).login(
            email: 'multi@wayvo.app',
            name: 'Multi',
          );

      final sou = GujaratSampleData.destinations.firstWhere((d) => d.id == '1');
      final dwarka =
          GujaratSampleData.destinations.firstWhere((d) => d.id == '4');
      final somnath =
          GujaratSampleData.destinations.firstWhere((d) => d.id == '3');

      container.read(startPointProvider.notifier).setStartPoint(
            name: 'Ahmedabad, Gujarat',
            latitude: 23.0225,
            longitude: 72.5714,
          );
      container.read(tourSessionProvider.notifier).setDirectTour(
            Tour(
              id: 'multi_tour',
              title: 'Ahmedabad to Somnath Temple',
              dateLabel: 'Today · 3 Days',
              status: TourStatus.paused,
              startName: 'Ahmedabad, Gujarat',
              startLat: 23.0225,
              startLng: 72.5714,
              totalKm: 650,
              totalMinutes: 720,
              totalDays: 3,
              stops: [
                TourStop(
                  id: 's1',
                  destination: sou,
                  seq: 1,
                  dayNo: 1,
                  etaLabel: 'Day 1',
                  driveKmFromPrev: 200,
                  driveMinutesFromPrev: 220,
                  status: StopStatus.completed,
                ),
                TourStop(
                  id: 's2',
                  destination: dwarka,
                  seq: 2,
                  dayNo: 2,
                  etaLabel: 'Day 2',
                  driveKmFromPrev: 220,
                  driveMinutesFromPrev: 250,
                  status: StopStatus.upcoming,
                ),
                TourStop(
                  id: 's3',
                  destination: somnath,
                  seq: 3,
                  dayNo: 3,
                  etaLabel: 'Day 3',
                  driveKmFromPrev: 230,
                  driveMinutesFromPrev: 250,
                  status: StopStatus.upcoming,
                ),
              ],
            ),
            fetchOsrm: false,
          );

      await tester.pumpWidget(_wrapHome(container));
      await tester.pumpAndSettle();

      // Exact dynamic multi-stop display
      expect(find.text('Paused Trip (1/3)'), findsOneWidget);
      expect(find.text('Ahmedabad to Somnath Temple'), findsOneWidget);
      expect(find.text('From: Ahmedabad → Somnath Temple'), findsOneWidget);
      expect(find.text('Next: Dwarkadhish Temple · Day 2'), findsOneWidget);
      expect(find.textContaining('Ekta Nagar'), findsNothing);

      // Resume preserves original selected destination
      await tester.tap(find.text('Resume Trip'));
      await tester.pumpAndSettle();
      final resumed = container.read(tourSessionProvider).activeTour!;
      expect(resumed.status, TourStatus.active);
      expect(resumed.finalDestinationStop?.name, 'Somnath Temple');
      expect(resumed.currentStop?.name, 'Dwarkadhish Temple');
    },
  );

  test('deserializeBackendTrip sorts stops by seq and handles missing destination record without hardcoded Ekta Nagar', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final repo = container.read(tourRepositoryProvider);

    final tour = repo.deserializeBackendTrip({
      'id': 42,
      'status': 'paused',
      'startName': 'Surat',
      'startLat': 21.1702,
      'startLng': 72.8311,
      'finalDestinationId': 15,
      'finalDestinationName': 'Taj Mahal',
      'plannedDistanceKm': 920.0,
      'estimatedDurationMin': 880,
      // Deliberately out of seq order
      'stops': [
        {
          'id': 202,
          'destinationId': 15,
          'name': 'Taj Mahal',
          'latitude': 27.1751,
          'longitude': 78.0421,
          'seq': 2,
          'dayNo': 2,
          'status': 'upcoming',
          'distanceFromPrevKm': 500.0,
        },
        {
          'id': 201,
          'destinationId': 99999,
          'name': 'Destination unavailable',
          'latitude': 24.0,
          'longitude': 75.0,
          'seq': 1,
          'dayNo': 1,
          'status': 'completed',
          'distanceFromPrevKm': 420.0,
        },
      ],
    });

    expect(tour, isNotNull);
    expect(tour!.title, 'Surat to Taj Mahal');
    expect(tour.stops.first.seq, 1);
    expect(tour.stops.first.name, 'Destination unavailable');
    expect(tour.finalDestinationStop?.name, 'Taj Mahal');
    expect(tour.currentStop?.name, 'Taj Mahal');
    expect(tour.currentDayNo, 2);
    expect(tour.title.contains('Ekta Nagar'), isFalse);
  });
}
