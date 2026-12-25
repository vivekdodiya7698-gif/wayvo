import 'dart:typed_data';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/maps/map_tile_service.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/core/widgets/osm_trip_map.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/live_map_screen.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';

final Uint8List _transparentPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _TestTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_transparentPng);
  }
}

class _FakeMapTileService implements MapTileService {
  _FakeMapTileService([this.viewType = MapViewType.normal]);
  final MapViewType viewType;

  @override
  String get providerId => viewType == MapViewType.satellite ? 'satellite' : 'osm';
  @override
  String get tileUrlTemplate => 'https://example.com/{z}/{x}/{y}.png';
  @override
  String get userAgentPackageName => 'com.smarttourguide.test';
  @override
  Map<String, String> get headers => const {};
  @override
  String get attributionText => '© OpenStreetMap contributors';
  @override
  double get minZoom => 3.0;
  @override
  double get maxZoom => 18.0;
  @override
  TileProvider buildTileProvider() => _TestTileProvider();
}

class _ReadyGpsNotifier extends GpsNotifier {
  @override
  GpsSnapshot build() => GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(21.7645, 72.1519),
        accuracyMeters: 12,
        locationName: 'Bhavnagar, Gujarat',
        timestamp: DateTime(2026, 12, 22),
      );

  @override
  Future<GpsSnapshot> refreshCurrentLocation({
    bool requestPermission = true,
  }) async =>
      state;

  @override
  Future<void> startLiveTracking() async {}

  @override
  Future<void> stopLiveTracking() async {}
}

void main() {
  group('WAYVO Full Screen Map View', () {
    testWidgets(
      'OsmTripMap expands to full screen hiding headers/bottom nav, preserves zoom & camera, toggles Satellite, and exits cleanly',
      (tester) async {
        final controller = MapController();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mapTileServiceProvider.overrideWith(
                (ref) => _FakeMapTileService(ref.watch(mapViewTypeProvider)),
              ),
              gpsProvider.overrideWith(_ReadyGpsNotifier.new),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                appBar: AppBar(title: const Text('Embedded Header')),
                bottomNavigationBar: const SizedBox(
                  height: 56,
                  child: Center(child: Text('Bottom Nav Bar')),
                ),
                body: OsmTripMap(
                  mapController: controller,
                  initialCenter: const LatLng(21.8380, 73.7191),
                  initialZoom: 8.0,
                  autoFetchGps: false,
                  autoCenterOnGps: false,
                  fitBoundsOnLoad: false,
                  stops: GujaratSampleData.destinations
                      .take(2)
                      .toList()
                      .asMap()
                      .entries
                      .map((e) {
                    return TourStop(
                      id: 'stop_${e.key + 1}',
                      destination: e.value,
                      seq: e.key + 1,
                      dayNo: 1,
                      etaLabel: 'Day 1',
                      driveKmFromPrev: 50,
                      driveMinutesFromPrev: 60,
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Embedded Header'), findsOneWidget);
        expect(find.text('Bottom Nav Bar'), findsOneWidget);
        expect(find.byTooltip('Full screen map'), findsOneWidget);

        // Tap top-right Full Screen button
        await tester.tap(find.byTooltip('Full screen map'));
        await tester.pumpAndSettle();

        // Headers & bottom navigation bar are hidden in immersive full screen
        expect(find.text('Embedded Header'), findsNothing);
        expect(find.text('Bottom Nav Bar'), findsNothing);
        expect(find.byTooltip('Exit full screen'), findsOneWidget);
        expect(find.byTooltip('Zoom in'), findsOneWidget);
        expect(find.byTooltip('Zoom out'), findsOneWidget);
        expect(find.byTooltip('Fit route / India'), findsOneWidget);
        expect(find.byTooltip('Center on GPS'), findsOneWidget);
        expect(find.text('Normal'), findsOneWidget);

        // Zoom in and switch Satellite while inside Full Screen
        await tester.tap(find.byTooltip('Zoom in'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Normal'));
        await tester.pumpAndSettle();
        expect(find.text('Satellite'), findsOneWidget);

        // Exit Full Screen via top-right close/minimize icon
        await tester.tap(find.byTooltip('Exit full screen'));
        await tester.pumpAndSettle();

        // Original header & bottom bar return and zoom level from full screen (+1.0 -> 9.0) is preserved
        expect(find.text('Embedded Header'), findsOneWidget);
        expect(find.text('Bottom Nav Bar'), findsOneWidget);
        expect(find.byTooltip('Full screen map'), findsOneWidget);
        expect(controller.camera.zoom, closeTo(9.0, 0.25));
      },
    );

    testWidgets(
      'LiveMapScreen supports Full Screen during active trip with navigation controls & system back exit',
      (tester) async {
        tester.view.physicalSize = const Size(900, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(
          overrides: [
            mapTileServiceProvider.overrideWith(
              (ref) => _FakeMapTileService(ref.watch(mapViewTypeProvider)),
            ),
            gpsProvider.overrideWith(_ReadyGpsNotifier.new),
          ],
        );
        addTearDown(container.dispose);

        container.read(tourSessionProvider.notifier).startTourWithDestinations(
          [
            GujaratSampleData.destinations[0],
            GujaratSampleData.destinations[1],
          ],
          fetchOsrm: false,
          optimizeStopOrder: false,
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const LiveMapScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Normal LiveMapScreen controls present
        expect(find.text("I've arrived"), findsOneWidget);
        expect(find.byTooltip('Full screen map'), findsOneWidget);

        // Enter Full Screen during active trip
        await tester.tap(find.byTooltip('Full screen map'));
        await tester.pumpAndSettle();

        // Surrounding cards/panels hidden, compact active trip nav controls stay visible
        expect(find.byTooltip('Exit full screen'), findsOneWidget);
        expect(find.byTooltip('Route overview'), findsOneWidget);
        expect(find.byTooltip('Pause trip'), findsOneWidget);
        expect(find.byTooltip('Live Nav On'), findsOneWidget);

        // Exit via Navigator.maybePop (system back equivalent)
        final navigatorState = tester.state<NavigatorState>(find.byType(Navigator).first);
        await navigatorState.maybePop();
        await tester.pumpAndSettle();

        expect(find.text("I've arrived"), findsOneWidget);
        expect(container.read(tourSessionProvider).activeTour, isNotNull);
      },
    );
  });
}
