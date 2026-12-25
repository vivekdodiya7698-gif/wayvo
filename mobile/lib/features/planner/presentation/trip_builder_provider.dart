import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/maps/routing_service.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../../core/utils/location_formatter.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../destinations/data/destination_model.dart';
import '../../stays/presentation/stays_provider.dart';
import '../data/fuel_calculator_model.dart';
import '../data/tour_model.dart';
import 'tour_provider.dart';

class FromLocation {
  const FromLocation({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.city = '',
    this.state = '',
    this.isCurrentGps = false,
  });

  final String name;
  final String city;
  final String state;
  final double latitude;
  final double longitude;
  final bool isCurrentGps;

  LatLng get latLng => LatLng(latitude, longitude);
}

class TripBuilderState {
  const TripBuilderState({
    this.fromLocation,
    this.intermediateStops = const [],
    this.toLocation,
    this.optimizeOrder = false,
    this.routePolyline = const [],
    this.legDistancesKm = const [],
    this.legDurationsMin = const [],
    this.totalDistanceKm = 0.0,
    this.totalDurationMinutes = 0,
    this.isOsrmVerified = false,
    this.isCalculating = false,
    this.routeError,
    this.duplicateMessage,
  });

  final FromLocation? fromLocation;
  final List<Destination> intermediateStops;
  final Destination? toLocation;
  final bool optimizeOrder;
  final List<LatLng> routePolyline;
  final List<double> legDistancesKm;
  final List<int> legDurationsMin;
  final double totalDistanceKm;
  final int totalDurationMinutes;
  final bool isOsrmVerified;
  final bool isCalculating;
  final String? routeError;
  final String? duplicateMessage;

  List<Destination> get allOrderedDestinations => [
        ...intermediateStops,
        ?toLocation,
      ];

  int get totalDestinationCount => allOrderedDestinations.length;

  bool get canStartTrip =>
      fromLocation != null && toLocation != null;

  String get formattedDuration {
    if (totalDurationMinutes <= 0) return '--';
    return DurationFormatter.formatHoursMinutes(totalDurationMinutes);
  }

  List<TourStop> buildPreviewStops() {
    final dests = allOrderedDestinations;
    return [
      for (var i = 0; i < dests.length; i++)
        TourStop(
          id: 'preview_${i + 1}_${dests[i].id}',
          destination: dests[i],
          seq: i + 1,
          dayNo: 1,
          etaLabel: i < legDurationsMin.length
              ? DurationFormatter.formatHoursMinutes(legDurationsMin[i])
              : 'Stop ${i + 1}',
          driveKmFromPrev:
              i < legDistancesKm.length ? legDistancesKm[i] : 0.0,
          driveMinutesFromPrev:
              i < legDurationsMin.length ? legDurationsMin[i] : 0,
        ),
    ];
  }

  TripBuilderState copyWith({
    FromLocation? fromLocation,
    bool clearFrom = false,
    List<Destination>? intermediateStops,
    Destination? toLocation,
    bool clearTo = false,
    bool? optimizeOrder,
    List<LatLng>? routePolyline,
    List<double>? legDistancesKm,
    List<int>? legDurationsMin,
    double? totalDistanceKm,
    int? totalDurationMinutes,
    bool? isOsrmVerified,
    bool? isCalculating,
    String? routeError,
    bool clearRouteError = false,
    String? duplicateMessage,
    bool clearDuplicate = false,
  }) {
    return TripBuilderState(
      fromLocation: clearFrom ? null : (fromLocation ?? this.fromLocation),
      intermediateStops: intermediateStops ?? this.intermediateStops,
      toLocation: clearTo ? null : (toLocation ?? this.toLocation),
      optimizeOrder: optimizeOrder ?? this.optimizeOrder,
      routePolyline: routePolyline ?? this.routePolyline,
      legDistancesKm: legDistancesKm ?? this.legDistancesKm,
      legDurationsMin: legDurationsMin ?? this.legDurationsMin,
      totalDistanceKm: totalDistanceKm ?? this.totalDistanceKm,
      totalDurationMinutes: totalDurationMinutes ?? this.totalDurationMinutes,
      isOsrmVerified: isOsrmVerified ?? this.isOsrmVerified,
      isCalculating: isCalculating ?? this.isCalculating,
      routeError: clearRouteError ? null : (routeError ?? this.routeError),
      duplicateMessage:
          clearDuplicate ? null : (duplicateMessage ?? this.duplicateMessage),
    );
  }
}

