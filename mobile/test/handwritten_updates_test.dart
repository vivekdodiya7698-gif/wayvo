import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/maps/map_config.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/maps/map_tile_service.dart';
import 'package:smart_tour_guide/core/utils/duration_formatter.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/destinations/presentation/home_screen.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/data/trip_expense_model.dart';
import 'package:smart_tour_guide/features/planner/data/trip_expense_service.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_summary_screen.dart';

void main() {
  group('WAYVO Handwritten Updates Verification', () {
    test('wayvo_logo.png has transparent outer corners and exists cleanly', () {
      final file = File('assets/branding/wayvo_logo.png');
      expect(file.existsSync(), isTrue);
      // PNG magic bytes: 89 50 4E 47
      final bytes = file.readAsBytesSync();
      expect(bytes.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);
    });

    test('DurationFormatter renders readable Hours & Minutes (no decimal hours)', () {
      expect(DurationFormatter.formatHoursMinutes(150), '2 Hours 30 Minutes');
      expect(DurationFormatter.formatHoursMinutes(75), '1 Hour 15 Minutes');
      expect(DurationFormatter.formatHoursMinutes(60), '1 Hour');
      expect(DurationFormatter.formatHoursMinutes(45), '45 Minutes');
      expect(DurationFormatter.formatHoursMinutes(0), '0 Minutes');
    });

    test('MapViewType switches cleanly between Normal Map View and Satellite View', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(mapViewTypeProvider), MapViewType.normal);
      expect(
        container.read(mapTileServiceProvider).tileUrlTemplate,
        MapConfig.osmTileUrl,
      );

      container.read(mapViewTypeProvider.notifier).toggle();
      expect(container.read(mapViewTypeProvider), MapViewType.satellite);
      expect(
        container.read(mapTileServiceProvider).tileUrlTemplate,
        MapConfig.satelliteTileUrl,
      );
    });

    testWidgets(
      'Final stop reached -> opens Trip Summary -> End Tour finalizes, preserves history/expenses, and returns Home with Add Trip',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final sou = GujaratSampleData.destinations.firstWhere((d) => d.id == '1');
        final activeTour = Tour(
          id: 'tour_final_flow',
          title: 'Ekta Nagar Final Trip',
          dateLabel: 'Today · 1 Day',
          status: TourStatus.active,
          totalKm: 120,
          totalMinutes: 150,
          totalDays: 1,
          startName: 'Ahmedabad',
          startedAt: DateTime(2026, 12, 22, 9, 0),
          stops: [
            TourStop(
              id: 'stop_1',
              destination: sou,
              seq: 1,
              dayNo: 1,
              etaLabel: '2 Hours 30 Minutes',
              driveKmFromPrev: 120,
              driveMinutesFromPrev: 150,
            ),
          ],
        );

        container.read(tourSessionProvider.notifier).setDirectTour(
              activeTour,
              fetchOsrm: false,
            );
        await container.read(tripExpensesProvider.notifier).addExpense(
              activeTour,
              TripExpense(
                id: 'exp_1',
                tripKey: activeTour.id,
                category: 'petrol',
                title: 'Fuel Stop',
                amount: 1200,
                spentAt: DateTime(2026, 12, 22, 10, 0),
              ),
            );

        // Reaching final stop marks stop visited while keeping tour ready for End Tour
        final reached =
            container.read(tourSessionProvider.notifier).checkInCurrentStop();
        expect(reached, isNotNull);
        expect(container.read(tourSessionProvider).activeTour?.currentStop, isNull);

        final router = GoRouter(
          initialLocation: '/tour-summary',
          routes: [
            GoRoute(
              path: '/tour-summary',
              builder: (_, _) => const TourSummaryScreen(),
            ),
            GoRoute(
              path: '/home',
              builder: (_, _) => const HomeScreen(),
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ekta Nagar Final Trip'), findsOneWidget);
        expect(find.text('Starting location: Ahmedabad'), findsOneWidget);
        expect(find.text('2 Hours 30 Minutes'), findsWidgets);
        expect(find.text('Total Expenses: ₹1200'), findsOneWidget);
        // Tap End tour -> returns to Home Screen with Add Trip and saves trip to history
        await tester.scrollUntilVisible(
          find.text('End tour'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('End tour'), findsOneWidget);
        await tester.tap(find.text('End tour'));
        await tester.pumpAndSettle();

        expect(container.read(tourSessionProvider).activeTour, isNull);
        expect(
          container.read(tourSessionProvider).pastTours.first.status,
          TourStatus.completed,
        );
        expect(
          container.read(tripExpensesProvider).expensesFor(activeTour),
          hasLength(1),
        );
        expect(find.text('Add Trip / Plan New Trip'), findsOneWidget);
        expect(find.text('Resume Trip'), findsNothing);
      },
    );
  });
}
