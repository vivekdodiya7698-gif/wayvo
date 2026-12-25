import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/maps/location_service.dart';
import '../../../core/maps/map_config.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/maps/map_tile_service.dart';
import '../../../core/services/voice_guidance_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../stays/presentation/stays_provider.dart';
import '../../weather/presentation/weather_provider.dart';
import '../data/fuel_calculator_model.dart';
import '../data/fuel_route_service.dart';
import '../data/tour_model.dart';
import 'animated_vehicle_marker.dart';
import 'navigation_provider.dart';
import 'tour_provider.dart';

/// Dedicated full-screen Live Navigation Mode with:
/// - Full-screen interactive map (Normal & Satellite)
/// - Road-snapped, heading-rotated animated selected vehicle marker driven by real GPS
/// - Dynamic top turn-by-turn instruction card & current road name
/// - Off-route warning & automatic rerouting without changing destination
/// - Optional voice guidance (mute/unmute)
/// - Nearby fuel / EV charging stations along the route
/// - Arrival overlay supporting multi-stop continuation
/// - Clean Exit that preserves route, progress, and active trip tracking
class LiveNavigationScreen extends ConsumerStatefulWidget {
  const LiveNavigationScreen({super.key});

  @override
  ConsumerState<LiveNavigationScreen> createState() =>
      _LiveNavigationScreenState();
}

