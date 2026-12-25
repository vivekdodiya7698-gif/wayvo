import 'dart:async';
import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
import '../../../core/maps/routing_service.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/location_formatter.dart';
import '../../destinations/data/destination_model.dart';
import '../../destinations/data/destination_repository.dart';
import '../../weather/data/weather_model.dart';
import 'tour_model.dart';

/// Handles OSRM road routing, OSRM Trip optimization, multi-day scheduling
/// (8h daily driving limit), and offline fallback itinerary estimates.
class TourRepository {
  TourRepository(this._destinationRepo, [RoutingService? routingService])
      : _routingService = routingService ?? OsrmRoutingService();

  final DestinationRepository _destinationRepo;
  final RoutingService _routingService;

  /// Immediate baseline tour construction (used synchronously before OSRM resolves
  /// or when offline). Marked `isOsrmRoute: false` until OSRM road data loads.
  Tour optimizeTour(
    List<Destination> selected, {
    String startName = 'Current Location',
    double? startLat,
    double? startLng,
    TourStatus initialStatus = TourStatus.planned,
  }) {
    if (selected.isEmpty) {
      throw ArgumentError('Select at least 1 destination');
    }

    late List<Destination> bestOrder;
    if (selected.length <= 5) {
      final perms = _permutations(selected);
      bestOrder = selected;
      var bestDays = 999999;
      var bestDriveMins = 999999999;

      for (final order in perms) {
        final sim = _simulateOrder(order, startLat: startLat, startLng: startLng);
        if (sim.days < bestDays ||
            (sim.days == bestDays && sim.totalDriveMins < bestDriveMins)) {
          bestDays = sim.days;
          bestDriveMins = sim.totalDriveMins;
          bestOrder = order;
        }
      }
    } else {
      bestOrder = _nearestNeighborOrder(
        selected,
        startLat: startLat,
        startLng: startLng,
      );
    }

    final built = _buildTourStops(
      bestOrder,
      startLat: startLat,
      startLng: startLng,
    );
    final cleanStart = LocationFormatter.formatLocationName(
      startName,
      fallback: 'Current Location',
    );
    final startShort = LocationFormatter.shortLocationLabel(
      cleanStart,
      fallback: 'Current Location',
    );
    final finalDestName = bestOrder.last.name;
    final dynamicTitle =
        bestOrder.length == 1 && startShort == 'Current Location'
            ? finalDestName
            : '$startShort to $finalDestName';

    return Tour(
      id: 'tour_${DateTime.now().millisecondsSinceEpoch}',
      title: dynamicTitle,
      dateLabel: 'Today · ${built.totalDays} ${built.totalDays == 1 ? 'Day' : 'Days'}',
      status: initialStatus,
      startedAt: initialStatus == TourStatus.active ? DateTime.now() : null,
      gpsTrackingEnabled: initialStatus == TourStatus.active,
      stops: built.stops,
      totalKm: double.parse(built.totalKm.toStringAsFixed(1)),
      totalMinutes: built.totalMinutes,
      totalDays: built.totalDays,
      startName: cleanStart,
      startLat: startLat,
      startLng: startLng,
      routePolyline: const [],
      isOsrmRoute: false,
      isCalculatingRoute: true,
    );
  }