class TripBuilderNotifier extends Notifier<TripBuilderState> {
  final Distance _distance = const Distance();

  @override
  TripBuilderState build() {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email)) {
        state = const TripBuilderState();
      }
    });
    // Do not hardcode a starting location or default destinations;
    // FromToPlannerView resolves actual GPS and the user selects destinations manually.
    return const TripBuilderState();
  }

  bool _isSamePlace(
    double lat1,
    double lng1,
    String name1,
    double lat2,
    double lng2,
    String name2,
  ) {
    if (name1.trim().toLowerCase() == name2.trim().toLowerCase()) return true;
    final meters = _distance.as(
      LengthUnit.Meter,
      LatLng(lat1, lng1),
      LatLng(lat2, lng2),
    );
    return meters < 400;
  }

  bool _isDuplicateDestination(Destination candidate, {bool ignoreTo = false}) {
    final from = state.fromLocation;
    if (from != null &&
        _isSamePlace(
          from.latitude,
          from.longitude,
          from.name.split(',').first,
          candidate.latitude,
          candidate.longitude,
          candidate.name,
        )) {
      return true;
    }
    for (final stop in state.intermediateStops) {
      if (stop.id == candidate.id ||
          _isSamePlace(
            stop.latitude,
            stop.longitude,
            stop.name,
            candidate.latitude,
            candidate.longitude,
            candidate.name,
          )) {
        return true;
      }
    }
    if (!ignoreTo && state.toLocation != null) {
      final to = state.toLocation!;
      if (to.id == candidate.id ||
          _isSamePlace(
            to.latitude,
            to.longitude,
            to.name,
            candidate.latitude,
            candidate.longitude,
            candidate.name,
          )) {
        return true;
      }
    }
    return false;
  }

  Future<bool> useCurrentGpsAsFrom({bool fetchOsrm = true}) async {
    final gps = await ref.read(gpsProvider.notifier).refreshCurrentLocation();
    if (!gps.hasCoordinates) return false;

    final locName = LocationFormatter.formatLocationName(
      gps.locationName,
      fallback: 'Current Location',
    );

    state = state.copyWith(
      fromLocation: FromLocation(
        name: locName,
        latitude: gps.position!.latitude,
        longitude: gps.position!.longitude,
        isCurrentGps: true,
      ),
      clearDuplicate: true,
    );
    await recalculateRoute(fetchOsrm: fetchOsrm);
    return true;
  }

  Future<void> setFromLocation(
    FromLocation from, {
    bool fetchOsrm = true,
  }) async {
    ref.read(startPointProvider.notifier).setStartPoint(
          name: from.name,
          latitude: from.latitude,
          longitude: from.longitude,
        );
    state = state.copyWith(fromLocation: from, clearDuplicate: true);
    await recalculateRoute(fetchOsrm: fetchOsrm);
  }

  Future<bool> setToLocation(
    Destination destination, {
    bool fetchOsrm = true,
  }) async {
    if (destination.id.isEmpty) {
      state = state.copyWith(
        duplicateMessage: 'Please select a valid approved destination.',
      );
      return false;
    }
    ref.read(customTripDestinationsProvider.notifier).register(destination);

    // Prevent duplicating From or an intermediate stop
    final inIntermediate = state.intermediateStops.any(
      (s) =>
          s.id == destination.id ||
          _isSamePlace(
            s.latitude,
            s.longitude,
            s.name,
            destination.latitude,
            destination.longitude,
            destination.name,
          ),
    );
    final from = state.fromLocation;
    final matchesFrom = from != null &&
        _isSamePlace(
          from.latitude,
          from.longitude,
          from.name.split(',').first,
          destination.latitude,
          destination.longitude,
          destination.name,
        );

    if (inIntermediate || matchesFrom) {
      state = state.copyWith(
        duplicateMessage:
            '"${destination.name}" is already in your route as From or an intermediate stop.',
      );
      return false;
    }

    state = state.copyWith(toLocation: destination, clearDuplicate: true);
    await recalculateRoute(fetchOsrm: fetchOsrm);
    return true;
  }

  Future<bool> addIntermediateStop(
    Destination destination, {
    bool fetchOsrm = true,
  }) async {
    if (destination.id.isEmpty) {
      state = state.copyWith(
        duplicateMessage: 'Please select a valid approved destination.',
      );
      return false;
    }
    if (state.totalDestinationCount >= 25) {
      state = state.copyWith(
        duplicateMessage: 'Maximum of 25 destinations per trip reached.',
      );
      return false;
    }
    ref.read(customTripDestinationsProvider.notifier).register(destination);

    if (_isDuplicateDestination(destination)) {
      state = state.copyWith(
        duplicateMessage:
            '"${destination.name}" is already added to this trip.',
      );
      return false;
    }

    state = state.copyWith(
      intermediateStops: [...state.intermediateStops, destination],
      clearDuplicate: true,
    );
    await recalculateRoute(fetchOsrm: fetchOsrm);
    return true;
  }

  Future<void> removeIntermediateStop(
    int index, {
    bool fetchOsrm = true,
  }) async {
    if (index < 0 || index >= state.intermediateStops.length) return;
    final next = [...state.intermediateStops]..removeAt(index);
    state = state.copyWith(intermediateStops: next, clearDuplicate: true);
    await recalculateRoute(fetchOsrm: fetchOsrm);
  }

  Future<void> reorderIntermediateStops(
    int oldIndex,
    int newIndex, {
    bool fetchOsrm = true,
  }) async {
    final adjustedNewIndex = newIndex > oldIndex ? newIndex - 1 : newIndex;
    return moveIntermediateStop(oldIndex, adjustedNewIndex, fetchOsrm: fetchOsrm);
  }

  Future<void> moveIntermediateStop(
    int oldIndex,
    int targetIndex, {
    bool fetchOsrm = true,
  }) async {
    final list = [...state.intermediateStops];
    if (oldIndex < 0 || oldIndex >= list.length) return;
    if (targetIndex < 0 || targetIndex >= list.length) return;

    final moved = list.removeAt(oldIndex);
    list.insert(targetIndex, moved);
    state = state.copyWith(intermediateStops: list, clearDuplicate: true);
    await recalculateRoute(fetchOsrm: fetchOsrm);
  }

  Future<void> setOptimizeOrder(bool optimize, {bool fetchOsrm = true}) async {
    state = state.copyWith(optimizeOrder: optimize, clearDuplicate: true);
    await recalculateRoute(fetchOsrm: fetchOsrm);
  }

  Future<void> recalculateRoute({bool fetchOsrm = true}) async {
    final from = state.fromLocation;
    final dests = state.allOrderedDestinations;

    if (from == null || dests.isEmpty) {
      state = state.copyWith(
        routePolyline: const [],
        legDistancesKm: const [],
        legDurationsMin: const [],
        totalDistanceKm: 0.0,
        totalDurationMinutes: 0,
        isOsrmVerified: false,
        isCalculating: false,
        clearRouteError: true,
      );
      return;
    }

    final waypoints = [
      from.latLng,
      ...dests.map((d) => LatLng(d.latitude, d.longitude)),
    ];

    if (!fetchOsrm) {
      _applyOfflineEstimate(waypoints);
      return;
    }

    state = state.copyWith(isCalculating: true, clearRouteError: true);
    final routing = ref.read(routingServiceProvider);

    try {
      RouteOption routeOption;
      if (state.optimizeOrder && state.intermediateStops.length >= 2) {
        final opt = await routing.optimizeTripWaypoints(
          waypoints,
          fixFirst: true,
          fixLast: state.toLocation != null,
        );
        // Reorder intermediate stops to match OSRM Trip optimization result
        final reorderedIntermediate = <Destination>[];
        for (final idx in opt.orderedIndices) {
          if (idx > 0 && idx - 1 < state.intermediateStops.length) {
            reorderedIntermediate.add(state.intermediateStops[idx - 1]);
          }
        }
        if (reorderedIntermediate.length == state.intermediateStops.length) {
          state = state.copyWith(intermediateStops: reorderedIntermediate);
        }
        routeOption = opt.route;
      } else {
        final res = await routing.calculateRoute(
          waypoints,
          alternatives: false,
          steps: true,
        );
        routeOption = res.primary;
      }

      final legKms = routeOption.legs
          .map((l) => double.parse((l.distanceMeters / 1000.0).toStringAsFixed(1)))
          .toList();
      final legMins = routeOption.legs
          .map((l) => math.max(1, (l.durationSeconds / 60.0).round()))
          .toList();

      state = state.copyWith(
        routePolyline: routeOption.polylinePoints,
        legDistancesKm: legKms,
        legDurationsMin: legMins,
        totalDistanceKm: routeOption.distanceKm,
        totalDurationMinutes: routeOption.durationMinutes,
        isOsrmVerified: true,
        isCalculating: false,
        clearRouteError: true,
      );
      _syncStaysContext();
    } catch (e) {
      _applyOfflineEstimate(waypoints, errorMsg: e.toString());
    }
  }

  void _syncStaysContext() {
    final from = state.fromLocation;
    final stops = state.allOrderedDestinations;
    if (from == null || stops.isEmpty || !ref.mounted) return;
    unawaited(
      ref.read(staysProvider.notifier).syncRouteContext(
            startName: from.name,
            startLat: from.latitude,
            startLng: from.longitude,
            orderedStops: stops,
          ),
    );
  }

  void _applyOfflineEstimate(List<LatLng> waypoints, {String? errorMsg}) {
    final legKms = <double>[];
    final legMins = <int>[];
    var totalKm = 0.0;
    var totalMin = 0;

    for (var i = 0; i < waypoints.length - 1; i++) {
      final km = double.parse(
        (_distance.as(LengthUnit.Kilometer, waypoints[i], waypoints[i + 1]) * 1.22)
            .toStringAsFixed(1),
      );
      final mins = math.max(10, (km / 52.0 * 60).round());
      legKms.add(km);
      legMins.add(mins);
      totalKm += km;
      totalMin += mins;
    }

    state = state.copyWith(
      routePolyline: waypoints,
      legDistancesKm: legKms,
      legDurationsMin: legMins,
      totalDistanceKm: double.parse(totalKm.toStringAsFixed(1)),
      totalDurationMinutes: totalMin,
      isOsrmVerified: false,
      isCalculating: false,
      routeError: errorMsg,
    );
    _syncStaysContext();
  }

  Future<bool> startTrip({bool fetchOsrm = true}) async {
    final from = state.fromLocation;
    final to = state.toLocation;
    final dests = state.allOrderedDestinations;
    if (from == null || to == null || dests.isEmpty) return false;

    final cleanFromName = LocationFormatter.formatLocationName(
      from.name,
      fallback: 'Current Location',
    );
    final sanitizedFrom = FromLocation(
      name: cleanFromName,
      latitude: from.latitude,
      longitude: from.longitude,
      isCurrentGps: from.isCurrentGps,
    );

    for (final d in dests) {
      ref.read(customTripDestinationsProvider.notifier).register(d);
    }
    ref.read(startPointProvider.notifier).setStartPoint(
          name: sanitizedFrom.name,
          latitude: sanitizedFrom.latitude,
          longitude: sanitizedFrom.longitude,
        );

    final travellersCount = ref.read(staysProvider).preferences.travellersCount;
    final estFuel = state.totalDistanceKm > 0
        ? ref.read(fuelCalculatorProvider).fuelExpenseInr(state.totalDistanceKm)
        : null;

    if (dests.length >= 2) {
      ref.read(tourSessionProvider.notifier).startTourWithDestinations(
            dests,
            fetchOsrm: fetchOsrm,
            optimizeStopOrder: state.optimizeOrder,
            travellersCount: travellersCount,
            estimatedFuelCostInr: estFuel,
          );
    } else {
      // Single destination (From -> To)
      final single = dests.first;
      final singleKm = state.totalDistanceKm > 0
          ? state.totalDistanceKm
          : double.parse(
              (_distance.as(
                        LengthUnit.Kilometer,
                        from.latLng,
                        LatLng(single.latitude, single.longitude),
                      ) *
                      1.22)
                  .toStringAsFixed(1),
            );
      final singleMins = state.totalDurationMinutes > 0
          ? state.totalDurationMinutes
          : math.max(15, (singleKm / 52.0 * 60).round());

      final tour = Tour(
        id: 'tour_${DateTime.now().millisecondsSinceEpoch}',
        title:
            '${LocationFormatter.shortLocationLabel(sanitizedFrom.name)} to ${single.city}',
        dateLabel: 'Today · 1 Day',
        status: TourStatus.active,
        startName: sanitizedFrom.name,
        startLat: sanitizedFrom.latitude,
        startLng: sanitizedFrom.longitude,
        totalKm: singleKm,
        totalMinutes: singleMins,
        totalDays: 1,
        travellersCount: travellersCount,
        estimatedFuelCostInr: ref.read(fuelCalculatorProvider).fuelExpenseInr(singleKm),
        routePolyline: state.routePolyline,
        isOsrmRoute: state.isOsrmVerified,
        stops: [
          TourStop(
            id: 'stop_1_${single.id}',
            destination: single,
            seq: 1,
            dayNo: 1,
            etaLabel: 'Day 1 · Direct',
            driveKmFromPrev: singleKm,
            driveMinutesFromPrev: singleMins,
          ),
        ],
      );
      ref.read(tourSessionProvider.notifier).setDirectTour(
            tour,
            fetchOsrm: fetchOsrm,
          );
    }

    unawaited(ref.read(gpsProvider.notifier).startLiveTracking());
    // Clear selected destinations so opening Plan Your Tour for a new trip
    // always starts empty without restoring the previous trip's destinations.
    state = TripBuilderState(fromLocation: from);
    return true;
  }

  void clearAll() {
    state = const TripBuilderState();
  }
}

final tripBuilderProvider =
    NotifierProvider<TripBuilderNotifier, TripBuilderState>(
  TripBuilderNotifier.new,
);

/// Reactive fuel summary for the From–To Trip Builder preview.
final tripBuilderFuelSummaryProvider = Provider<ActiveTourFuelSummary>((ref) {
  final calc = ref.watch(fuelCalculatorProvider);
  final builder = ref.watch(tripBuilderProvider);
  final km = builder.totalDistanceKm;
  return ActiveTourFuelSummary(
    config: calc,
    distanceKm: km,
    fuelRequired: calc.fuelRequired(km),
    fuelExpenseInr: calc.fuelExpenseInr(km),
    costPerKm: calc.costPerKm(km),
    costPerPassenger: calc.costPerPassenger(km),
    isOsrmDistance: builder.isOsrmVerified,
    comparisons: calc.compareAll(km),
  );
});
