import 'dart:typed_data';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_config.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/maps/map_tile_service.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/features/auth/presentation/auth_provider.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/destinations/presentation/destination_details_screen.dart';
import 'package:smart_tour_guide/features/destinations/presentation/explore_india_screen.dart';
import 'package:smart_tour_guide/features/destinations/presentation/home_screen.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/live_map_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/live_navigation_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/my_trips_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/plan_tour_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_summary_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/trip_builder_provider.dart';
import 'package:smart_tour_guide/features/profile/presentation/profile_screen.dart';
import 'package:smart_tour_guide/features/stays/data/stays_model.dart';
import 'package:smart_tour_guide/features/stays/presentation/stays_provider.dart';

final Uint8List _transparentPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakeTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_transparentPng);
}

class _FakeTileService implements MapTileService {
  @override
  String get providerId => 'osm';
  @override
  String get tileUrlTemplate => MapConfig.osmTileUrl;
  @override
  String get attributionText => MapConfig.osmAttribution;
  @override
  String get userAgentPackageName => MapConfig.appPackageName;
  @override
  Map<String, String> get headers => const {'User-Agent': MapConfig.userAgent};
  @override
  double get minZoom => 2.0;
  @override
  double get maxZoom => 19.0;
  @override
  TileProvider buildTileProvider() => _FakeTileProvider();
}

class _FakeGps extends GpsNotifier {
  @override
  GpsSnapshot build() => GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(23.0225, 72.5714),
        accuracyMeters: 10.0,
        speedKmh: 52.0,
        locationName: 'Ahmedabad, Gujarat',
        timestamp: DateTime(2026, 12, 22, 13, 0),
      );
  @override
  Future<GpsSnapshot> refreshCurrentLocation({bool requestPermission = true}) async =>
      state;
  @override
  Future<void> startLiveTracking() async {}
  @override
  Future<void> stopLiveTracking() async {}
}

Tour _sampleActiveTour() {
  final d = GujaratSampleData.destinations;
  return Tour(
    id: 'audit_tour',
    title: 'Ahmedabad to Somnath Temple',
    dateLabel: 'Today · 3 Days',
    status: TourStatus.active,
    startName: 'Ahmedabad, Gujarat',
    startLat: 23.0225,
    startLng: 72.5714,
    totalKm: 645.2,
    totalMinutes: 745, // 12 Hours 25 Minutes
    totalDays: 3,
    isOsrmRoute: true,
    routePolyline: [
      const LatLng(23.0225, 72.5714),
      LatLng(d[0].latitude, d[0].longitude),
      LatLng(d[1].latitude, d[1].longitude),
    ],
    stops: [
      TourStop(
        id: 's1',
        destination: d[0],
        seq: 1,
        dayNo: 1,
        etaLabel: 'Day 1 · 11:45 AM',
        driveKmFromPrev: 198.4,
        driveMinutesFromPrev: 230,
        status: StopStatus.completed,
      ),
      TourStop(
        id: 's2',
        destination: d[1],
        seq: 2,
        dayNo: 2,
        etaLabel: 'Day 2 · 04:15 PM',
        driveKmFromPrev: 225.8,
        driveMinutesFromPrev: 265,
      ),
      TourStop(
        id: 's3',
        destination: d[2],
        seq: 3,
        dayNo: 3,
        etaLabel: 'Day 3 · 01:30 PM',
        driveKmFromPrev: 221.0,
        driveMinutesFromPrev: 250,
      ),
    ],
  );
}

ProviderContainer _makeContainer() {
  final c = ProviderContainer(
    overrides: [
      mapTileServiceProvider.overrideWithValue(_FakeTileService()),
      gpsProvider.overrideWith(_FakeGps.new),
    ],
  );
  c.read(authProvider.notifier).login(
        email: 'audit@wayvo.app',
        name: 'Audit User',
      );
  c.read(tourSessionProvider.notifier).setDirectTour(
        _sampleActiveTour(),
        fetchOsrm: false,
      );
  c.read(staysProvider.notifier).setTravelMode(TravelMode.publicTransport);
  return c;
}

Future<void> _pumpPhone(
  WidgetTester tester,
  ProviderContainer container,
  Widget child,
) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final router = GoRouter(
    initialLocation: '/test',
    routes: [
      GoRoute(path: '/test', builder: (_, _) => child),
      GoRoute(path: '/live-map', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/navigation', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/tour-summary', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/plan', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/explore', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/trips', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/profile', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/india-map', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/destination/:id', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/weather/:id', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/nearby', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/skip-stop/:id', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(path: '/alternatives/:id', builder: (_, _) => const SizedBox.shrink()),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final entry in <(String, Widget Function(ProviderContainer))>[
    ('HomeScreen', (_) => const HomeScreen()),
    ('LiveMapScreen', (_) => const LiveMapScreen()),
    ('LiveNavigationScreen', (_) => const LiveNavigationScreen()),
    ('TourSummaryScreen', (_) => const TourSummaryScreen()),
    ('MyTripsScreen', (_) => const MyTripsScreen()),
    ('ExploreIndiaScreen', (_) => const ExploreIndiaScreen()),
    (
      'DestinationDetailsScreen',
      (_) => const DestinationDetailsScreen(destinationId: '3'),
    ),
    ('ProfileScreen', (_) => const ProfileScreen()),
    (
      'PlanTourScreen',
      (c) {
        c.read(tripBuilderProvider.notifier).setToLocation(
              GujaratSampleData.destinations[1],
              fetchOsrm: false,
            );
        return const PlanTourScreen();
      },
    ),
  ]) {
    testWidgets('No RenderFlex overflow stripes on ${entry.$1} at 360x800', (
      tester,
    ) async {
      final c = _makeContainer();
      addTearDown(c.dispose);
      await _pumpPhone(tester, c, entry.$2(c));
    });
  }
}