  /// Calls OSRM `/trip/v1/driving/` to optimize stop order and `/route/v1/driving/`
  /// to compute actual road geometry, road distance (m -> km), and duration (s -> min).
  Future<Tour> optimizeTourWithOsrm(
    Tour baseTour, {
    bool optimizeOrder = true,
  }) async {
    final activeStops = baseTour.visibleStops;
    if (activeStops.isEmpty) return baseTour.copyWith(isCalculatingRoute: false);

    try {
      List<Destination> orderedDestinations =
          activeStops.map((s) => s.destination).toList();
      final hasStart = baseTour.startLatLng != null;

      if (optimizeOrder && orderedDestinations.length >= 2) {
        final tripWaypoints = [
          if (hasStart) baseTour.startLatLng!,
          ...orderedDestinations.map((d) => LatLng(d.latitude, d.longitude)),
        ];
        try {
          final opt = await _routingService.optimizeTripWaypoints(
            tripWaypoints,
            fixFirst: true,
            fixLast: false,
          );
          final reordered = <Destination>[];
          final offset = hasStart ? 1 : 0;
          for (final idx in opt.orderedIndices) {
            if (idx >= offset && idx - offset < orderedDestinations.length) {
              reordered.add(orderedDestinations[idx - offset]);
            }
          }
          if (reordered.length == orderedDestinations.length) {
            orderedDestinations = reordered;
          }
        } catch (_) {
          // If /trip fails, keep baseline order and still fetch /route geometry.
        }
      }

      final routeWaypoints = [
        if (hasStart) baseTour.startLatLng!,
        ...orderedDestinations.map((d) => LatLng(d.latitude, d.longitude)),
      ];
      if (routeWaypoints.length < 2) {
        return baseTour.copyWith(isCalculatingRoute: false);
      }

      final result = await _routingService.calculateRoute(
        routeWaypoints,
        alternatives: true,
        steps: true,
      );

      final primary = result.primary;
      final rebuilt = _buildTourStopsFromOsrmLegs(
        destinations: orderedDestinations,
        legs: primary.legs,
        hasExplicitStart: hasStart,
        totalDistanceMeters: primary.distanceMeters,
        totalDurationSeconds: primary.durationSeconds,
      );

      final startShort = LocationFormatter.shortLocationLabel(
        baseTour.startName,
        fallback: 'Current Location',
      );
      final finalDestName = orderedDestinations.last.name;
      final updatedTitle =
          orderedDestinations.length == 1 && startShort == 'Current Location'
              ? finalDestName
              : '$startShort to $finalDestName';

      return baseTour.copyWith(
        title: updatedTitle,
        stops: rebuilt.stops,
        totalKm: rebuilt.totalKm,
        totalMinutes: rebuilt.totalMinutes,
        totalDays: rebuilt.totalDays,
        dateLabel:
            'Today · ${rebuilt.totalDays} ${rebuilt.totalDays == 1 ? 'Day' : 'Days'}',
        routePolyline: primary.polylinePoints,
        alternativeRoutes: result.allOptions,
        navigationSteps: primary.legs.expand((l) => l.steps).toList(),
        selectedRouteIndex: 0,
        isOsrmRoute: true,
        isCalculatingRoute: false,
        clearRouteError: true,
      );
    } catch (e) {
      return baseTour.copyWith(
        isCalculatingRoute: false,
        routeError: e.toString(),
      );
    }
  }

