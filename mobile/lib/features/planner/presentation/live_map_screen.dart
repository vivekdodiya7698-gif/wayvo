import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/maps/geocoding_service.dart';
import '../../../core/maps/map_config.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/services/voice_guidance_service.dart';
import '../../../core/services/weather_service.dart';
import '../../../core/state/data_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/osm_trip_map.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/weather_badge.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../destinations/data/destination_model.dart';
import '../../destinations/presentation/destinations_provider.dart';
import '../../stays/presentation/stays_provider.dart';
import '../../weather/data/weather_model.dart';
import '../../weather/presentation/weather_alert_dialog.dart';
import '../../weather/presentation/weather_along_route_sheet.dart';
import '../../weather/presentation/weather_provider.dart';
import '../data/fuel_calculator_model.dart';
import '../data/tour_model.dart';
import '../data/trip_expense_service.dart';
import 'fuel_and_sharing_sheets.dart';
import 'navigation_provider.dart';
import 'tour_provider.dart';
import 'trip_expense_widgets.dart';

/// Live Map & Multi-Destination Route Panel powered by OpenStreetMap +
/// flutter_map + OSRM + Geolocator + Socket.IO (zero Google Maps).
class LiveMapScreen extends ConsumerStatefulWidget {
  const LiveMapScreen({super.key});