class _LiveNavigationScreenState extends ConsumerState<LiveNavigationScreen>
    with WidgetsBindingObserver {
  final MapController _mapController = MapController();
  bool _mapReady = false;
  bool _showFuelStations = false;
  bool _hasFittedInitial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tour = ref.read(tourSessionProvider).activeTour;
      if (tour != null && tour.status == TourStatus.active) {
        ref.read(navigationProvider.notifier).setFollowCamera(true);
        ref.read(gpsProvider.notifier).startLiveTracking();
        final pts = tour.routePolyline.isNotEmpty
            ? tour.routePolyline
            : [
                if (tour.startLatLng != null) tour.startLatLng!,
                ...tour.visibleStops.map((s) => s.latLng),
              ];
        if (pts.isNotEmpty) {
          ref.read(fuelRouteOverviewProvider.notifier).refreshForRoute(pts);
        }
      }
      final gps = ref.read(gpsProvider);
      if (gps.hasCoordinates) {
        ref.read(navigationProvider.notifier).processGpsUpdate(gps);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final tour = ref.read(tourSessionProvider).activeTour;
      if (tour != null && tour.status == TourStatus.active) {
        ref.read(gpsProvider.notifier).refreshCurrentLocation(
              requestPermission: false,
            );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _zoomBy(double delta) {
    if (!_mapReady) return;
    final cam = _mapController.camera;
    _mapController.move(cam.center, (cam.zoom + delta).clamp(3.0, 19.0));
  }

  void _recenterOnVehicle(LatLng? target) {
    ref.read(navigationProvider.notifier).setFollowCamera(true);
    if (_mapReady && target != null) {
      final currentZoom = _mapController.camera.zoom;
      _mapController.move(target, currentZoom < 14.5 ? 16.0 : currentZoom);
    } else {
      ref.read(gpsProvider.notifier).refreshCurrentLocation();
    }
  }

  void _fitRoute(Tour tour, GpsSnapshot gps) {
    if (!_mapReady) return;
    final pts = <LatLng>[
      if (gps.hasCoordinates) gps.position!,
      if (tour.startLatLng != null) tour.startLatLng!,
      ...tour.visibleStops.map((s) => s.latLng),
      ...tour.routePolyline,
    ];
    if (pts.length >= 2) {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(pts),
          padding: const EdgeInsets.fromLTRB(48, 140, 48, 220),
        ),
      );
    } else if (pts.length == 1) {
      _mapController.move(pts.first, 15.0);
    }
  }

  void _exitNavigation() {
    // Preserve selected route, visited stops, trip progress, and active tracking.
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/live-map');
    }
  }

  Future<void> _confirmEndTrip() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Trip?'),
        content: const Text(
          'Your visited stops and travelled distance will be saved to Trip History.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('End Trip'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(gpsProvider.notifier).stopLiveTracking();
    final nav = ref.read(navigationProvider);
    ref
        .read(tourSessionProvider.notifier)
        .endActiveTour(actualDistanceKm: nav.distanceTravelledKm);
    ref.read(navigationProvider.notifier).resetSession();
    if (mounted) {
      context.go('/tour-summary');
    }
  }

  void _showStationDetailsSheet(RouteFuelStation station) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: station.isEvCharging
                      ? AppColors.successLight
                      : AppColors.primaryLight,
                  child: Icon(
                    station.isEvCharging
                        ? Icons.ev_station_rounded
                        : Icons.local_gas_station_rounded,
                    color: station.isEvCharging
                        ? AppColors.success
                        : AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        station.name,
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                      Text(
                        '${station.distanceFromRouteKm.toStringAsFixed(1)} km from route · ${station.supportedFuels.map((f) => f.label).join(', ')}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (station.address.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                station.address,
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 6),
            Text(
              station.verifiedPriceLabel ?? station.priceStatusNote,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDistanceKm(double km, bool useMiles) {
    if (useMiles) {
      return '${(km * 0.621371).toStringAsFixed(1)} mi';
    }
    return '${km.toStringAsFixed(1)} km';
  }

  String _formatSpeed(double kmh, bool useMiles) {
    if (useMiles) {
      return '${(kmh * 0.621371).round()} mph';
    }
    return '${kmh.round()} km/h';
  }

  String _formatTurnDist(double meters, bool useMiles) {
    if (meters <= 0) return 'Ahead';
    if (useMiles) {
      final miles = meters / 1609.34;
      if (miles >= 0.2) return '${miles.toStringAsFixed(1)} mi';
      return '${(meters * 3.28084).round()} ft';
    }
    if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(1)} km';
    return '${meters.round()} m';
  }

  @override
  Widget build(BuildContext context) {
    final tour = ref.watch(tourSessionProvider).activeTour;
    final gps = ref.watch(gpsProvider);
    final nav = ref.watch(navigationProvider);
    final tileService = ref.watch(mapTileServiceProvider);
    final viewType = ref.watch(mapViewTypeProvider);
    final voiceEnabled = ref.watch(voiceNavigationEnabledProvider);
    final travelMode = ref.watch(staysProvider).preferences.travelMode;
    final fuelType = ref.watch(fuelCalculatorProvider).fuelType;
    final fuelStationsState = ref.watch(fuelRouteOverviewProvider);
    final liveGpsWeather = ref.watch(currentGpsWeatherProvider).value;
    final user = ref.watch(authProvider).user;

    if (tour == null) {
      return Scaffold(
        backgroundColor: AppColors.navy,
        appBar: AppBar(title: const Text('Navigation')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.navigation_outlined,
                  size: 48,
                  color: Colors.white70,
                ),
                const SizedBox(height: 12),
                const Text(
                  'No active route selected',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Back to Trips',
                  onPressed: _exitNavigation,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Real GPS marker position only (never simulate when GPS is unavailable).
    final vehiclePos = gps.hasCoordinates
        ? (nav.snappedPosition ?? gps.position)
        : null;

    ref.listen<NavigationState>(navigationProvider, (prev, next) {
      if (!_mapReady || !next.followCamera || !gps.hasCoordinates) return;
      final followTarget = next.snappedPosition ?? gps.position;
      if (followTarget != null && prev?.snappedPosition != followTarget) {
        final zoom = _mapController.camera.zoom;
        _mapController.move(followTarget, zoom < 14.5 ? 16.0 : zoom);
      }
    });

    final visibleStops = tour.visibleStops;
    final currentStop = tour.currentStop;
    final routeLine = tour.routePolyline.isNotEmpty
        ? tour.routePolyline
        : <LatLng>[
            if (tour.startLatLng != null) tour.startLatLng!,
            ...visibleStops.map((s) => s.latLng),
          ];

    final remainingKm = nav.remainingRouteDistanceMeters > 0
        ? nav.remainingRouteDistanceMeters / 1000.0
        : (nav.distanceToNextStopMeters > 0
            ? nav.distanceToNextStopMeters / 1000.0
            : tour.remainingKm);

    final etaMinutes = nav.etaToNextStopMinutes > 0
        ? nav.etaToNextStopMinutes
        : tour.totalMinutes;
    final etaClock = nav.estimatedArrivalTime ??
        DateTime.now().add(Duration(minutes: etaMinutes));

    final relevantStations = fuelStationsState.stations.where((s) {
      if (fuelType == FuelType.ev) return s.isEvCharging;
      return true;
    }).toList();

    final initialCenter = vehiclePos ??
        currentStop?.latLng ??
        tour.startLatLng ??
        MapConfig.indiaCenter;

    final hasGpsIssue = !gps.hasCoordinates ||
        gps.status == LocationStatus.permissionDenied ||
        gps.status == LocationStatus.permissionPermanentlyDenied ||
        gps.status == LocationStatus.serviceDisabled ||
        gps.status == LocationStatus.timeout ||
        gps.status == LocationStatus.poorAccuracy ||
        gps.status == LocationStatus.error;

    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: AppColors.navy,
        body: Stack(
          children: [
            // 1. FULL-SCREEN MAP
            Positioned.fill(
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: initialCenter,
                  initialZoom: vehiclePos != null ? 16.0 : 12.0,
                  minZoom: tileService.minZoom,
                  maxZoom: tileService.maxZoom,
                  onPositionChanged: (camera, hasGesture) {
                    if (hasGesture && nav.followCamera) {
                      ref
                          .read(navigationProvider.notifier)
                          .setFollowCamera(false);
                    }
                  },
                  onMapReady: () {
                    _mapReady = true;
                    if (!_hasFittedInitial) {
                      _hasFittedInitial = true;
                      if (vehiclePos != null) {
                        _mapController.move(vehiclePos, 16.0);
                      } else {
                        _fitRoute(tour, gps);
                      }
                    }
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate: tileService.tileUrlTemplate,
                    userAgentPackageName: tileService.userAgentPackageName,
                    tileProvider: tileService.buildTileProvider(),
                  ),
                  if (tour.alternativeRoutes.length > 1)
                    PolylineLayer(
                      polylines: [
                        for (var i = 0; i < tour.alternativeRoutes.length; i++)
                          if (i != tour.selectedRouteIndex &&
                              tour.alternativeRoutes[i].polylinePoints.length >=
                                  2)
                            Polyline(
                              points: tour.alternativeRoutes[i].polylinePoints,
                              strokeWidth: 4.5,
                              color: AppColors.textSecondary
                                  .withValues(alpha: 0.45),
                            ),
                      ],
                    ),
                  if (routeLine.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: routeLine,
                          strokeWidth: 9.0,
                          color: Colors.white.withValues(alpha: 0.88),
                        ),
                        Polyline(
                          points: routeLine,
                          strokeWidth: 6.0,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  if (gps.hasCoordinates && gps.accuracyMeters != null)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: gps.position!,
                          radius: gps.accuracyMeters!.clamp(12.0, 120.0),
                          useRadiusInMeter: true,
                          color: AppColors.primary.withValues(alpha: 0.14),
                          borderColor: AppColors.primary.withValues(alpha: 0.4),
                          borderStrokeWidth: 1.5,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (tour.startLatLng != null)
                        Marker(
                          point: tour.startLatLng!,
                          width: 34,
                          height: 34,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.success,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'S',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      for (final stop in visibleStops)
                        Marker(
                          point: stop.latLng,
                          width: 40,
                          height: 40,
                          child: Tooltip(
                            message: stop.name,
                            child: Container(
                              decoration: BoxDecoration(
                                color: stop.status == StopStatus.completed
                                    ? AppColors.success
                                    : (stop.id == currentStop?.id
                                        ? const Color(0xFFF97316)
                                        : AppColors.primary),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: stop.id == currentStop?.id ? 3 : 2,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: stop.status == StopStatus.completed
                                  ? const Icon(
                                      Icons.check_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    )
                                  : Text(
                                      '${stop.seq}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      if (_showFuelStations)
                        for (final st in relevantStations)
                          Marker(
                            point: LatLng(st.latitude, st.longitude),
                            width: 34,
                            height: 34,
                            child: GestureDetector(
                              onTap: () => _showStationDetailsSheet(st),
                              child: Tooltip(
                                message: st.name,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: st.isEvCharging
                                        ? AppColors.success
                                        : const Color(0xFF0F766E),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: Icon(
                                    st.isEvCharging
                                        ? Icons.ev_station_rounded
                                        : Icons.local_gas_station_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                  // Animated selected vehicle marker aligned with road & direction of travel
                  AnimatedVehicleLayer(
                    targetPosition: vehiclePos,
                    targetBearingDegrees: nav.bearingDegrees,
                    travelMode: travelMode,
                    fuelType: fuelType,
                    isSnappedToRoute: nav.isSnappedToRoute,
                  ),
                ],
              ),
            ),

            // 2. TOP TURN INSTRUCTION CARD + OFF-ROUTE / GPS STATUS BANNERS
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _NavInstructionCard(
                        nav: nav,
                        turnDistanceLabel: _formatTurnDist(
                          nav.distanceToNextTurnMeters,
                          user.useMiles,
                        ),
                        destinationName:
                            currentStop?.name ?? tour.finalDestinationStop?.name,
                        onExit: _exitNavigation,
                      ),
                      if (liveGpsWeather?.isTestMode == true) ...[
                        const SizedBox(height: 8),
                        _StatusBanner(
                          color: AppColors.warning,
                          icon: Icons.science_rounded,
                          text:
                              'TEST WEATHER MODE · ${liveGpsWeather!.condition} ${liveGpsWeather.temperatureC.round()}°C (Simulated)',
                        ),
                      ],
                      if (nav.isOffRoute) ...[
                        const SizedBox(height: 8),
                        _StatusBanner(
                          color: AppColors.danger,
                          icon: Icons.alt_route_rounded,
                          text:
                              'Off route (${nav.distanceOffRouteMeters.round()} m) — recalculating...',
                          actionLabel: 'Recalculate',
                          onAction: () => ref
                              .read(tourSessionProvider.notifier)
                              .recalculateActiveRoute(fromOrigin: gps.position),
                        ),
                      ],
                      if (hasGpsIssue) ...[
                        const SizedBox(height: 8),
                        _StatusBanner(
                          color: gps.status == LocationStatus.poorAccuracy
                              ? AppColors.warning
                              : AppColors.navy,
                          icon: gps.hasCoordinates
                              ? Icons.gps_not_fixed_rounded
                              : Icons.location_off_rounded,
                          text: gps.message ??
                              'Waiting for live GPS signal — vehicle updates when GPS is available.',
                          actionLabel:
                              gps.status == LocationStatus.serviceDisabled ||
                                      gps.status ==
                                          LocationStatus
                                              .permissionPermanentlyDenied
                                  ? 'Settings'
                                  : 'Retry',
                          onAction: () {
                            if (gps.status == LocationStatus.serviceDisabled) {
                              ref
                                  .read(gpsProvider.notifier)
                                  .openLocationSettings();
                            } else if (gps.status ==
                                LocationStatus.permissionPermanentlyDenied) {
                              ref.read(gpsProvider.notifier).openAppSettings();
                            } else {
                              ref.read(gpsProvider.notifier).startLiveTracking();
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            // 3. RIGHT-SIDE MAP CONTROLS (Zoom, Fit Route, Normal/Satellite)
            Positioned(
              right: 12,
              bottom: 226,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RoundMapButton(
                    icon: Icons.add_rounded,
                    tooltip: 'Zoom in',
                    onTap: () => _zoomBy(1.0),
                  ),
                  const SizedBox(height: 8),
                  _RoundMapButton(
                    icon: Icons.remove_rounded,
                    tooltip: 'Zoom out',
                    onTap: () => _zoomBy(-1.0),
                  ),
                  const SizedBox(height: 8),
                  _RoundMapButton(
                    icon: Icons.fit_screen_rounded,
                    tooltip: 'Fit entire route',
                    onTap: () => _fitRoute(tour, gps),
                  ),
                  const SizedBox(height: 8),
                  _RoundMapButton(
                    icon: viewType == MapViewType.satellite
                        ? Icons.map_outlined
                        : Icons.satellite_alt_rounded,
                    tooltip: viewType == MapViewType.satellite
                        ? 'Switch to Normal Map'
                        : 'Switch to Satellite Map',
                    onTap: () =>
                        ref.read(mapViewTypeProvider.notifier).toggle(),
                  ),
                ],
              ),
            ),

            // 4. ARRIVAL OVERLAY (MULTI-STOP AWARE)
            if (nav.arrivedStopName != null)
              Positioned(
                left: 14,
                right: 14,
                bottom: 205,
                child: _ArrivalOverlayCard(
                  destinationName: nav.arrivedStopName!,
                  hasNextStop: currentStop != null,
                  nextStopName: currentStop?.name,
                  onContinue: () {
                    ref
                        .read(navigationProvider.notifier)
                        .dismissArrivalOverlay();
                    if (currentStop != null && gps.hasCoordinates) {
                      ref
                          .read(tourSessionProvider.notifier)
                          .recalculateActiveRoute(fromOrigin: gps.position);
                    }
                  },
                  onSummary: () => context.push('/tour-summary'),
                  onEndTrip: _confirmEndTrip,
                ),
              ),

            // 5. BOTTOM METRICS & CONTROLS PANEL
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 10, bottom: 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            tileService.attributionText,
                            style: const TextStyle(
                              fontSize: 9.5,
                              color: AppColors.navy,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _BottomMetric(
                                  value: DurationFormatter.formatHoursMinutes(
                                    etaMinutes,
                                  ),
                                  label:
                                      'ETA ${DurationFormatter.formatLocalTime(etaClock)}',
                                  highlight: true,
                                ),
                              ),
                              Expanded(
                                child: _BottomMetric(
                                  value: _formatDistanceKm(
                                    remainingKm,
                                    user.useMiles,
                                  ),
                                  label: 'Remaining',
                                ),
                              ),
                              Expanded(
                                child: _BottomMetric(
                                  value: gps.hasCoordinates
                                      ? _formatSpeed(
                                          nav.currentSpeedKmh,
                                          user.useMiles,
                                        )
                                      : '--',
                                  label: 'Speed',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (nav.progressPercent / 100.0)
                                  .clamp(0.0, 1.0),
                              minHeight: 4,
                              backgroundColor: AppColors.background,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      vehicleIconFor(
                                        travelMode,
                                        fuelType: fuelType,
                                      ),
                                      size: 14,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      vehicleLabelFor(
                                        travelMode,
                                        fuelType: fuelType,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _BarActionButton(
                                    icon: voiceEnabled
                                        ? Icons.volume_up_rounded
                                        : Icons.volume_off_rounded,
                                    label: voiceEnabled ? 'Voice' : 'Muted',
                                    active: voiceEnabled,
                                    onTap: () => ref
                                        .read(
                                          voiceNavigationEnabledProvider
                                              .notifier,
                                        )
                                        .toggle(),
                                  ),
                                  const SizedBox(width: 5),
                                  _BarActionButton(
                                    icon: fuelType == FuelType.ev
                                        ? Icons.ev_station_rounded
                                        : Icons.local_gas_station_rounded,
                                    label:
                                        fuelType == FuelType.ev ? 'EV' : 'Fuel',
                                    active: _showFuelStations,
                                    onTap: () => setState(
                                      () => _showFuelStations =
                                          !_showFuelStations,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  _BarActionButton(
                                    icon: Icons.my_location_rounded,
                                    label: 'Recenter',
                                    active: nav.followCamera,
                                    onTap: () =>
                                        _recenterOnVehicle(vehiclePos),
                                  ),
                                  const SizedBox(width: 5),
                                  _BarActionButton(
                                    icon: Icons.close_rounded,
                                    label: 'Exit',
                                    danger: true,
                                    onTap: _exitNavigation,
                                  ),
                                ],
                              ),
                            ],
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
      ),
    );
  }
}

class _NavInstructionCard extends StatelessWidget {
  const _NavInstructionCard({
    required this.nav,
    required this.turnDistanceLabel,
    required this.destinationName,
    required this.onExit,
  });

  final NavigationState nav;
  final String turnDistanceLabel;
  final String? destinationName;
  final VoidCallback onExit;

  IconData _maneuverIcon() {
    final type = nav.nextManeuverType.toLowerCase();
    final mod = nav.nextManeuverModifier.toLowerCase();
    if (type == 'arrive') return Icons.flag_rounded;
    if (type.contains('roundabout') || type.contains('rotary')) {
      return Icons.roundabout_right_rounded;
    }
    if (mod.contains('left')) return Icons.turn_left_rounded;
    if (mod.contains('right')) return Icons.turn_right_rounded;
    return Icons.straight_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = nav.isOffRoute ? AppColors.danger : AppColors.navy;
    return Material(
      color: bgColor,
      elevation: 6,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_maneuverIcon(), color: Colors.white, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    turnDistanceLabel,
                    style: const TextStyle(
                      color: Color(0xFF93C5FD),
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    nav.nextInstruction,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (nav.currentRoadName.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        nav.currentRoadName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                        ),
                      ),
                    )
                  else if (destinationName != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'Toward $destinationName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Exit navigation',
              onPressed: onExit,
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.color,
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final Color color;
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (actionLabel != null && onAction != null)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 30),
                ),
                child: Text(
                  actionLabel!,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ArrivalOverlayCard extends StatelessWidget {
  const _ArrivalOverlayCard({
    required this.destinationName,
    required this.hasNextStop,
    this.nextStopName,
    required this.onContinue,
    required this.onSummary,
    required this.onEndTrip,
  });

  final String destinationName;
  final bool hasNextStop;
  final String? nextStopName;
  final VoidCallback onContinue;
  final VoidCallback onSummary;
  final VoidCallback onEndTrip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 8,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppColors.successLight,
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'You have arrived!',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      Text(
                        destinationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (hasNextStop)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onSummary,
                      child: const Text('Summary'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: onContinue,
                      icon: const Icon(Icons.navigation_rounded, size: 17),
                      label: Text(
                        nextStopName != null
                            ? 'Continue to $nextStopName'
                            : 'Next Destination',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onSummary,
                      child: const Text('Trip Summary'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onEndTrip,
                      icon: const Icon(Icons.flag_rounded, size: 17),
                      label: const Text('End Trip'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _RoundMapButton extends StatelessWidget {
  const _RoundMapButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.95),
      elevation: 3,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: AppColors.navy, size: 21),
        constraints: const BoxConstraints.tightFor(width: 42, height: 42),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _BottomMetric extends StatelessWidget {
  const _BottomMetric({
    required this.value,
    required this.label,
    this.highlight = false,
  });

  final String value;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: highlight ? AppColors.primary : AppColors.navy,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _BarActionButton extends StatelessWidget {
  const _BarActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final fg = danger
        ? AppColors.danger
        : (active ? AppColors.primary : AppColors.navy);
    final bg = danger
        ? AppColors.dangerLight
        : (active ? AppColors.primaryLight : AppColors.background);

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: fg),
            const SizedBox(height: 1),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