  /// Recalculates remaining upcoming stops using OSRM `/route/v1/driving/`
  /// while preserving completed, skipped, and replaced stop history.
  Future<Tour> recalculateRemainingWithOsrm(
    Tour tour, {
    LatLng? originOverride,
  }) async {
    final completedStops =
        tour.stops.where((s) => s.status == StopStatus.completed).toList();
    final upcomingStops =
        tour.stops.where((s) => s.status == StopStatus.upcoming).toList();

    if (upcomingStops.isEmpty) {
      return tour.copyWith(
        routePolyline: const [],
        alternativeRoutes: const [],
        isCalculatingRoute: false,
        clearRouteError: true,
      );
    }

    final origin = originOverride ??
        (completedStops.isNotEmpty
            ? completedStops.last.latLng
            : tour.startLatLng);

    final hasExplicitOrigin = origin != null;
    final waypoints = [
      if (hasExplicitOrigin) origin,
      ...upcomingStops.map((s) => s.latLng),
    ];
    if (waypoints.length < 2) {
      return tour.copyWith(
        routePolyline: const [],
        alternativeRoutes: const [],
        isCalculatingRoute: false,
        clearRouteError: true,
      );
    }

    try {
      final result = await _routingService.calculateRoute(
        waypoints,
        alternatives: true,
        steps: true,
      );
      final primary = result.primary;

      var day = 1;
      var dayDriveMins = 0;
      var clockMins = 9 * 60;
      final updatedUpcoming = <TourStop>[];

      for (var i = 0; i < upcomingStops.length; i++) {
        final stop = upcomingStops[i];
        final legIdx = hasExplicitOrigin ? i : i - 1;
        final leg = (legIdx >= 0 && legIdx < primary.legs.length)
            ? primary.legs[legIdx]
            : null;
        final legKm = leg != null
            ? double.parse((leg.distanceMeters / 1000.0).toStringAsFixed(1))
            : (hasExplicitOrigin || i > 0 ? stop.driveKmFromPrev : 0.0);
        final legMins = leg != null
            ? math.max(1, (leg.durationSeconds / 60.0).round())
            : (hasExplicitOrigin || i > 0 ? stop.driveMinutesFromPrev : 0);

        if (dayDriveMins + legMins > 8 * 60 || clockMins + legMins > 17 * 60) {
          day += 1;
          dayDriveMins = 0;
          clockMins = 9 * 60;
        }
        clockMins += legMins;
        dayDriveMins += legMins;
        final eta = _formatTime(clockMins);
        clockMins += stop.destination.visitMinutes;

        updatedUpcoming.add(
          stop.copyWith(
            dayNo: day,
            etaLabel: 'Day $day · $eta',
            driveKmFromPrev: legKm,
            driveMinutesFromPrev: legMins,
          ),
        );
      }

      final upcomingById = {for (final u in updatedUpcoming) u.id: u};
      final mergedStops = <TourStop>[];
      for (var i = 0; i < tour.stops.length; i++) {
        final orig = tour.stops[i];
        final updated = upcomingById[orig.id] ?? orig;
        mergedStops.add(updated.copyWith(seq: i + 1));
      }

      final completedKm = completedStops.fold<double>(
        0.0,
        (sum, s) => sum + s.driveKmFromPrev,
      );
      final completedMins = completedStops.fold<int>(
        0,
        (sum, s) => sum + s.driveMinutesFromPrev,
      );

      final osrmKm = primary.distanceMeters / 1000.0;
      final osrmMins = math.max(1, (primary.durationSeconds / 60.0).round());

      return tour.copyWith(
        stops: mergedStops,
        totalKm: double.parse((completedKm + osrmKm).toStringAsFixed(1)),
        totalMinutes: completedMins + osrmMins,
        totalDays: day,
        dateLabel: 'Today · $day ${day == 1 ? 'Day' : 'Days'}',
        routePolyline: primary.polylinePoints,
        alternativeRoutes: result.allOptions,
        navigationSteps: primary.legs.expand((l) => l.steps).toList(),
        selectedRouteIndex: 0,
        isOsrmRoute: true,
        isCalculatingRoute: false,
        clearRouteError: true,
      );
    } catch (e) {
      final fallback = recalculateRemaining(tour);
      return fallback.copyWith(
        isCalculatingRoute: false,
        routeError: e.toString(),
      );
    }
  }

  Tour applySelectedAlternativeRoute(Tour tour, int routeIndex) {
    if (routeIndex < 0 || routeIndex >= tour.alternativeRoutes.length) {
      return tour;
    }
    final chosen = tour.alternativeRoutes[routeIndex];
    final upcomingStops =
        tour.stops.where((s) => s.status == StopStatus.upcoming).toList();
    final completedStops =
        tour.stops.where((s) => s.status == StopStatus.completed).toList();

    var day = 1;
    var dayDriveMins = 0;
    var clockMins = 9 * 60;
    final updatedUpcoming = <TourStop>[];

    for (var i = 0; i < upcomingStops.length; i++) {
      final stop = upcomingStops[i];
      final leg = i < chosen.legs.length ? chosen.legs[i] : null;
      final legKm = leg != null
          ? double.parse((leg.distanceMeters / 1000.0).toStringAsFixed(1))
          : stop.driveKmFromPrev;
      final legMins = leg != null
          ? math.max(1, (leg.durationSeconds / 60.0).round())
          : stop.driveMinutesFromPrev;

      if (dayDriveMins + legMins > 8 * 60 || clockMins + legMins > 17 * 60) {
        day += 1;
        dayDriveMins = 0;
        clockMins = 9 * 60;
      }
      clockMins += legMins;
      dayDriveMins += legMins;
      final eta = _formatTime(clockMins);
      clockMins += stop.destination.visitMinutes;

      updatedUpcoming.add(
        stop.copyWith(
          dayNo: day,
          etaLabel: 'Day $day · $eta',
          driveKmFromPrev: legKm,
          driveMinutesFromPrev: legMins,
        ),
      );
    }

    final upcomingById = {for (final u in updatedUpcoming) u.id: u};
    final merged = [
      for (var i = 0; i < tour.stops.length; i++)
        (upcomingById[tour.stops[i].id] ?? tour.stops[i]).copyWith(seq: i + 1),
    ];

    final completedKm = completedStops.fold<double>(
      0.0,
      (sum, s) => sum + s.driveKmFromPrev,
    );
    final completedMins = completedStops.fold<int>(
      0,
      (sum, s) => sum + s.driveMinutesFromPrev,
    );

    return tour.copyWith(
      stops: merged,
      totalKm: double.parse((completedKm + chosen.distanceMeters / 1000.0).toStringAsFixed(1)),
      totalMinutes: completedMins + chosen.durationMinutes,
      totalDays: day,
      routePolyline: chosen.polylinePoints,
      navigationSteps: chosen.legs.expand((l) => l.steps).toList(),
      selectedRouteIndex: routeIndex,
      isOsrmRoute: true,
    );
  }

