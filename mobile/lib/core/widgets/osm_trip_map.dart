import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../features/destinations/data/destination_model.dart';
import '../../features/planner/data/tour_model.dart';
import '../../features/stays/data/stays_model.dart';
import '../maps/location_service.dart';
import '../maps/map_config.dart';
import '../maps/map_providers.dart';
import '../maps/map_tile_service.dart';
import '../maps/nearby_places_service.dart';
import '../maps/routing_service.dart';
import '../services/permission_service.dart';
import '../theme/app_colors.dart';
import '../utils/location_formatter.dart';

/// Full-featured OpenStreetMap widget built on `flutter_map` + `latlong2`.
/// Supports All-India browsing, GPS marker, multi-stop markers (Start, Upcoming,
/// Current, Skipped, Completed), OSRM road polylines + alternatives, zoom/recenter
/// controls, loading/error banners, and mandatory © OpenStreetMap contributors attribution.
class OsmTripMap extends ConsumerStatefulWidget {
  const OsmTripMap({
    super.key,
    this.mapController,
    this.initialCenter = MapConfig.indiaCenter,
    this.initialZoom = MapConfig.indiaInitialZoom,
    this.startPoint,
    this.startLabel = 'Start',
    this.stops = const [],
    this.currentStopId,
    this.exploreDestinations = const [],
    this.nearbyPlaces = const [],
    this.primaryPolyline = const [],
    this.alternativeRoutes = const [],
    this.selectedRouteIndex = 0,
    this.isLoadingRoute = false,
    this.routeError,
    this.onRetryRoute,
    this.onSelectAlternativeRoute,
    this.onStopTap,
    this.onDestinationTap,
    this.onNearbyPlaceTap,
    this.onRecenterGps,
    this.showGpsOverlay = true,
    this.fitBoundsOnLoad = false,
    this.autoFetchGps = true,
    this.autoCenterOnGps = true,
    this.followUserLocation = false,
    this.onUserPan,
    this.hotels = const [],
    this.restaurants = const [],
    this.onHotelTap,
    this.onRestaurantTap,
    this.showFullScreenButton = true,
    this.isFullScreen = false,
    this.onFullScreenToggle,
    this.onCameraChanged,
  });

  final MapController? mapController;
  final LatLng initialCenter;
  final double initialZoom;
  final LatLng? startPoint;
  final String startLabel;
  final List<TourStop> stops;
  final String? currentStopId;
  final List<Destination> exploreDestinations;
  final List<NearbyPlace> nearbyPlaces;
  final List<LatLng> primaryPolyline;
  final List<RouteOption> alternativeRoutes;
  final int selectedRouteIndex;
  final bool isLoadingRoute;
  final String? routeError;
  final VoidCallback? onRetryRoute;
  final ValueChanged<int>? onSelectAlternativeRoute;
  final ValueChanged<TourStop>? onStopTap;
  final ValueChanged<Destination>? onDestinationTap;
  final ValueChanged<NearbyPlace>? onNearbyPlaceTap;
  final VoidCallback? onRecenterGps;
  final bool showGpsOverlay;
  final bool fitBoundsOnLoad;
  final bool autoFetchGps;
  final bool autoCenterOnGps;
  final bool followUserLocation;
  final VoidCallback? onUserPan;
  final List<HotelRecommendation> hotels;
  final List<RestaurantRecommendation> restaurants;
  final ValueChanged<HotelRecommendation>? onHotelTap;
  final ValueChanged<RestaurantRecommendation>? onRestaurantTap;
  final bool showFullScreenButton;
  final bool isFullScreen;
  final VoidCallback? onFullScreenToggle;
  final ValueChanged<({LatLng center, double zoom})>? onCameraChanged;

  @override
  ConsumerState<OsmTripMap> createState() => _OsmTripMapState();
}

