import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/core/utils/location_formatter.dart';
import 'package:smart_tour_guide/features/destinations/presentation/home_screen.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_summary_screen.dart';

class _TestGpsNotifier extends GpsNotifier {
  _TestGpsNotifier(this._snap);
  final GpsSnapshot _snap;

  @override
  GpsSnapshot build() => _snap;

  @override
  Future<GpsSnapshot> refreshCurrentLocation({
    bool requestPermission = true,
  }) async =>
      _snap;
}

void main() {
  group('LocationFormatter Plus Code & Coordinate Removal', () {
    test('detects and strips Google Plus Codes such as Q5M6+CH2 and 6QX7+ABC', () {
      expect(LocationFormatter.isPlusCodeToken('Q5M6+CH2'), isTrue);
      expect(LocationFormatter.isPlusCodeToken('6QX7+ABC'), isTrue);
      expect(LocationFormatter.isPlusCodeToken('7JVWQ5M6+CH2'), isTrue);
      expect(LocationFormatter.isPlusCodeToken('Bhavnagar'), isFalse);

      expect(
        LocationFormatter.formatLocationName('Q5M6+CH2, Bhavnagar'),
        'Bhavnagar',
      );
      expect(
        LocationFormatter.formatLocationName('Q5M6+CH2, Bhavnagar, Gujarat'),
        'Bhavnagar, Gujarat',
      );
      expect(
        LocationFormatter.formatLocationName('6QX7+ABC, Surat, Gujarat'),
        'Surat, Gujarat',
      );
    });

    test('falls back to Current Location when only Plus Code or raw coordinates exist', () {
      expect(
        LocationFormatter.formatLocationName('Q5M6+CH2'),
        'Current Location',
      );
      expect(
        LocationFormatter.formatLocationName('21.7645, 72.1519'),
        'Current Location',
      );
      expect(
        LocationFormatter.formatLocationName(
          '',
          fallback: 'Location unavailable',
        ),
        'Location unavailable',
      );
    });

    test('buildReadablePlacemark discards Plus Codes from Android Placemark name/street', () {
      final result = LocationFormatter.buildReadablePlacemark(
        name: 'Q5M6+CH2',
        thoroughfare: 'Q5M6+CH2',
        subLocality: 'Nilambaug',
        locality: 'Bhavnagar',
        administrativeArea: 'Gujarat',
      );
      expect(result, 'Nilambaug, Bhavnagar, Gujarat');
      expect(result.contains('Q5M6+CH2'), isFalse);

      final onlyPlusCode = LocationFormatter.buildReadablePlacemark(
        name: '6QX7+ABC',
        fallback: '',
      );
      expect(onlyPlusCode, isEmpty);
    });

    test('formatTripTitle replaces Plus Code prefix cleanly', () {
      expect(
        LocationFormatter.formatTripTitle(
          'Q5M6+CH2 to Agra',
          startNameHint: 'Q5M6+CH2, Bhavnagar, Gujarat',
        ),
        'Bhavnagar to Agra',
      );
      expect(
        LocationFormatter.formatTripTitle('6QX7+ABC to Ekta Nagar'),
        'Current Location to Ekta Nagar',
      );
    });
  });

  group('UI never renders Google Plus Codes', () {
    testWidgets('HomeScreen strips Q5M6+CH2 from GPS header and displays Bhavnagar, Gujarat',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            gpsProvider.overrideWith(
              () => _TestGpsNotifier(
                const GpsSnapshot(
                  status: LocationStatus.ready,
                  position: LatLng(21.7645, 72.1519),
                  accuracyMeters: 10,
                  locationName: 'Q5M6+CH2, Bhavnagar, Gujarat',
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Q5M6+CH2'), findsNothing);
      expect(find.textContaining('21.7645'), findsNothing);
      expect(find.text('Bhavnagar, Gujarat'), findsOneWidget);
    });

    testWidgets('TourSummaryScreen strips Plus Codes from tour title and startName',
        (tester) async {
      const dirtyTour = Tour(
        id: 't_dirty',
        title: 'Q5M6+CH2 to Ekta Nagar',
        dateLabel: 'Today · 1 Day',
        status: TourStatus.active,
        startName: 'Q5M6+CH2, Bhavnagar, Gujarat',
        stops: [],
        totalKm: 180,
        totalMinutes: 210,
        totalDays: 1,
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(tourSessionProvider.notifier).setDirectTour(
            dirtyTour,
            fetchOsrm: false,
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const TourSummaryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Q5M6+CH2'), findsNothing);
      expect(find.text('Bhavnagar to Ekta Nagar'), findsOneWidget);
      expect(find.text('Starting location: Bhavnagar, Gujarat'), findsOneWidget);
    });
  });
}