  /// Synchronous offline fallback recalculation.
  Tour recalculateRemaining(Tour tour) {
    final keptStops = tour.stops;
    var totalKm = 0.0;
    var totalMins = 0;
    var day = 1;
    var dayDriveMins = 0;
    var clockMins = 9 * 60;
    var prevLat = tour.startLat;
    var prevLng = tour.startLng;

    final updated = <TourStop>[];
    for (var i = 0; i < keptStops.length; i++) {
      final stop = keptStops[i];
      if (stop.status == StopStatus.skipped || stop.status == StopStatus.replaced) {
        updated.add(stop.copyWith(seq: i + 1));
        continue;
      }
      final double km;
      final int driveMins;
      if (prevLat == null || prevLng == null) {
        km = 0.0;
        driveMins = 0;
      } else {
        km = _haversineKm(prevLat, prevLng, stop.destination.latitude, stop.destination.longitude) * 1.22;
        driveMins = math.max(15, (km / 52.0 * 60).round());
      }

      if (dayDriveMins + driveMins > 8 * 60 || clockMins + driveMins > 17 * 60) {
        day += 1;
        dayDriveMins = 0;
        clockMins = 9 * 60;
      }

      clockMins += driveMins;
      dayDriveMins += driveMins;
      totalKm += km;
      totalMins += driveMins;

      final eta = _formatTime(clockMins);
      clockMins += stop.destination.visitMinutes;
      prevLat = stop.destination.latitude;
      prevLng = stop.destination.longitude;

      updated.add(
        stop.copyWith(
          seq: i + 1,
          dayNo: day,
          etaLabel: 'Day $day · $eta',
          driveKmFromPrev: double.parse(km.toStringAsFixed(1)),
          driveMinutesFromPrev: driveMins,
        ),
      );
    }

    return tour.copyWith(
      stops: updated,
      totalKm: double.parse(totalKm.toStringAsFixed(1)),
      totalMinutes: totalMins,
      totalDays: day,
      isOsrmRoute: false,
    );
  }

  List<Tour> getInitialPastTours() {
    final sou = _destinationRepo.getById('1');
    final somnath = _destinationRepo.getById('3');

    if (sou == null || somnath == null) {
      return [];
    }

    return [
      Tour(
        id: 'past_heritage_1',
        title: 'Ekta Nagar to Somnath Heritage Trail',
        dateLabel: '06 Dec 2026 · 2 Days',
        status: TourStatus.completed,
        totalKm: 412.0,
        totalMinutes: 465,
        totalDays: 2,
        stops: [
          TourStop(
            id: 'ps_1',
            destination: sou,
            seq: 1,
            dayNo: 1,
            etaLabel: 'Day 1 · 10:15 AM',
            driveKmFromPrev: 92.0,
            driveMinutesFromPrev: 115,
            status: StopStatus.completed,
          ),
          TourStop(
            id: 'ps_2',
            destination: somnath,
            seq: 2,
            dayNo: 2,
            etaLabel: 'Day 2 · 01:30 PM',
            driveKmFromPrev: 320.0,
            driveMinutesFromPrev: 350,
            status: StopStatus.completed,
          ),
        ],
      ),
    ];
  }