class _OsmTripMapState extends ConsumerState<OsmTripMap> {
  late final MapController _controller;
  int _tileErrorCount = 0;
  bool _hasFittedInitial = false;
  bool _mapReady = false;
  bool _hasAutoCenteredOnGps = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.mapController ?? MapController();
    if (widget.autoFetchGps) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final gps = ref.read(gpsProvider);
        if (!gps.hasCoordinates && gps.status == LocationStatus.initial) {
          _fetchAndCenterOnGps(showFeedbackOnError: false);
        } else if (gps.hasCoordinates &&
            widget.autoCenterOnGps &&
            !_hasAutoCenteredOnGps &&
            _mapReady) {
          _hasAutoCenteredOnGps = true;
          _controller.move(gps.position!, 14.5);
        }
      });
    }
  }

  void _zoomBy(double delta) {
    final cam = _controller.camera;
    final nextZoom = (cam.zoom + delta).clamp(3.0, 18.5);
    _controller.move(cam.center, nextZoom);
  }

  void _fitAllPoints() {
    final gps = ref.read(gpsProvider);
    final pts = <LatLng>[
      if (gps.hasCoordinates) gps.position!,
      if (widget.startPoint != null) widget.startPoint!,
      ...widget.stops
          .where((s) => s.status != StopStatus.replaced)
          .map((s) => s.latLng),
      ...widget.primaryPolyline,
      ...widget.exploreDestinations.map((d) => LatLng(d.latitude, d.longitude)),
    ];
    if (pts.length >= 2) {
      final bounds = LatLngBounds.fromPoints(pts);
      _controller.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(48),
        ),
      );
    } else if (pts.length == 1) {
      _controller.move(pts.first, 13.5);
    } else {
      _controller.move(MapConfig.indiaCenter, MapConfig.indiaInitialZoom);
    }
  }

  Future<void> _fetchAndCenterOnGps({bool showFeedbackOnError = true}) async {
    final gps = await ref.read(gpsProvider.notifier).refreshCurrentLocation();
    if (!mounted) return;
    if (gps.hasCoordinates) {
      if (_mapReady) {
        _hasAutoCenteredOnGps = true;
        _controller.move(gps.position!, 14.5);
      }
      return;
    }

    if (showFeedbackOnError && gps.message != null) {
      final needsSettings = gps.status == LocationStatus.serviceDisabled ||
          gps.status == LocationStatus.permissionPermanentlyDenied;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(gps.message!),
          action: SnackBarAction(
            label: needsSettings ? 'Settings' : 'Retry',
            onPressed: () {
              if (gps.status == LocationStatus.serviceDisabled) {
                ref.read(gpsProvider.notifier).openLocationSettings();
              } else if (gps.status == LocationStatus.permissionPermanentlyDenied) {
                ref.read(gpsProvider.notifier).openAppSettings();
              } else {
                _fetchAndCenterOnGps();
              }
            },
          ),
        ),
      );
    }
  }

  Future<void> _openDefaultFullScreen() async {
    var startCenter = widget.initialCenter;
    var startZoom = widget.initialZoom;
    try {
      if (_mapReady) {
        startCenter = _controller.camera.center;
        startZoom = _controller.camera.zoom;
      }
    } catch (_) {}

    final camHolder = MapCameraHolder(startCenter, startZoom);
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: false,
        builder: (_) => _FullScreenOsmMapPage(
          source: widget,
          cameraHolder: camHolder,
        ),
      ),
    );
    if (mounted && _mapReady) {
      _controller.move(camHolder.center, camHolder.zoom);
    }
  }

  Future<void> _handleRecenterGps() async {
    final perm = ref.read(permissionProvider);
    if (!perm.isGranted(AppPermissionType.location)) {
      await ref.read(permissionProvider.notifier).requestWithContext(
            context,
            AppPermissionType.location,
            forcePromptIfPreviouslyDenied: true,
          );
      if (!mounted) return;
    }
    if (widget.onRecenterGps != null) {
      widget.onRecenterGps!();
    }
    await _fetchAndCenterOnGps(showFeedbackOnError: true);
  }

  @override
  Widget build(BuildContext context) {
    final tileService = ref.watch(mapTileServiceProvider);
    final viewType = ref.watch(mapViewTypeProvider);
    final gps = ref.watch(gpsProvider);

    ref.listen<GpsSnapshot>(gpsProvider, (prev, next) {
      if (!_mapReady || !next.hasCoordinates) return;
      if (widget.followUserLocation &&
          (prev?.position == null ||
              prev!.position != next.position)) {
        _hasAutoCenteredOnGps = true;
        final currentZoom = _controller.camera.zoom;
        _controller.move(
          next.position!,
          currentZoom < 14.0 ? 15.0 : currentZoom,
        );
      } else if (widget.autoCenterOnGps && !_hasAutoCenteredOnGps) {
        _hasAutoCenteredOnGps = true;
        _controller.move(next.position!, 14.5);
      }
    });

    final visibleStops =
        widget.stops.where((s) => s.status != StopStatus.replaced).toList();

    final routeLinePoints = widget.primaryPolyline.isNotEmpty
        ? widget.primaryPolyline
        : <LatLng>[
            if (widget.startPoint != null && visibleStops.isNotEmpty)
              widget.startPoint!,
            ...visibleStops.map((s) => s.latLng),
          ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final compactControls = constraints.maxHeight < 290;
        final ultraShort = constraints.maxHeight < 140;
        final controlButtons = <Widget>[
          if (widget.showFullScreenButton)
            _MapControlButton(
              icon: widget.isFullScreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              tooltip: widget.isFullScreen
                  ? 'Exit full screen'
                  : 'Full screen map',
              size: compactControls ? 34 : 40,
              onTap: widget.onFullScreenToggle ??
                  () {
                    if (widget.isFullScreen) {
                      Navigator.of(context).maybePop();
                    } else {
                      _openDefaultFullScreen();
                    }
                  },
            ),
          _MapControlButton(
            icon: Icons.add_rounded,
            tooltip: 'Zoom in',
            size: compactControls ? 34 : 40,
            onTap: () => _zoomBy(1.0),
          ),
          _MapControlButton(
            icon: Icons.remove_rounded,
            tooltip: 'Zoom out',
            size: compactControls ? 34 : 40,
            onTap: () => _zoomBy(-1.0),
          ),
          _MapControlButton(
            icon: Icons.fit_screen_rounded,
            tooltip: 'Fit route / India',
            size: compactControls ? 34 : 40,
            onTap: _fitAllPoints,
          ),
          _MapControlButton(
            icon: viewType == MapViewType.satellite
                ? Icons.map_outlined
                : Icons.satellite_alt_rounded,
            tooltip: viewType == MapViewType.satellite
                ? 'Switch to Normal Map View'
                : 'Switch to Satellite View',
            size: compactControls ? 34 : 40,
            onTap: () => ref.read(mapViewTypeProvider.notifier).toggle(),
          ),
        ];

        return Stack(
          children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: widget.initialCenter,
            initialZoom: widget.initialZoom,
            minZoom: tileService.minZoom,
            maxZoom: tileService.maxZoom,
            onPositionChanged: (camera, hasGesture) {
              widget.onCameraChanged?.call(
                (center: camera.center, zoom: camera.zoom),
              );
              if (hasGesture && widget.followUserLocation) {
                widget.onUserPan?.call();
              }
            },
            onMapReady: () {
              _mapReady = true;
              if (gps.hasCoordinates &&
                  widget.autoCenterOnGps &&
                  !_hasAutoCenteredOnGps) {
                _hasAutoCenteredOnGps = true;
                _controller.move(gps.position!, 14.5);
              } else if (widget.fitBoundsOnLoad && !_hasFittedInitial) {
                _hasFittedInitial = true;
                _fitAllPoints();
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate: tileService.tileUrlTemplate,
              userAgentPackageName: tileService.userAgentPackageName,
              tileProvider: tileService.buildTileProvider(),
              errorTileCallback: (tile, error, stackTrace) {
                if (mounted && _tileErrorCount < 3) {
                  setState(() => _tileErrorCount += 1);
                }
              },
            ),
            if (widget.alternativeRoutes.length > 1)
              PolylineLayer(
                polylines: [
                  for (var i = 0; i < widget.alternativeRoutes.length; i++)
                    if (i != widget.selectedRouteIndex &&
                        widget.alternativeRoutes[i].polylinePoints.isNotEmpty)
                      Polyline(
                        points: widget.alternativeRoutes[i].polylinePoints,
                        strokeWidth: 4.0,
                        color: AppColors.textSecondary.withValues(alpha: 0.48),
                      ),
                ],
              ),
            if (routeLinePoints.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: routeLinePoints,
                    strokeWidth: 5.0,
                    color: widget.primaryPolyline.isNotEmpty
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: 0.55),
                  ),
                ],
              ),
            if (gps.hasCoordinates && gps.accuracyMeters != null)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: gps.position!,
                    radius: (gps.accuracyMeters!).clamp(18.0, 120.0),
                    useRadiusInMeter: true,
                    color: AppColors.primary.withValues(alpha: 0.14),
                    borderColor: AppColors.primary.withValues(alpha: 0.5),
                    borderStrokeWidth: 1.5,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (widget.startPoint != null)
                  Marker(
                    point: widget.startPoint!,
                    width: 44,
                    height: 44,
                    child: Tooltip(
                      message: 'Start: ${widget.startLabel}',
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.success,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'S',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final stop in visibleStops)
                  Marker(
                    point: stop.latLng,
                    width: 46,
                    height: 52,
                    child: GestureDetector(
                      onTap: () => widget.onStopTap?.call(stop),
                      child: _StopMarkerPin(
                        stop: stop,
                        isCurrent: stop.id == widget.currentStopId,
                      ),
                    ),
                  ),
                for (final dest in widget.exploreDestinations)
                  Marker(
                    point: LatLng(dest.latitude, dest.longitude),
                    width: 38,
                    height: 38,
                    child: GestureDetector(
                      onTap: () => widget.onDestinationTap?.call(dest),
                      child: Tooltip(
                        message: dest.name,
                        child: Container(
                          decoration: BoxDecoration(
                            color: dest.isIndoor
                                ? AppColors.success
                                : AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            dest.isIndoor
                                ? Icons.museum_rounded
                                : Icons.place_rounded,
                            color: Colors.white,
                            size: 19,
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final place in widget.nearbyPlaces)
                  Marker(
                    point: place.latLng,
                    width: 34,
                    height: 34,
                    child: GestureDetector(
                      onTap: () => widget.onNearbyPlaceTap?.call(place),
                      child: Tooltip(
                        message: '${place.name} (${place.category})',
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.warning,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.local_activity_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final hotel in widget.hotels)
                  Marker(
                    point: LatLng(hotel.latitude, hotel.longitude),
                    width: 36,
                    height: 36,
                    child: GestureDetector(
                      onTap: () => widget.onHotelTap?.call(hotel),
                      child: Tooltip(
                        message: 'Hotel: ${hotel.name}',
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF3949AB),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.hotel_rounded,
                            color: Colors.white,
                            size: 17,
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final rest in widget.restaurants)
                  Marker(
                    point: LatLng(rest.latitude, rest.longitude),
                    width: 36,
                    height: 36,
                    child: GestureDetector(
                      onTap: () => widget.onRestaurantTap?.call(rest),
                      child: Tooltip(
                        message: 'Restaurant: ${rest.name}',
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFE65100),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.restaurant_rounded,
                            color: Colors.white,
                            size: 17,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (gps.hasCoordinates)
                  Marker(
                    point: gps.position!,
                    width: 44,
                    height: 44,
                    child: Tooltip(
                      message: LocationFormatter.formatLocationName(
                        gps.locationName,
                        fallback: 'Current Location',
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.22),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black38,
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),

        // Always-visible OpenStreetMap attribution
        Positioned(
          bottom: 6,
          right: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              tileService.attributionText,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),

        // Top-left GPS & Route Status chip
        if (widget.showGpsOverlay)
          Positioned(
            top: 12,
            left: 12,
            right: 68,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _GpsStatusPill(
                  gps: gps,
                  onTap: _handleRecenterGps,
                  onOpenSettings: () => gps.status == LocationStatus.serviceDisabled
                      ? ref.read(gpsProvider.notifier).openLocationSettings()
                      : ref.read(gpsProvider.notifier).openAppSettings(),
                ),
                if (widget.isLoadingRoute)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Calculating OSRM road route...',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (widget.routeError != null && !widget.isLoadingRoute)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warningLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.warning),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 6),
                        const Flexible(
                          child: Text(
                            'OSRM offline — showing fallback estimate',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.navy,
                            ),
                          ),
                        ),
                        if (widget.onRetryRoute != null) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: widget.onRetryRoute,
                            child: const Text(
                              'Retry',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (_tileErrorCount >= 3)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.dangerLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Some OSM map tiles failed to load. Check internet connection.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),

        // Top-right Full Screen, Zoom, Fit & Map-Type (Normal / Satellite) controls
        Positioned(
          top: compactControls ? 8 : 12,
          right: ultraShort ? 68 : 12,
          child: compactControls
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = controlButtons.length - 1; i >= 0; i--) ...[
                      controlButtons[i],
                      if (i > 0) const SizedBox(width: 6),
                    ],
                  ],
                )
              : Column(
                  children: [
                    for (var i = 0; i < controlButtons.length; i++) ...[
                      controlButtons[i],
                      if (i < controlButtons.length - 1)
                        const SizedBox(height: 6),
                    ],
                  ],
                ),
        ),

        // Bottom-left quick Satellite / Normal Map pill
        Positioned(
          bottom: 8,
          left: 8,
          child: Material(
            color: Colors.white.withValues(alpha: 0.94),
            elevation: 2,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => ref.read(mapViewTypeProvider.notifier).toggle(),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      viewType == MapViewType.satellite
                          ? Icons.satellite_alt_rounded
                          : Icons.map_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      viewType == MapViewType.satellite
                          ? 'Satellite'
                          : 'Normal',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Floating button to return to the current GPS location
        Positioned(
          bottom: compactControls ? 14 : 28,
          right: 12,
          child: FloatingActionButton.small(
            heroTag: null,
            tooltip: 'Center on GPS',
            backgroundColor: Colors.white,
            foregroundColor:
                gps.hasCoordinates ? AppColors.primary : AppColors.navy,
            onPressed: _handleRecenterGps,
            child: gps.status == LocationStatus.loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location_rounded),
          ),
        ),
      ],
    );
      },
    );
  }
}

class _StopMarkerPin extends StatelessWidget {
  const _StopMarkerPin({required this.stop, required this.isCurrent});

  final TourStop stop;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final Color bgColor;
    if (stop.status == StopStatus.completed) {
      bgColor = AppColors.success;
    } else if (stop.status == StopStatus.skipped) {
      bgColor = Colors.grey.shade600;
    } else if (isCurrent) {
      bgColor = const Color(0xFFF97316); // Orange: Current destination
    } else {
      bgColor = AppColors.primary; // Blue: Upcoming destination
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: isCurrent ? 36 : 32,
          height: isCurrent ? 36 : 32,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white,
              width: isCurrent ? 3 : 2,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 5,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: stop.status == StopStatus.completed
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
              : Text(
                  '${stop.seq}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ],
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 40,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.95),
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: size < 36 ? 18 : 20,
              color: AppColors.navy,
            ),
          ),
        ),
      ),
    );
  }
}