  @override
  ConsumerState<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends ConsumerState<LiveMapScreen> {
  final MapController _mapController = MapController();
  bool _isLiveNavigating = false;
  bool _panelExpanded = false;
  TourStop? _selectedMarkerStop;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tour = ref.read(tourSessionProvider).activeTour;
      if (tour != null) {
        _refreshRouteWeather(tour);
        if (tour.status == TourStatus.active) {
          setState(() => _isLiveNavigating = true);
          ref.read(navigationProvider.notifier).setFollowCamera(true);
          ref.read(gpsProvider.notifier).startLiveTracking();
        }
      }
    });
  }

  void _refreshRouteWeather(Tour tour) {
    final reqs = <RouteWeatherStopRequest>[];
    var cursor = DateTime.now();
    if (tour.startLat != null && tour.startLng != null) {
      reqs.add(
        RouteWeatherStopRequest(
          name: tour.startName,
          latitude: tour.startLat!,
          longitude: tour.startLng!,
          eta: cursor,
        ),
      );
    }
    for (final stop in tour.visibleStops) {
      cursor = cursor.add(Duration(minutes: stop.driveMinutesFromPrev));
      reqs.add(
        RouteWeatherStopRequest(
          name: stop.name,
          latitude: stop.latitude,
          longitude: stop.longitude,
          eta: cursor,
          destinationId: stop.destination.id,
        ),
      );
    }
    if (reqs.isNotEmpty) {
      ref.read(routeWeatherProvider.notifier).refreshForStops(reqs);
    }
  }

  Future<void> _confirmAndEndTrip() async {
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
            child: const Text('Keep Driving'),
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
      setState(() => _isLiveNavigating = false);
      context.push('/tour-summary');
    }
  }

  String _formatDistance(double km, bool useMiles) {
    if (useMiles) {
      return '${(km * 0.621371).toStringAsFixed(1)} mi';
    }
    return '${km.toStringAsFixed(1)} km';
  }

  Future<void> _toggleNavigation(Tour tour) async {
    if (_isLiveNavigating) {
      await ref.read(gpsProvider.notifier).stopLiveTracking();
      if (mounted) setState(() => _isLiveNavigating = false);
      return;
    }

    await ref.read(gpsProvider.notifier).startLiveTracking();
    final gps = ref.read(gpsProvider);
    if (gps.hasCoordinates && mounted) {
      _mapController.move(gps.position!, 13.5);
    }
    if (mounted) {
      setState(() => _isLiveNavigating = true);
      final target = tour.currentStop;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            target != null
                ? 'Live GPS navigation active toward ${target.destination.name}'
                : 'Live GPS tracking active',
          ),
          action: target != null
              ? SnackBarAction(
                  label: 'OSM Web',
                  onPressed: () => _openExternalOsmDirections(
                    gps.position ?? tour.startLatLng,
                    target.latLng,
                  ),
                )
              : null,
        ),
      );
    }
  }

  Future<void> _openFullScreenLiveMap() async {
    var startCenter = MapConfig.indiaCenter;
    var startZoom = 6.5;
    try {
      startCenter = _mapController.camera.center;
      startZoom = _mapController.camera.zoom;
    } catch (_) {}

    final camHolder = MapCameraHolder(startCenter, startZoom);
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _FullScreenLiveMapPage(
          cameraHolder: camHolder,
          isLiveNavigatingInitial: _isLiveNavigating,
          onLiveNavigatingChanged: (val) {
            if (mounted) setState(() => _isLiveNavigating = val);
          },
          onOpenRouteSheet: (tour, useMiles) =>
              _openRouteManagerSheet(tour, useMiles),
          onOpenDirections: _openExternalOsmDirections,
        ),
      ),
    );
    if (mounted) {
      try {
        _mapController.move(camHolder.center, camHolder.zoom);
      } catch (_) {}
    }
  }

  Future<void> _openExternalOsmDirections(LatLng? origin, LatLng dest) async {
    final uri = origin != null
        ? Uri.parse(
            'https://www.openstreetmap.org/directions?engine=fossgis_osrm_car&route=${origin.latitude}%2C${origin.longitude}%3B${dest.latitude}%2C${dest.longitude}',
          )
        : Uri.parse(
            'https://www.openstreetmap.org/?mlat=${dest.latitude}&mlon=${dest.longitude}#map=15/${dest.latitude}/${dest.longitude}',
          );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openAddStopSheet({bool asFinalDestination = false, bool asStartPoint = false}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PlacePickerSheet(
        title: asStartPoint
            ? 'Change starting point'
            : (asFinalDestination ? 'Change final destination' : 'Add stop to route'),
        onPick: (dest) {
          final notifier = ref.read(tourSessionProvider.notifier);
          if (asStartPoint) {
            notifier.updateStartPointOnActiveTour(
              name: '${dest.name}, ${dest.city}',
              latitude: dest.latitude,
              longitude: dest.longitude,
            );
          } else if (asFinalDestination) {
            notifier.changeFinalDestination(dest);
          } else {
            notifier.addStopToActiveTour(dest);
          }
        },
      ),
    );
  }

  void _openRouteManagerSheet(Tour tour, bool useMiles) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RouteStopsManagerSheet(
        useMiles: useMiles,
        onChangeStartPoint: () {
          Navigator.of(context).pop();
          _openAddStopSheet(asStartPoint: true);
        },
        onChangeFinalStop: () {
          Navigator.of(context).pop();
          _openAddStopSheet(asFinalDestination: true);
        },
        onAddStop: () {
          Navigator.of(context).pop();
          _openAddStopSheet();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uiMode = ref.watch(uiStateProvider);
    final tourSession = ref.watch(tourSessionProvider);
    final user = ref.watch(authProvider).user;
    final tour = tourSession.activeTour;
    final fuelSummary = ref.watch(activeTourFuelSummaryProvider);
    final stays = ref.watch(staysProvider);
    final gps = ref.watch(gpsProvider);
    final nav = ref.watch(navigationProvider);
    final voiceEnabled = ref.watch(voiceNavigationEnabledProvider);
    final routeWeather = ref.watch(routeWeatherProvider).report;
    final liveGpsWeather = ref.watch(currentGpsWeatherProvider).value;

    // Auto-navigate to Trip Summary when GPS proximity reaches the last stop
    ref.listen<TourSessionState>(tourSessionProvider, (prev, next) {
      final hadRemaining = prev?.activeTour?.currentStop != null;
      final nowTour = next.activeTour;
      if (hadRemaining &&
          nowTour != null &&
          nowTour.currentStop == null &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Final destination reached! Review your Trip Summary and tap End Tour.',
            ),
          ),
        );
        context.push('/tour-summary');
      }
    });

    final isPaused = tour?.status == TourStatus.paused;

    return Scaffold(
      appBar: AppBar(
        title: Text(tour?.title ?? 'Live tour map'),
        actions: [
          if (tour != null) ...[
            IconButton(
              tooltip: 'Share live GPS',
              onPressed: () => LiveSharingSheet.show(context),
              icon: const Icon(Icons.share_location_rounded),
            ),
            TextButton.icon(
              onPressed: () => context.push('/tour-summary'),
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: const Text('Summary'),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: StateAwareBody(
          mode: uiMode,
          emptyTitle: 'No active tour',
          emptyMessage: 'Plan a 2 to 5 stop tour to start live navigation.',
          onRetry: () => ref.read(uiStateProvider.notifier).retry(),
          child: tour == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: AppCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.route_outlined,
                            size: 46,
                            color: AppColors.primary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No active tour running',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          AppButton(
                            label: 'Plan a tour',
                            onPressed: () => context.go('/plan'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Column(
                  children: [
                    // Top metrics & quick travel tools bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.screenPadding,
                        4,
                        AppTheme.screenPadding,
                        8,
                      ),
                      child: Column(
                        children: [
                          AppCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _MetricChip(
                                    icon: Icons.route_rounded,
                                    label: _formatDistance(tour.totalKm, user.useMiles),
                                    caption: tour.isOsrmRoute ? 'OSRM road' : 'Est. road',
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _MetricChip(
                                    icon: Icons.schedule_rounded,
                                    label: tour.formattedDuration,
                                    caption:
                                        '${tour.totalDays} ${tour.totalDays == 1 ? 'day' : 'days'}',
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => FuelCalculatorSheet.show(context),
                                    child: _MetricChip(
                                      icon: Icons.local_gas_station_rounded,
                                      label:
                                          '₹${fuelSummary.fuelExpenseInr.toStringAsFixed(0)}',
                                      caption: fuelSummary.config.fuelType.label,
                                    ),
                                  ),
                                ),
                                if (tour.currentStop != null) ...[
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: () => WeatherAlertDialog.show(
                                      context,
                                      stop: tour.currentStop!,
                                    ),
                                    child: StatusBadge.danger(
                                      tour.currentStop!.destination.weather.isRisky &&
                                              !tourSession.dismissedAlertStopIds
                                                  .contains(tour.currentStop!.id)
                                          ? 'Storm'
                                          : 'Alert',
                                      icon: Icons.warning_amber_rounded,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 34,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                _ToolChip(
                                  icon: Icons.explore_outlined,
                                  label: 'Nearby places',
                                  onTap: () {
                                    final target = gps.position ??
                                        tour.currentStop?.latLng ??
                                        tour.startLatLng;
                                    if (target != null) {
                                      context.push(
                                        '/nearby?lat=${target.latitude}&lng=${target.longitude}&name=${Uri.encodeComponent(tour.currentStop?.destination.name ?? tour.startName)}',
                                      );
                                    } else {
                                      context.push('/nearby');
                                    }
                                  },
                                ),
                                const SizedBox(width: 8),
                                _ToolChip(
                                  icon: Icons.restaurant_rounded,
                                  label: 'Restaurants on route',
                                  onTap: () => context.push('/nearby?mode=route'),
                                ),
                                const SizedBox(width: 8),
                                _ToolChip(
                                  icon: Icons.local_gas_station_outlined,
                                  label: 'Fuel calc',
                                  onTap: () => FuelCalculatorSheet.show(context),
                                ),
                                const SizedBox(width: 8),
                                _ToolChip(
                                  icon: Icons.cloud_outlined,
                                  label: routeWeather != null &&
                                          routeWeather.severeAlertsCount > 0
                                      ? 'Route Weather (${routeWeather.severeAlertsCount}!)'
                                      : 'Route Weather',
                                  onTap: () {
                                    _refreshRouteWeather(tour);
                                    WeatherAlongRouteSheet.show(context);
                                  },
                                ),
                                const SizedBox(width: 8),
                                _ToolChip(
                                  icon: Icons.share_location_rounded,
                                  label: 'Share GPS',
                                  onTap: () => LiveSharingSheet.show(context),
                                ),
                                const SizedBox(width: 8),
                                Builder(
                                  builder: (ctx) {
                                    final expList = ref
                                        .watch(tripExpensesProvider)
                                        .expensesFor(tour);
                                    final spentTotal = expList.fold<double>(
                                      0,
                                      (sum, e) => sum + e.amount,
                                    );
                                    return _ToolChip(
                                      icon: Icons.receipt_long_rounded,
                                      label: spentTotal > 0
                                          ? 'Add Expense (₹${spentTotal.toStringAsFixed(0)})'
                                          : 'Add Expense',
                                      onTap: () => AddEditExpenseSheet.show(
                                        context,
                                        tour: tour,
                                      ),
                                    );
                                  },
                                ),
                                if (tour.alternativeRoutes.length > 1)
                                  for (var i = 0; i < tour.alternativeRoutes.length; i++) ...[
                                    const SizedBox(width: 8),
                                    ChoiceChip(
                                      label: Text(
                                        'Route ${i + 1} (${tour.alternativeRoutes[i].distanceKm} km)',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      selected: tour.selectedRouteIndex == i,
                                      onSelected: (_) => ref
                                          .read(tourSessionProvider.notifier)
                                          .selectAlternativeRoute(i),
                                    ),
                                  ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Interactive OpenStreetMap Canvas
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.screenPadding,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.border),
                              borderRadius:
                                  BorderRadius.circular(AppTheme.cardRadius),
                            ),
                            child: Stack(
                              children: [
                                OsmTripMap(
                                  mapController: _mapController,
                                  initialCenter: gps.position ??
                                      tour.currentStop?.latLng ??
                                      tour.startLatLng ??
                                      MapConfig.indiaCenter,
                                  initialZoom: 6.5,
                                  fitBoundsOnLoad: !(_isLiveNavigating && nav.followCamera),
                                  autoCenterOnGps: false,
                                  followUserLocation: _isLiveNavigating &&
                                      nav.followCamera &&
                                      !isPaused,
                                  onUserPan: () => ref
                                      .read(navigationProvider.notifier)
                                      .setFollowCamera(false),
                                  onRecenterGps: () => ref
                                      .read(navigationProvider.notifier)
                                      .setFollowCamera(true),
                                  onFullScreenToggle: _openFullScreenLiveMap,
                                  startPoint: tour.startLatLng,
                                  startLabel: tour.startName,
                                  stops: tour.stops,
                                  currentStopId: tour.currentStop?.id,
                                  hotels: stays.visibleHotels,
                                  restaurants: stays.visibleRestaurants,
                                  onHotelTap: (h) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${h.name} · ${h.indicativePricePerNightInr != null ? 'Approx. ₹${h.indicativePricePerNightInr!.round()}/night (indicative)' : 'Rate unavailable'}',
                                        ),
                                      ),
                                    );
                                  },
                                  onRestaurantTap: (r) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${r.name} · ${r.cuisineTags.take(3).join(', ')}',
                                        ),
                                      ),
                                    );
                                  },
                                  primaryPolyline: tour.routePolyline,
                                  alternativeRoutes: tour.alternativeRoutes,
                                  selectedRouteIndex: tour.selectedRouteIndex,
                                  isLoadingRoute: tour.isCalculatingRoute,
                                  routeError: tour.routeError,
                                  onRetryRoute: () => ref
                                      .read(tourSessionProvider.notifier)
                                      .recalculateActiveRoute(
                                        fromOrigin: gps.position,
                                      ),
                                  onStopTap: (stop) => setState(
                                    () => _selectedMarkerStop = stop,
                                  ),
                                ),
                                if (_isLiveNavigating)
                                  Positioned(
                                    top: 10,
                                    left: 10,
                                    right: 64,
                                    child: _TurnInstructionBanner(
                                      nav: nav,
                                      isPaused: isPaused,
                                      voiceEnabled: voiceEnabled,
                                      onToggleVoice: () => ref
                                          .read(voiceNavigationEnabledProvider
                                              .notifier)
                                          .toggle(),
                                      onResumeFollow: nav.followCamera
                                          ? null
                                          : () {
                                              ref
                                                  .read(navigationProvider
                                                      .notifier)
                                                  .setFollowCamera(true);
                                              if (gps.hasCoordinates) {
                                                _mapController.move(
                                                  gps.position!,
                                                  15.0,
                                                );
                                              }
                                            },
                                    ),
                                  ),
                                if (_selectedMarkerStop != null)
                                  Positioned(
                                    left: 10,
                                    right: 10,
                                    bottom: 24,
                                    child: _StopMarkerInfoOverlay(
                                      stop: _selectedMarkerStop!,
                                      useMiles: user.useMiles,
                                      onClose: () => setState(
                                        () => _selectedMarkerStop = null,
                                      ),
                                      onDetails: () {
                                        final id =
                                            _selectedMarkerStop!.destination.id;
                                        setState(
                                          () => _selectedMarkerStop = null,
                                        );
                                        context.push('/destination/$id');
                                      },
                                      onDirections: () {
                                        final s = _selectedMarkerStop!;
                                        _openExternalOsmDirections(
                                          gps.position ?? tour.startLatLng,
                                          s.latLng,
                                        );
                                      },
                                      onRemove: () {
                                        final id = _selectedMarkerStop!.id;
                                        setState(
                                          () => _selectedMarkerStop = null,
                                        );
                                        ref
                                            .read(tourSessionProvider.notifier)
                                            .removeStopFromActiveTour(id);
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Bottom Route Information Panel
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.screenPadding,
                        10,
                        AppTheme.screenPadding,
                        12,
                      ),
                      child: _RouteInformationPanel(
                        tour: tour,
                        nav: nav,
                        liveWeather: liveGpsWeather,
                        routeWeather: routeWeather,
                        useFahrenheit: user.useFahrenheit,
                        useMiles: user.useMiles,
                        isExpanded: _panelExpanded,
                        isLiveNavigating: _isLiveNavigating,
                        isPaused: isPaused,
                        onToggleExpand: () =>
                            setState(() => _panelExpanded = !_panelExpanded),
                        onViewRoute: () =>
                            _openRouteManagerSheet(tour, user.useMiles),
                        onStartNavigation: () => _toggleNavigation(tour),
                        onPauseResume: () {
                          if (isPaused) {
                            ref
                                .read(tourSessionProvider.notifier)
                                .resumeActiveTour();
                            ref.read(gpsProvider.notifier).startLiveTracking();
                          } else {
                            ref
                                .read(tourSessionProvider.notifier)
                                .pauseActiveTour();
                            ref.read(gpsProvider.notifier).stopLiveTracking();
                          }
                        },
                        onEndTrip: _confirmAndEndTrip,
                        onOpenRouteWeather: () {
                          _refreshRouteWeather(tour);
                          WeatherAlongRouteSheet.show(context);
                        },
                        onRecalculate: () => ref
                            .read(tourSessionProvider.notifier)
                            .recalculateActiveRoute(fromOrigin: gps.position),
                        onAddStop: () => _openAddStopSheet(),
                        onRemoveStop: () =>
                            _openRouteManagerSheet(tour, user.useMiles),
                        onArrived: () {
                          ref
                              .read(tourSessionProvider.notifier)
                              .checkInCurrentStop();
                          final after =
                              ref.read(tourSessionProvider).activeTour;
                          if (after != null && after.currentStop == null) {
                            context.push('/tour-summary');
                          } else {
                            context.push('/arrival');
                          }
                        },
                        onSkip: (stopId) =>
                            context.push('/skip-stop/$stopId'),
                        onAlternatives: (stopId) =>
                            context.push('/alternatives/$stopId'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _RouteInformationPanel extends StatelessWidget {
  const _RouteInformationPanel({
    required this.tour,
    required this.nav,
    this.liveWeather,
    this.routeWeather,
    required this.useFahrenheit,
    required this.useMiles,
    required this.isExpanded,
    required this.isLiveNavigating,
    required this.isPaused,
    required this.onToggleExpand,
    required this.onViewRoute,
    required this.onStartNavigation,
    required this.onPauseResume,
    required this.onEndTrip,
    required this.onOpenRouteWeather,
    required this.onRecalculate,
    required this.onAddStop,
    required this.onRemoveStop,
    required this.onArrived,
    required this.onSkip,
    required this.onAlternatives,
  });

  final Tour tour;
  final NavigationState nav;
  final DestinationWeather? liveWeather;
  final RouteWeatherReport? routeWeather;
  final bool useFahrenheit;
  final bool useMiles;
  final bool isExpanded;
  final bool isLiveNavigating;
  final bool isPaused;
  final VoidCallback onToggleExpand;
  final VoidCallback onViewRoute;
  final VoidCallback onStartNavigation;
  final VoidCallback onPauseResume;
  final VoidCallback onEndTrip;
  final VoidCallback onOpenRouteWeather;
  final VoidCallback onRecalculate;
  final VoidCallback onAddStop;
  final VoidCallback onRemoveStop;
  final VoidCallback onArrived;
  final ValueChanged<String> onSkip;
  final ValueChanged<String> onAlternatives;

  String _fmtKm(double km) => useMiles
      ? '${(km * 0.621371).toStringAsFixed(1)} mi'
      : '${km.toStringAsFixed(1)} km';

  @override
  Widget build(BuildContext context) {
    final currentStop = tour.currentStop;
    final nextStop = tour.nextAfterCurrent;
    final finalStop = tour.finalDestinationStop;

    if (currentStop == null) {
      return AppCard(
        child: Column(
          children: [
            Text(
              'All stops completed!',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'View tour summary',
              variant: AppButtonVariant.success,
              onPressed: () => context.push('/tour-summary'),
            ),
          ],
        ),
      );
    }

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: StatusBadge.primary(
                  'Stop ${currentStop.seq}/${tour.visibleStops.length} · ${currentStop.etaLabel}',
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: GestureDetector(
                  onTap: () =>
                      context.push('/weather/${currentStop.destination.id}'),
                  child: WeatherPill(
                    tempC: currentStop.destination.weather.tempC,
                    rainChance: currentStop.destination.weather.rainChance,
                    condition: currentStop.destination.weather.condition,
                    useFahrenheit: useFahrenheit,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: isExpanded ? 'Collapse details' : 'Expand route info',
                onPressed: onToggleExpand,
                icon: Icon(
                  isExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.keyboard_arrow_up_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              DynamicDestinationPhoto(
                locationName: currentStop.destination.name,
                city: currentStop.destination.city,
                state: currentStop.destination.stateName,
                destinationId: currentStop.destination.id,
                imageUrl: currentStop.destination.imageUrl,
                seedUrls: currentStop.destination.photoUrls,
                width: 52,
                height: 52,
                borderRadius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      currentStop.destination.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${currentStop.destination.city} · ${_fmtKm(currentStop.driveKmFromPrev)} (${DurationFormatter.formatHoursMinutes(currentStop.driveMinutesFromPrev)})',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Destination details',
                onPressed: () =>
                    context.push('/destination/${currentStop.destination.id}'),
                icon: const Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          if (isExpanded) ...[
            const Divider(height: 16),
            _InfoLine(label: 'Start', value: tour.startName),
            _InfoLine(
              label: 'Final destination',
              value: finalStop?.destination.name ?? '--',
            ),
            _InfoLine(
              label: 'Completed / Remaining',
              value:
                  '${_fmtKm(tour.completedKm)} done · ${_fmtKm(tour.remainingKm)} left',
            ),
            _InfoLine(
              label: 'Next destination',
              value: nextStop?.destination.name ?? 'Final stop reached next',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.alt_route_rounded, size: 16),
                  label: const Text('View Route'),
                  onPressed: onViewRoute,
                ),
                ActionChip(
                  avatar: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Recalculate Route'),
                  onPressed: onRecalculate,
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_location_alt_outlined, size: 16),
                  label: const Text('Add Stop'),
                  onPressed: onAddStop,
                ),
                ActionChip(
                  avatar: const Icon(Icons.playlist_remove_rounded, size: 16),
                  label: const Text('Remove Stop'),
                  onPressed: onRemoveStop,
                ),
                ActionChip(
                  avatar: const Icon(Icons.receipt_long_rounded, size: 16),
                  label: const Text('Add Expense'),
                  onPressed: () => AddEditExpenseSheet.show(context, tour: tour),
                ),
                ActionChip(
                  avatar: const Icon(Icons.pie_chart_outline_rounded, size: 16),
                  label: const Text('Expense Summary'),
                  onPressed: () => context.push('/tour-summary'),
                ),
              ],
            ),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          isPaused
                              ? 'TRIP PAUSED'
                              : 'Trip Progress ${nav.progressPercent}%',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isPaused
                                ? AppColors.warning
                                : AppColors.primary,
                          ),
                        ),
                        const Spacer(),
                        if (liveWeather != null && liveWeather!.available)
                          Flexible(
                            child: Text(
                              liveWeather!.isTestMode
                                  ? 'TEST · ${liveWeather!.temperatureC.round()}°C ${liveWeather!.condition}'
                                  : '${liveWeather!.temperatureC.round()}°C ${liveWeather!.condition}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: liveWeather!.isTestMode
                                    ? AppColors.warning
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (nav.progressPercent / 100.0).clamp(0.0, 1.0),
                        minHeight: 5,
                        backgroundColor: AppColors.background,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _DashStat(
                    label: 'Travelled',
                    value: _fmtKm(nav.distanceTravelledKm),
                  ),
                ),
                Expanded(
                  child: _DashStat(
                    label: 'Remaining',
                    value: _fmtKm(tour.remainingKm),
                  ),
                ),
                Expanded(
                  child: _DashStat(
                    label: 'Next ETA',
                    value: nav.etaToNextStopMinutes > 0
                        ? DurationFormatter.formatHoursMinutes(
                            nav.etaToNextStopMinutes,
                          )
                        : tour.formattedDuration,
                  ),
                ),
                Expanded(
                  child: _DashStat(
                    label: 'Speed',
                    value: '${nav.currentSpeedKmh.round()} km/h',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (tour.routePolyline.length >= 2) ...[
            AppButton(
              label: 'Start Navigation',
              icon: Icons.navigation_rounded,
              onPressed: () => context.push('/navigation'),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: isPaused ? 'RESUME TRIP' : 'PAUSE TRIP',
                  icon: isPaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                  variant: AppButtonVariant.outlined,
                  onPressed: onPauseResume,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: "I've arrived",
                  variant: AppButtonVariant.success,
                  icon: Icons.check_circle_outline_rounded,
                  onPressed: onArrived,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: 'END TRIP',
                  icon: Icons.flag_rounded,
                  variant: AppButtonVariant.danger,
                  onPressed: onEndTrip,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => onSkip(currentStop.id),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    minimumSize: const Size(0, 36),
                  ),
                  icon: const Icon(Icons.skip_next_rounded, size: 16),
                  label: const Text(
                    'Skip',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: onOpenRouteWeather,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    minimumSize: const Size(0, 36),
                  ),
                  icon: Icon(
                    Icons.cloud_outlined,
                    size: 16,
                    color: (routeWeather?.severeAlertsCount ?? 0) > 0
                        ? AppColors.danger
                        : null,
                  ),
                  label: Text(
                    (routeWeather?.severeAlertsCount ?? 0) > 0
                        ? 'Alerts (${routeWeather!.severeAlertsCount})'
                        : 'Weather',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: () => onAlternatives(currentStop.id),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    minimumSize: const Size(0, 36),
                  ),
                  icon: const Icon(Icons.roofing_rounded, size: 16),
                  label: const Text(
                    'Indoor',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: onStartNavigation,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    minimumSize: const Size(0, 36),
                  ),
                  icon: Icon(
                    isLiveNavigating
                        ? Icons.gps_fixed_rounded
                        : Icons.gps_not_fixed_rounded,
                    size: 15,
                  ),
                  label: Text(
                    isLiveNavigating ? 'GPS On' : 'Nav',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolChip extends StatelessWidget {
  const _ToolChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 15, color: AppColors.primary),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onTap,
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
    required this.caption,
  });

  final IconData icon;
  final String label;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: 4),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StopMarkerInfoOverlay extends StatelessWidget {
  const _StopMarkerInfoOverlay({
    required this.stop,
    required this.useMiles,
    required this.onClose,
    required this.onDetails,
    required this.onDirections,
    required this.onRemove,
  });

  final TourStop stop;
  final bool useMiles;
  final VoidCallback onClose;
  final VoidCallback onDetails;
  final VoidCallback onDirections;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final dist = useMiles
        ? '${(stop.driveKmFromPrev * 0.621371).toStringAsFixed(1)} mi'
        : '${stop.driveKmFromPrev} km';
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusBadge.primary('Stop ${stop.seq} · ${stop.status.name}'),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: onClose,
              ),
            ],
          ),
          Row(
            children: [
              DynamicDestinationPhoto(
                locationName: stop.destination.name,
                city: stop.destination.city,
                state: stop.destination.stateName,
                destinationId: stop.destination.id,
                imageUrl: stop.destination.imageUrl,
                seedUrls: stop.destination.photoUrls,
                width: 48,
                height: 48,
                borderRadius: 8,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stop.destination.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${stop.destination.locationLabel} · $dist · ${stop.etaLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onDetails,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
                  child: const Text('Details'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: onDirections,
                  style: ElevatedButton.styleFrom(minimumSize: const Size(0, 36)),
                  child: const Text('Directions'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Remove stop',
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RouteStopsManagerSheet extends ConsumerWidget {
  const _RouteStopsManagerSheet({
    required this.useMiles,
    required this.onChangeStartPoint,
    required this.onChangeFinalStop,
    required this.onAddStop,
  });

  final bool useMiles;
  final VoidCallback onChangeStartPoint;
  final VoidCallback onChangeFinalStop;
  final VoidCallback onAddStop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tour = ref.watch(tourSessionProvider).activeTour;
    if (tour == null) return const SizedBox.shrink();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      builder: (context, scrollCtrl) {
        return Padding(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          child: ListView(
            controller: scrollCtrl,
            children: [
              Row(
                children: [
                  Text(
                    'Route & stops manager',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: onAddStop,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add Stop'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AppCard(
                backgroundColor: AppColors.successLight,
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 14,
                      backgroundColor: AppColors.success,
                      child: Text(
                        'S',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Starting point',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          Text(
                            tour.startName,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: onChangeStartPoint,
                      child: const Text('Change'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ...List.generate(tour.stops.length, (index) {
                final stop = tour.stops[index];
                final isLast = index == tour.stops.length - 1;
                final kmStr = useMiles
                    ? '${(stop.driveKmFromPrev * 0.621371).toStringAsFixed(1)} mi'
                    : '${stop.driveKmFromPrev} km';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: stop.status == StopStatus.completed
                              ? AppColors.success
                              : (stop.status == StopStatus.skipped
                                  ? Colors.grey
                                  : AppColors.primary),
                          child: stop.status == StopStatus.completed
                              ? const Icon(Icons.check, color: Colors.white, size: 16)
                              : Text(
                                  '${stop.seq}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${stop.destination.name}${isLast ? ' (Final)' : ''}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                '${stop.destination.city} · $kmStr · ${stop.etaLabel}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        if (index > 0)
                          IconButton(
                            tooltip: 'Move up',
                            icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                            onPressed: () => ref
                                .read(tourSessionProvider.notifier)
                                .reorderStopsOnActiveTour(index, index - 1),
                          ),
                        if (!isLast)
                          IconButton(
                            tooltip: 'Move down',
                            icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                            onPressed: () => ref
                                .read(tourSessionProvider.notifier)
                                .reorderStopsOnActiveTour(index, index + 2),
                          ),
                        if (tour.stops.length > 1)
                          IconButton(
                            tooltip: 'Remove stop',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                              color: AppColors.danger,
                            ),
                            onPressed: () => ref
                                .read(tourSessionProvider.notifier)
                                .removeStopFromActiveTour(stop.id),
                          ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Change final stop',
                      variant: AppButtonVariant.outlined,
                      onPressed: onChangeFinalStop,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton(
                      label: 'Recalculate OSRM',
                      onPressed: () {
                        ref
                            .read(tourSessionProvider.notifier)
                            .recalculateActiveRoute();
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PlacePickerSheet extends ConsumerStatefulWidget {
  const _PlacePickerSheet({required this.title, required this.onPick});

  final String title;
  final ValueChanged<Destination> onPick;

  @override
  ConsumerState<_PlacePickerSheet> createState() => _PlacePickerSheetState();
}

class _PlacePickerSheetState extends ConsumerState<_PlacePickerSheet> {
  final TextEditingController _ctrl = TextEditingController();
  List<PlaceSearchResult> _results = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _onChanged(''));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _onChanged(String q) async {
    final res =
        await ref.read(geocodingServiceProvider).autocompleteFromDatabase(q);
    if (!mounted) return;
    setState(() => _results = res);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (context, scrollCtrl) {
        return Padding(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              TextField(
                controller: _ctrl,
                onChanged: _onChanged,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Filter approved WAYVO destinations...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  controller: scrollCtrl,
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = _results[index];
                    return ListTile(
                      leading: DynamicDestinationPhoto(
                        locationName: item.name,
                        city: item.city,
                        state: item.state,
                        destinationId: item.destinationId,
                        width: 42,
                        height: 42,
                        borderRadius: 8,
                      ),
                      title: Text(item.name),
                      subtitle: Text(item.displayName),
                      onTap: () {
                        final destRepo = ref.read(destinationRepositoryProvider);
                        final existing = item.destinationId != null
                            ? destRepo.getById(item.destinationId!)
                            : null;
                        if (existing == null) return;
                        widget.onPick(existing);
                        Navigator.of(context).pop();
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}


class _TurnInstructionBanner extends StatelessWidget {
  const _TurnInstructionBanner({
    required this.nav,
    required this.isPaused,
    required this.voiceEnabled,
    required this.onToggleVoice,
    this.onResumeFollow,
  });

  final NavigationState nav;
  final bool isPaused;
  final bool voiceEnabled;
  final VoidCallback onToggleVoice;
  final VoidCallback? onResumeFollow;

  IconData _turnIcon() {
    final mod = nav.nextManeuverModifier.toLowerCase();
    final type = nav.nextManeuverType.toLowerCase();
    if (type.contains('roundabout') || type.contains('rotary')) {
      return Icons.roundabout_right_rounded;
    }
    if (type == 'arrive') return Icons.flag_rounded;
    if (mod.contains('left')) return Icons.turn_left_rounded;
    if (mod.contains('right')) return Icons.turn_right_rounded;
    return Icons.straight_rounded;
  }

  String _formatTurnDist(double meters) {
    if (meters <= 0) return 'Now';
    if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(1)} km';
    return '${meters.round()} m';
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = isPaused
        ? AppColors.warning
        : (nav.isOffRoute ? AppColors.danger : AppColors.navy);
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            Icon(_turnIcon(), color: Colors.white, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isPaused
                        ? 'Trip Paused'
                        : (nav.isOffRoute
                            ? 'Off Route · Recalculating...'
                            : _formatTurnDist(nav.distanceToNextTurnMeters)),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    nav.nextInstruction,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (onResumeFollow != null)
              IconButton(
                tooltip: 'Resume follow mode',
                onPressed: onResumeFollow,
                icon: const Icon(Icons.my_location_rounded, color: Colors.white),
              ),
            IconButton(
              tooltip: voiceEnabled ? 'Mute voice guidance' : 'Enable voice guidance',
              onPressed: onToggleVoice,
              icon: Icon(
                voiceEnabled
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashStat extends StatelessWidget {
  const _DashStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _FullScreenLiveMapPage extends ConsumerStatefulWidget {
  const _FullScreenLiveMapPage({
    required this.cameraHolder,
    required this.isLiveNavigatingInitial,
    required this.onLiveNavigatingChanged,
    required this.onOpenRouteSheet,
    required this.onOpenDirections,
  });

  final MapCameraHolder cameraHolder;
  final bool isLiveNavigatingInitial;
  final ValueChanged<bool> onLiveNavigatingChanged;
  final void Function(Tour tour, bool useMiles) onOpenRouteSheet;
  final Future<void> Function(LatLng? origin, LatLng dest) onOpenDirections;

  @override
  ConsumerState<_FullScreenLiveMapPage> createState() =>
      _FullScreenLiveMapPageState();
}

class _FullScreenLiveMapPageState
    extends ConsumerState<_FullScreenLiveMapPage> {
  final MapController _fsController = MapController();
  late bool _isLiveNav;
  TourStop? _selectedMarkerStop;

  @override
  void initState() {
    super.initState();
    _isLiveNav = widget.isLiveNavigatingInitial;
  }

  Future<void> _toggleNavigation(Tour tour) async {
    if (_isLiveNav) {
      await ref.read(gpsProvider.notifier).stopLiveTracking();
      if (mounted) {
        setState(() => _isLiveNav = false);
        widget.onLiveNavigatingChanged(false);
      }
      return;
    }
    await ref.read(gpsProvider.notifier).startLiveTracking();
    final gps = ref.read(gpsProvider);
    if (gps.hasCoordinates && mounted) {
      _fsController.move(gps.position!, 13.5);
    }
    if (mounted) {
      setState(() => _isLiveNav = true);
      widget.onLiveNavigatingChanged(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tour = ref.watch(tourSessionProvider).activeTour;
    final gps = ref.watch(gpsProvider);
    final nav = ref.watch(navigationProvider);
    final stays = ref.watch(staysProvider);
    final user = ref.watch(authProvider).user;
    final voiceEnabled = ref.watch(voiceNavigationEnabledProvider);

    if (tour == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return const Scaffold(body: SizedBox.shrink());
    }

    final isPaused = tour.status == TourStatus.paused;
    final currentStop = tour.currentStop;

    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Stack(
          children: [
            OsmTripMap(
              mapController: _fsController,
              initialCenter: widget.cameraHolder.center,
              initialZoom: widget.cameraHolder.zoom,
              fitBoundsOnLoad: false,
              autoCenterOnGps: false,
              autoFetchGps: false,
              showFullScreenButton: true,
              isFullScreen: true,
              onCameraChanged: (cam) {
                widget.cameraHolder.center = cam.center;
                widget.cameraHolder.zoom = cam.zoom;
              },
              onFullScreenToggle: () => Navigator.of(context).maybePop(),
              followUserLocation: _isLiveNav && nav.followCamera && !isPaused,
              onUserPan: () =>
                  ref.read(navigationProvider.notifier).setFollowCamera(false),
              onRecenterGps: () =>
                  ref.read(navigationProvider.notifier).setFollowCamera(true),
              startPoint: tour.startLatLng,
              startLabel: tour.startName,
              stops: tour.stops,
              currentStopId: currentStop?.id,
              hotels: stays.visibleHotels,
              restaurants: stays.visibleRestaurants,
              primaryPolyline: tour.routePolyline,
              alternativeRoutes: tour.alternativeRoutes,
              selectedRouteIndex: tour.selectedRouteIndex,
              isLoadingRoute: tour.isCalculatingRoute,
              routeError: tour.routeError,
              onRetryRoute: () => ref
                  .read(tourSessionProvider.notifier)
                  .recalculateActiveRoute(fromOrigin: gps.position),
              onStopTap: (stop) => setState(() => _selectedMarkerStop = stop),
            ),
            if (_isLiveNav)
              Positioned(
                top: 10,
                left: 10,
                right: 64,
                child: _TurnInstructionBanner(
                  nav: nav,
                  isPaused: isPaused,
                  voiceEnabled: voiceEnabled,
                  onToggleVoice: () =>
                      ref.read(voiceNavigationEnabledProvider.notifier).toggle(),
                  onResumeFollow: nav.followCamera
                      ? null
                      : () {
                          ref
                              .read(navigationProvider.notifier)
                              .setFollowCamera(true);
                          if (gps.hasCoordinates) {
                            _fsController.move(gps.position!, 15.0);
                          }
                        },
                ),
              ),
            if (_selectedMarkerStop != null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 84,
                child: _StopMarkerInfoOverlay(
                  stop: _selectedMarkerStop!,
                  useMiles: user.useMiles,
                  onClose: () => setState(() => _selectedMarkerStop = null),
                  onDetails: () {
                    final id = _selectedMarkerStop!.destination.id;
                    setState(() => _selectedMarkerStop = null);
                    Navigator.of(context).maybePop();
                    context.push('/destination/$id');
                  },
                  onDirections: () {
                    final s = _selectedMarkerStop!;
                    widget.onOpenDirections(
                      gps.position ?? tour.startLatLng,
                      s.latLng,
                    );
                  },
                  onRemove: () {
                    final id = _selectedMarkerStop!.id;
                    setState(() => _selectedMarkerStop = null);
                    ref
                        .read(tourSessionProvider.notifier)
                        .removeStopFromActiveTour(id);
                  },
                ),
              ),
            // Compact Full-Screen Navigation & Route Controls Pill at bottom
            Positioned(
              left: 12,
              right: 68,
              bottom: 36,
              child: Material(
                elevation: 4,
                color: Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentStop != null
                                  ? 'Next: ${currentStop.destination.name}'
                                  : 'All stops visited',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              '${tour.formattedDuration} · ${(nav.distanceToNextStopMeters > 0 ? nav.distanceToNextStopMeters / 1000.0 : tour.totalKm).toStringAsFixed(1)} km left',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.outlined(
                        tooltip: 'Route overview',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            widget.onOpenRouteSheet(tour, user.useMiles),
                        icon: const Icon(Icons.route_rounded, size: 18),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filled(
                        tooltip: isPaused ? 'Resume trip' : 'Pause trip',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          if (isPaused) {
                            ref
                                .read(tourSessionProvider.notifier)
                                .resumeActiveTour();
                            ref.read(gpsProvider.notifier).startLiveTracking();
                          } else {
                            ref
                                .read(tourSessionProvider.notifier)
                                .pauseActiveTour();
                            ref.read(gpsProvider.notifier).stopLiveTracking();
                          }
                        },
                        icon: Icon(
                          isPaused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filledTonal(
                        tooltip: _isLiveNav ? 'Live Nav On' : 'Start Nav',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _toggleNavigation(tour),
                        icon: Icon(
                          _isLiveNav
                              ? Icons.gps_fixed_rounded
                              : Icons.navigation_rounded,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