  _BuiltTour _buildTourStopsFromOsrmLegs({
    required List<Destination> destinations,
    required List<RouteLeg> legs,
    required bool hasExplicitStart,
    required double totalDistanceMeters,
    required double totalDurationSeconds,
  }) {
    var day = 1;
    var dayDriveMins = 0;
    var clockMins = 8 * 60 + 30;
    final stops = <TourStop>[];

    for (var i = 0; i < destinations.length; i++) {
      final dest = destinations[i];
      final legIdx = hasExplicitStart ? i : i - 1;
      final leg = (legIdx >= 0 && legIdx < legs.length) ? legs[legIdx] : null;
      final km = leg != null ? double.parse((leg.distanceMeters / 1000.0).toStringAsFixed(1)) : 0.0;
      final driveMins = leg != null
          ? math.max(1, (leg.durationSeconds / 60.0).round())
          : (hasExplicitStart || i > 0 ? 15 : 0);

      if (dayDriveMins + driveMins > 8 * 60 || clockMins + driveMins > 17 * 60) {
        day += 1;
        dayDriveMins = 0;
        clockMins = 8 * 60 + 30;
      }

      clockMins += driveMins;
      dayDriveMins += driveMins;
      final eta = _formatTime(clockMins);
      clockMins += dest.visitMinutes;

      stops.add(
        TourStop(
          id: 'stop_${i + 1}_${dest.id}',
          destination: dest,
          seq: i + 1,
          dayNo: day,
          etaLabel: 'Day $day · $eta',
          driveKmFromPrev: km,
          driveMinutesFromPrev: driveMins,
        ),
      );
    }

    return _BuiltTour(
      stops: stops,
      totalKm: double.parse((totalDistanceMeters / 1000.0).toStringAsFixed(1)),
      totalMinutes: math.max(1, (totalDurationSeconds / 60.0).round()),
      totalDays: day,
    );
  }

  List<Destination> _nearestNeighborOrder(
    List<Destination> selected, {
    double? startLat,
    double? startLng,
  }) {
    final remaining = [...selected];
    final ordered = <Destination>[];
    var curLat = startLat ?? remaining.first.latitude;
    var curLng = startLng ?? remaining.first.longitude;

    while (remaining.isNotEmpty) {
      var bestIdx = 0;
      var bestDist = double.infinity;
      for (var i = 0; i < remaining.length; i++) {
        final d = _haversineKm(
          curLat,
          curLng,
          remaining[i].latitude,
          remaining[i].longitude,
        );
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      final next = remaining.removeAt(bestIdx);
      ordered.add(next);
      curLat = next.latitude;
      curLng = next.longitude;
    }
    return ordered;
  }

  _BuiltTour _buildTourStops(
    List<Destination> order, {
    double? startLat,
    double? startLng,
  }) {
    var totalKm = 0.0;
    var totalMins = 0;
    var day = 1;
    var dayDriveMins = 0;
    var clockMins = 8 * 60 + 30;
    var prevLat = startLat;
    var prevLng = startLng;

    final stops = <TourStop>[];
    for (var i = 0; i < order.length; i++) {
      final dest = order[i];
      final double km;
      final int driveMins;
      if (prevLat == null || prevLng == null) {
        km = 0.0;
        driveMins = 0;
      } else {
        km = _haversineKm(prevLat, prevLng, dest.latitude, dest.longitude) * 1.22;
        driveMins = math.max(15, (km / 52.0 * 60).round());
      }

      if (dayDriveMins + driveMins > 8 * 60 || clockMins + driveMins > 17 * 60) {
        day += 1;
        dayDriveMins = 0;
        clockMins = 8 * 60 + 30;
      }

      clockMins += driveMins;
      dayDriveMins += driveMins;
      totalKm += km;
      totalMins += driveMins;

      final eta = _formatTime(clockMins);
      clockMins += dest.visitMinutes;
      prevLat = dest.latitude;
      prevLng = dest.longitude;

      stops.add(
        TourStop(
          id: 'stop_${i + 1}_${dest.id}',
          destination: dest,
          seq: i + 1,
          dayNo: day,
          etaLabel: 'Day $day · $eta',
          driveKmFromPrev: double.parse(km.toStringAsFixed(1)),
          driveMinutesFromPrev: driveMins,
        ),
      );
    }

    return _BuiltTour(
      stops: stops,
      totalKm: totalKm,
      totalMinutes: totalMins,
      totalDays: day,
    );
  }

  _SimResult _simulateOrder(
    List<Destination> order, {
    double? startLat,
    double? startLng,
  }) {
    var day = 1;
    var dayDriveMins = 0;
    var clockMins = 8 * 60 + 30;
    var totalDriveMins = 0;
    var prevLat = startLat;
    var prevLng = startLng;

    for (final dest in order) {
      final double km;
      final int driveMins;
      if (prevLat == null || prevLng == null) {
        km = 0.0;
        driveMins = 0;
      } else {
        km = _haversineKm(prevLat, prevLng, dest.latitude, dest.longitude) * 1.22;
        driveMins = math.max(15, (km / 52.0 * 60).round());
      }

      if (dayDriveMins + driveMins > 8 * 60 || clockMins + driveMins > 17 * 60) {
        day += 1;
        dayDriveMins = 0;
        clockMins = 8 * 60 + 30;
      }
      clockMins += driveMins + dest.visitMinutes;
      dayDriveMins += driveMins;
      totalDriveMins += driveMins;
      prevLat = dest.latitude;
      prevLng = dest.longitude;
    }

    return _SimResult(days: day, totalDriveMins: totalDriveMins);
  }

  static List<List<Destination>> _permutations(List<Destination> items) {
    if (items.length <= 1) return [items];
    final result = <List<Destination>>[];
    for (var i = 0; i < items.length; i++) {
      final current = items[i];
      final remaining = [...items]..removeAt(i);
      for (final perm in _permutations(remaining)) {
        result.add([current, ...perm]);
      }
    }
    return result;
  }

  static double _haversineKm(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * r * math.asin(math.sqrt(a));
  }

  static String _formatTime(int totalMinutes) {
    final wrapped = totalMinutes % (24 * 60);
    final hour24 = wrapped ~/ 60;
    final minute = wrapped % 60;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    final minStr = minute.toString().padLeft(2, '0');
    return '$hour12:$minStr $period';
  }
}

class _SimResult {
  const _SimResult({required this.days, required this.totalDriveMins});
  final int days;
  final int totalDriveMins;
}

class _BuiltTour {
  const _BuiltTour({
    required this.stops,
    required this.totalKm,
    required this.totalMinutes,
    required this.totalDays,
  });