class _GpsStatusPill extends StatelessWidget {
  const _GpsStatusPill({
    required this.gps,
    required this.onTap,
    required this.onOpenSettings,
  });

  final GpsSnapshot gps;
  final VoidCallback onTap;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final String label;
    final Color iconColor;

    switch (gps.status) {
      case LocationStatus.loading:
        label = 'Acquiring GPS fix...';
        iconColor = AppColors.primary;
      case LocationStatus.ready:
        final acc = gps.accuracyMeters?.round() ?? 0;
        final cleanLocation = LocationFormatter.formatLocationName(
          gps.locationName,
          fallback: 'Current Location',
        );
        label = acc > 0 ? '$cleanLocation (±${acc}m)' : cleanLocation;
        iconColor = AppColors.success;
      case LocationStatus.poorAccuracy:
        final acc = gps.accuracyMeters?.round() ?? 0;
        final cleanLocation = LocationFormatter.formatLocationName(
          gps.locationName,
          fallback: 'Current Location',
        );
        label = 'Weak GPS (±${acc}m) · $cleanLocation';
        iconColor = AppColors.warning;
      case LocationStatus.serviceDisabled:
        label = 'GPS disabled — tap to enable';
        iconColor = AppColors.danger;
      case LocationStatus.permissionDenied:
        label = 'Permission denied — tap to allow';
        iconColor = AppColors.danger;
      case LocationStatus.permissionPermanentlyDenied:
        label = 'Permission blocked — tap for Settings';
        iconColor = AppColors.danger;
      case LocationStatus.timeout:
        label = 'GPS timed out — tap to retry';
        iconColor = AppColors.danger;
      case LocationStatus.error:
        label = 'GPS unavailable — tap to retry';
        iconColor = AppColors.danger;
      case LocationStatus.initial:
        label = 'Detecting GPS location...';
        iconColor = AppColors.primary;
    }

    final needsSettings = gps.status == LocationStatus.serviceDisabled ||
        gps.status == LocationStatus.permissionPermanentlyDenied;

    return GestureDetector(
      onTap: needsSettings ? onOpenSettings : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.my_location_rounded, size: 15, color: iconColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared mutable holder that preserves exact map center & zoom across
/// normal <-> full-screen transitions (including system back & swipe-back).
class MapCameraHolder {
  MapCameraHolder(this.center, this.zoom);
  LatLng center;
  double zoom;
}

class _FullScreenOsmMapPage extends StatelessWidget {
  const _FullScreenOsmMapPage({
    required this.source,
    required this.cameraHolder,
  });

  final OsmTripMap source;
  final MapCameraHolder cameraHolder;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: OsmTripMap(
          initialCenter: cameraHolder.center,
          initialZoom: cameraHolder.zoom,
          startPoint: source.startPoint,
          startLabel: source.startLabel,
          stops: source.stops,
          currentStopId: source.currentStopId,
          exploreDestinations: source.exploreDestinations,
          nearbyPlaces: source.nearbyPlaces,
          primaryPolyline: source.primaryPolyline,
          alternativeRoutes: source.alternativeRoutes,
          selectedRouteIndex: source.selectedRouteIndex,
          isLoadingRoute: source.isLoadingRoute,
          routeError: source.routeError,
          onRetryRoute: source.onRetryRoute,
          onSelectAlternativeRoute: source.onSelectAlternativeRoute,
          onStopTap: source.onStopTap,
          onDestinationTap: source.onDestinationTap,
          onNearbyPlaceTap: source.onNearbyPlaceTap,
          onRecenterGps: source.onRecenterGps,
          showGpsOverlay: source.showGpsOverlay,
          fitBoundsOnLoad: false,
          autoFetchGps: false,
          autoCenterOnGps: false,
          followUserLocation: source.followUserLocation,
          onUserPan: source.onUserPan,
          hotels: source.hotels,
          restaurants: source.restaurants,
          onHotelTap: source.onHotelTap,
          onRestaurantTap: source.onRestaurantTap,
          showFullScreenButton: true,
          isFullScreen: true,
          onCameraChanged: (cam) {
            cameraHolder.center = cam.center;
            cameraHolder.zoom = cam.zoom;
          },
          onFullScreenToggle: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }
}