  final List<TourStop> stops;
  final double totalKm;
  final int totalMinutes;
  final int totalDays;
}

extension TourBackendSyncExtension on TourRepository {
  static TourStatus _parseBackendStatus(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'active':
        return TourStatus.active;
      case 'paused':
        return TourStatus.paused;
      case 'completed':
        return TourStatus.completed;
      case 'cancelled':
        return TourStatus.cancelled;
      case 'upcoming':
      case 'planned':
      default:
        return TourStatus.planned;
    }
  }

  static StopStatus _parseBackendStopStatus(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'completed':
      case 'reached':
        return StopStatus.completed;
      case 'skipped':
        return StopStatus.skipped;
      case 'replaced':
        return StopStatus.replaced;
      default:
        return StopStatus.upcoming;
    }
  }

  static List<List<double>> _encodePolyline(List<LatLng> points) {
    if (points.isEmpty) return const [];
    // Cap encoded vertices cleanly to keep payload compact & fast.
    final step = math.max(1, (points.length / 400).ceil());
    final out = <List<double>>[];
    for (var i = 0; i < points.length; i += step) {
      out.add([
        double.parse(points[i].latitude.toStringAsFixed(5)),
        double.parse(points[i].longitude.toStringAsFixed(5)),
      ]);
    }
    if (out.isEmpty ||
        out.last[0] != points.last.latitude ||
        out.last[1] != points.last.longitude) {
      out.add([
        double.parse(points.last.latitude.toStringAsFixed(5)),
        double.parse(points.last.longitude.toStringAsFixed(5)),
      ]);
    }
    return out;
  }

  static List<LatLng> _decodePolyline(dynamic raw) {
    if (raw is! List) return const [];
    final out = <LatLng>[];
    for (final entry in raw) {
      if (entry is List && entry.length >= 2) {
        final lat = (entry[0] as num?)?.toDouble();
        final lng = (entry[1] as num?)?.toDouble();
        if (lat != null && lng != null) {
          out.add(LatLng(lat, lng));
        }
      } else if (entry is Map) {
        final lat = (entry['lat'] as num?)?.toDouble();
        final lng = (entry['lng'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          out.add(LatLng(lat, lng));
        }
      }
    }
    return out;
  }

  /// Fetches the authenticated user's single active or paused trip from the
  /// Node.js backend, returning `null` if no started trip exists.
  Future<Tour?> fetchActiveTrip() async {
    if (Zone.current[#test.declarer] != null) return null;
    try {
      final res = await ApiClient.instance.dio
          .get<Map<String, dynamic>>('/trips/active');
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (data == null) return null;
      return deserializeBackendTrip(data);
    } catch (_) {
      return null;
    }
  }

  /// Fetches all trips (planned, completed, cancelled, active) for the authenticated user.
  Future<List<Tour>> fetchTripHistory({int limit = 25}) async {
    if (Zone.current[#test.declarer] != null) return const [];
    try {
      final res = await ApiClient.instance.dio
          .get<Map<String, dynamic>>('/trips?limit=$limit');
      final raw = (res.data?['data'] as List<dynamic>?) ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map((item) => deserializeBackendTrip(item, allowNonActive: true))
          .whereType<Tour>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Tour? deserializeBackendTrip(
    Map<String, dynamic> data, {
    bool allowNonActive = false,
  }) {
    final status = _parseBackendStatus(data['status']?.toString());
    if (!allowNonActive &&
        status != TourStatus.active &&
        status != TourStatus.paused) {
      return null;
    }
    final rawStops = (data['stops'] as List<dynamic>?) ?? const [];
    if (rawStops.isEmpty) return null;

    var maxDay = 1;
    final stops = <TourStop>[];
    for (var i = 0; i < rawStops.length; i += 1) {
      final s = rawStops[i];
      if (s is! Map<String, dynamic>) continue;
      final destIdStr = s['destinationId']?.toString() ?? '';
      final name = s['name']?.toString() ?? 'Stop ${i + 1}';
      final lat = (s['latitude'] as num?)?.toDouble() ?? 0.0;
      final lng = (s['longitude'] as num?)?.toDouble() ?? 0.0;
      final city = s['city']?.toString() ?? '';
      final dayNo = math.max(1, (s['dayNo'] as num?)?.toInt() ?? 1);
      if (dayNo > maxDay) maxDay = dayNo;
      final seq = (s['seq'] as num?)?.toInt() ?? (i + 1);
      final distKm = (s['distanceFromPrevKm'] as num?)?.toDouble() ?? 0.0;
      final stopStatus = _parseBackendStopStatus(s['status']?.toString());

      final matched = _destinationRepo.getById(destIdStr);
      final destination = matched ??
          Destination(
            id: destIdStr.isNotEmpty ? destIdStr : 'stop_$seq',
            name: name,
            city: city,
            category: 'Attraction',
            description: name,
            imageUrl: '',
            latitude: lat,
            longitude: lng,
            isIndoor: false,
            openingHours: '09:00 - 18:00',
            isClosedToday: false,
            adultPriceInr: 0,
            childPriceInr: 0,
            visitMinutes: 60,
            district: city,
            stateName: 'India',
            weather: const DestinationWeather(
              tempC: 28,
              rainChance: 10,
              humidity: 55,
              windKmh: 12,
              cloudCover: 20,
              condition: 'Clear',
              updatedAtLabel: 'Saved',
            ),
          );

      stops.add(
        TourStop(
          id: 'stop_${s['id'] ?? seq}_${destination.id}',
          destination: destination,
          seq: seq,
          dayNo: dayNo,
          etaLabel: 'Day $dayNo',
          driveKmFromPrev: double.parse(distKm.toStringAsFixed(1)),
          driveMinutesFromPrev: math.max(0, (distKm / 50.0 * 60).round()),
          status: stopStatus,
        ),
      );
    }

    if (stops.isEmpty) return null;
    stops.sort((a, b) => a.seq.compareTo(b.seq));

    final visibleStops = stops.where((s) => s.status != StopStatus.replaced).toList();
    final backendFinalName = data['finalDestinationName']?.toString().trim();
    final resolvedFinalName = visibleStops.isNotEmpty
        ? visibleStops.last.name
        : (backendFinalName != null && backendFinalName.isNotEmpty
            ? backendFinalName
            : null);

    final backendId = (data['id'] as num?)?.toInt();
    final totalKm = (data['plannedDistanceKm'] as num?)?.toDouble() ?? 0.0;
    final actualKm = (data['actualDistanceKm'] as num?)?.toDouble();
    final totalMins = (data['estimatedDurationMin'] as num?)?.toInt() ?? 0;
    final polyline = _decodePolyline(data['routePolyline']);
    final startedAt = DateTime.tryParse(data['startAt']?.toString() ?? '');
    final completedAt = DateTime.tryParse(data['completedAt']?.toString() ?? '');
    final travellersCount =
        math.max(1, (data['travellersCount'] as num?)?.toInt() ?? 1);

    final rawStartName = data['startName']?.toString() ?? 'Current Location';
    final cleanStartName = LocationFormatter.formatLocationName(
      rawStartName,
      fallback: 'Current Location',
    );
    final rawTitle = data['title']?.toString().trim();
    final titleFallback = resolvedFinalName != null
        ? '${LocationFormatter.shortLocationLabel(cleanStartName)} to $resolvedFinalName'
        : 'Planned Trip';
    final cleanTitle = LocationFormatter.formatTripTitle(
      (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : titleFallback,
      startNameHint: cleanStartName,
    );

    return Tour(
      id: backendId != null ? 'backend_trip_$backendId' : 'tour_${DateTime.now().millisecondsSinceEpoch}',
      backendTripId: backendId,
      title: cleanTitle,
      dateLabel: 'Day $maxDay · $maxDay ${maxDay == 1 ? 'Day' : 'Days'}',
      status: status,
      stops: stops,
      totalKm: double.parse(totalKm.toStringAsFixed(1)),
      totalMinutes: totalMins,
      totalDays: maxDay,
      startName: cleanStartName,
      startLat: (data['startLat'] as num?)?.toDouble(),
      startLng: (data['startLng'] as num?)?.toDouble(),
      routePolyline: polyline,
      isOsrmRoute: polyline.isNotEmpty,
      isCalculatingRoute: false,
      startedAt: startedAt,
      completedAt: completedAt,
      actualDistanceKm: actualKm != null && actualKm > 0 ? actualKm : null,
      gpsTrackingEnabled: status == TourStatus.active,
      travellersCount: travellersCount,
    );
  }

  Future<int?> createTripRecord(Tour tour) async {
    if (Zone.current[#test.declarer] != null) return null;
    try {
      final startLat =
          tour.startLat ?? (tour.stops.isNotEmpty ? tour.stops.first.latitude : 0.0);
      final startLng =
          tour.startLng ?? (tour.stops.isNotEmpty ? tour.stops.first.longitude : 0.0);
      final cleanStartName = LocationFormatter.formatLocationName(
        tour.startName,
        fallback: 'Current Location',
      );
      final cleanTitle = LocationFormatter.formatTripTitle(
        tour.title,
        startNameHint: cleanStartName,
      );
      final finalStop = tour.finalDestinationStop;
      final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
        '/trips',
        data: {
          'title': cleanTitle,
          'startName': cleanStartName,
          'startLat': startLat,
          'startLng': startLng,
          if (finalStop != null)
            'finalDestinationId': int.tryParse(finalStop.destination.id),
          'routeMode': 'manual',
          'status': tour.status.name,
          'plannedDistanceKm': tour.totalKm,
          'estimatedDurationMin': tour.totalMinutes,
          'travellersCount': tour.travellersCount,
          if (tour.routePolyline.isNotEmpty)
            'routePolyline': _encodePolyline(tour.routePolyline),
          'stops': [
            for (var i = 0; i < tour.stops.length; i += 1)
              {
                'destinationId': int.tryParse(tour.stops[i].destination.id),
                'name': tour.stops[i].name,
                'latitude': tour.stops[i].latitude,
                'longitude': tour.stops[i].longitude,
                'seq': i + 1,
                'dayNo': tour.stops[i].dayNo,
                'status': tour.stops[i].status.name,
                'distanceFromPrevKm': tour.stops[i].driveKmFromPrev,
              },
          ],
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      return (data?['id'] as num?)?.toInt();
    } catch (_) {
      return null;
    }
  }

  Future<void> syncTripStatus(
    Tour tour, {
    double? actualDistanceKm,
  }) async {
    if (Zone.current[#test.declarer] != null) return;
    final tripId = tour.backendTripId;
    if (tripId == null) return;
    try {
      await ApiClient.instance.dio.patch<Map<String, dynamic>>(
        '/trips/$tripId/status',
        data: {
          'status': tour.status.name,
          'actualDistanceKm': ?actualDistanceKm,
          if (tour.routePolyline.isNotEmpty)
            'routePolyline': _encodePolyline(tour.routePolyline),
          'stops': [
            for (var i = 0; i < tour.stops.length; i += 1)
              {
                'seq': i + 1,
                'status': tour.stops[i].status.name,
              },
          ],
        },
      );
    } catch (_) {
      // Offline / network errors must never block local trip progression.
    }
  }
}
