import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/maps/location_service.dart';
import '../../../core/maps/map_config.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/maps/road_matching.dart';
import '../../../core/maps/routing_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/voice_guidance_service.dart';
import '../../../core/services/weather_service.dart';
import '../../weather/data/weather_model.dart';
import '../../weather/presentation/weather_provider.dart';
import '../data/tour_model.dart';
import 'tour_provider.dart';

class NavigationState {
  const NavigationState({
    this.followCamera = true,
    this.distanceTravelledKm = 0.0,
    this.currentSpeedKmh = 0.0,
    this.nextInstruction = 'Follow the route',
    this.nextManeuverType = 'continue',
    this.nextManeuverModifier = '',
    this.currentRoadName = '',
    this.distanceToNextTurnMeters = 0.0,
    this.distanceToNextStopMeters = 0.0,
    this.remainingRouteDistanceMeters = 0.0,
    this.etaToNextStopMinutes = 0,
    this.estimatedArrivalTime,
    this.progressPercent = 0,
    this.isOffRoute = false,
    this.distanceOffRouteMeters = 0.0,
    this.bearingDegrees = 0.0,
    this.snappedPosition,
    this.isSnappedToRoute = false,
    this.lastVisitedStopName,
    this.arrivedStopName,
  });

  final bool followCamera;
  final double distanceTravelledKm;
  final double currentSpeedKmh;
  final String nextInstruction;
  final String nextManeuverType;
  final String nextManeuverModifier;
  final String currentRoadName;
  final double distanceToNextTurnMeters;
  final double distanceToNextStopMeters;
  final double remainingRouteDistanceMeters;
  final int etaToNextStopMinutes;
  final DateTime? estimatedArrivalTime;
  final int progressPercent;
  final bool isOffRoute;
  final double distanceOffRouteMeters;
  final double bearingDegrees;
  final LatLng? snappedPosition;
  final bool isSnappedToRoute;
  final String? lastVisitedStopName;
  final String? arrivedStopName;

  NavigationState copyWith({
    bool? followCamera,
    double? distanceTravelledKm,
    double? currentSpeedKmh,
    String? nextInstruction,
    String? nextManeuverType,
    String? nextManeuverModifier,
    String? currentRoadName,
    double? distanceToNextTurnMeters,
    double? distanceToNextStopMeters,
    double? remainingRouteDistanceMeters,
    int? etaToNextStopMinutes,
    DateTime? estimatedArrivalTime,
    int? progressPercent,
    bool? isOffRoute,
    double? distanceOffRouteMeters,
    double? bearingDegrees,
    LatLng? snappedPosition,
    bool? isSnappedToRoute,
    String? lastVisitedStopName,
    String? arrivedStopName,
    bool clearArrivedStop = false,
  }) {
    return NavigationState(
      followCamera: followCamera ?? this.followCamera,
      distanceTravelledKm: distanceTravelledKm ?? this.distanceTravelledKm,
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      nextInstruction: nextInstruction ?? this.nextInstruction,
      nextManeuverType: nextManeuverType ?? this.nextManeuverType,
      nextManeuverModifier: nextManeuverModifier ?? this.nextManeuverModifier,
      currentRoadName: currentRoadName ?? this.currentRoadName,
      distanceToNextTurnMeters:
          distanceToNextTurnMeters ?? this.distanceToNextTurnMeters,
      distanceToNextStopMeters:
          distanceToNextStopMeters ?? this.distanceToNextStopMeters,
      remainingRouteDistanceMeters:
          remainingRouteDistanceMeters ?? this.remainingRouteDistanceMeters,
      etaToNextStopMinutes: etaToNextStopMinutes ?? this.etaToNextStopMinutes,
      estimatedArrivalTime: estimatedArrivalTime ?? this.estimatedArrivalTime,
      progressPercent: progressPercent ?? this.progressPercent,
      isOffRoute: isOffRoute ?? this.isOffRoute,
      distanceOffRouteMeters:
          distanceOffRouteMeters ?? this.distanceOffRouteMeters,
      bearingDegrees: bearingDegrees ?? this.bearingDegrees,
      snappedPosition: snappedPosition ?? this.snappedPosition,
      isSnappedToRoute: isSnappedToRoute ?? this.isSnappedToRoute,
      lastVisitedStopName: lastVisitedStopName ?? this.lastVisitedStopName,
      arrivedStopName:
          clearArrivedStop ? null : (arrivedStopName ?? this.arrivedStopName),
    );
  }
}

class NavigationController extends Notifier<NavigationState> {
  static const Distance _dist = Distance();
  LatLng? _lastGpsPoint;
  DateTime? _lastGpsTime;
  DateTime? _lastRerouteAt;
  DateTime? _lastWeatherRefreshAt;
  String? _lastWeatherStopId;
  String? _activeTourId;
  int _lastPassedStepIndex = 0;
  int _lastStepCount = 0;

  @override
  NavigationState build() {
    ref.listen<GpsSnapshot>(gpsProvider, (prev, next) {
      processGpsUpdate(next);
    });

    ref.listen<AsyncValue<DestinationWeather?>>(
      currentGpsWeatherProvider,
      (_, next) {
        final w = next.value;
        if (w != null && w.available) {
          _dispatchWeatherNotifications(w.alerts);
        }
      },
    );

    ref.listen<RouteWeatherState>(routeWeatherProvider, (_, next) {
      final report = next.report;
      if (report != null && report.available) {
        _dispatchWeatherNotifications(report.alerts);
      }
    });

    return const NavigationState();
  }

  void setFollowCamera(bool follow) {
    if (state.followCamera != follow) {
      state = state.copyWith(followCamera: follow);
    }
  }

  void dismissArrivalOverlay() {
    if (state.arrivedStopName != null) {
      state = state.copyWith(clearArrivedStop: true);
    }
  }

  void resetSession() {
    _lastGpsPoint = null;
    _lastGpsTime = null;
    _lastRerouteAt = null;
    _lastWeatherRefreshAt = null;
    _lastWeatherStopId = null;
    _lastPassedStepIndex = 0;
    _lastStepCount = 0;
    ref.read(notificationServiceProvider).clearSessionHistory();
    ref.read(voiceGuidanceServiceProvider).resetSession();
    state = const NavigationState();
  }

  void _dispatchWeatherNotifications(List<SmartWeatherAlert> alerts) {
    final enabled = ref.read(weatherNotificationsEnabledProvider);
    if (!enabled) return;
    final notifier = ref.read(notificationServiceProvider);
    for (final alert in alerts) {
      if (alert.severity != AlertSeverity.informational) {
        unawaited(
          notifier.notifyWeatherAlert(alert, notificationsEnabled: enabled),
        );
      }
    }
  }

  /// Processes a live or simulated GPS position during an active trip:
  /// updates distance travelled, turn instructions, proximity check-in, and off-route rerouting.
  Future<void> processGpsUpdate(GpsSnapshot gps) async {
    if (!ref.mounted) return;
    final tour = ref.read(tourSessionProvider).activeTour;
    if (tour == null) return;

    if (_activeTourId != tour.id) {
      _activeTourId = tour.id;
      _lastGpsPoint = null;
      _lastGpsTime = null;
      _lastRerouteAt = null;
      _lastPassedStepIndex = 0;
      _lastStepCount = tour.navigationSteps.length;
      state = const NavigationState();
    }
    if (_lastStepCount != tour.navigationSteps.length) {
      _lastPassedStepIndex = 0;
      _lastStepCount = tour.navigationSteps.length;
    }

    if (tour.status == TourStatus.paused ||
        tour.status == TourStatus.completed ||
        tour.status == TourStatus.cancelled) {
      return;
    }

    if (!gps.hasCoordinates || gps.position == null) return;
    final currentPos = gps.position!;
    final now = gps.timestamp ?? DateTime.now();

    // 1. Travelled distance, speed & movement heading
    var travelled = state.distanceTravelledKm;
    var speedKmh = gps.speedKmh;
    var movementBearing = state.bearingDegrees;
    if (_lastGpsPoint != null) {
      final stepMeters = _dist.as(LengthUnit.Meter, _lastGpsPoint!, currentPos);
      // Ignore tiny GPS jitter (< 5m) and impossibly huge coordinate teleports (> 50 km)
      if (stepMeters >= 5.0 && stepMeters <= 50000.0) {
        travelled += stepMeters / 1000.0;
        movementBearing =
            RoadMatcher.computeBearingDegrees(_lastGpsPoint!, currentPos);
        if (gps.speedKmh == 0 && _lastGpsTime != null) {
          final secs = now.difference(_lastGpsTime!).inMilliseconds / 1000.0;
          if (secs > 0.5) {
            speedKmh = (stepMeters / 1000.0) / (secs / 3600.0);
          }
        }
      }
    }
    if (gps.headingDegrees != null &&
        gps.headingDegrees!.isFinite &&
        gps.headingDegrees! >= 0 &&
        speedKmh >= 3.0) {
      movementBearing = gps.headingDegrees!;
    }
    _lastGpsPoint = currentPos;
    _lastGpsTime = now;

    // 1.5 Road-snapping / map-matching against active route polyline
    final snap = RoadMatcher.snapToPolyline(
      currentPos,
      tour.routePolyline,
      maxSnapMeters: 60.0,
      fallbackBearingDegrees: movementBearing,
    );
    final vehicleBearing =
        snap.isSnappedToRoute ? snap.bearingDegrees : movementBearing;

    final nextStop = tour.currentStop;
    final notifyService = ref.read(notificationServiceProvider);
    final notificationsEnabled = ref.read(weatherNotificationsEnabledProvider);

    // 2. Distance & ETA to next destination + proximity auto-visit
    var distToStopMeters = state.distanceToNextStopMeters;
    var remainingRouteMeters = snap.isSnappedToRoute
        ? snap.remainingDistanceMeters
        : state.remainingRouteDistanceMeters;
    var etaNextMins = state.etaToNextStopMinutes;
    DateTime? etaClock;
    String? visitedName;

    if (nextStop != null) {
      distToStopMeters = _dist.as(
        LengthUnit.Meter,
        currentPos,
        nextStop.latLng,
      );
      if (!snap.isSnappedToRoute || remainingRouteMeters <= 0) {
        remainingRouteMeters = tour.remainingKm > 0
            ? math.max(distToStopMeters, tour.remainingKm * 1000.0)
            : distToStopMeters;
      }
      final assumedSpeedKmh = speedKmh > 12 ? speedKmh : 48.0;
      etaNextMins = math.max(
        1,
        ((distToStopMeters / 1000.0) / assumedSpeedKmh * 60.0).round(),
      );
      etaClock = now.add(Duration(minutes: etaNextMins));

      const arrivalRadius = MapConfig.arrivalThresholdMeters;

      if (distToStopMeters <= arrivalRadius &&
          (gps.accuracyMeters == null || gps.accuracyMeters! <= 80.0)) {
        final reached =
            ref.read(tourSessionProvider.notifier).checkInCurrentStop();
        if (reached != null) {
          visitedName = reached.name;
          unawaited(
            notifyService.notifyDestinationVisited(
              stopId: reached.id,
              placeName: reached.name,
              notificationsEnabled: notificationsEnabled,
            ),
          );
          unawaited(
            ref.read(voiceGuidanceServiceProvider).speak(
                  'You have arrived at ${reached.name}.',
                  enabled: ref.read(voiceNavigationEnabledProvider),
                  dedupeKey: 'arrive_${reached.id}',
                ),
          );
        }
      } else if (distToStopMeters <= MapConfig.approachingThresholdMeters) {
        unawaited(
          notifyService.notifyApproachingDestination(
            stopId: nextStop.id,
            placeName: nextStop.name,
            distanceMeters: distToStopMeters,
            notificationsEnabled: notificationsEnabled,
          ),
        );
      }
    }

    // 2.5 Throttled route weather refresh: never request weather on every GPS tick!
    // Only refresh when next stop changes or >= 20 minutes elapsed (uses 60m backend cache).
    if (nextStop != null &&
        Zone.current[#test.declarer] == null &&
        (_lastWeatherStopId != nextStop.id ||
            _lastWeatherRefreshAt == null ||
            now.difference(_lastWeatherRefreshAt!).inMinutes >= 20)) {
      _lastWeatherStopId = nextStop.id;
      _lastWeatherRefreshAt = now;
      final upcoming = tour.stops
          .where((s) => s.status == StopStatus.upcoming)
          .take(4)
          .map(
            (s) => RouteWeatherStopRequest(
              name: s.name,
              latitude: s.latitude,
              longitude: s.longitude,
              destinationId: s.destination.id,
            ),
          )
          .toList();
      if (upcoming.isNotEmpty) {
        unawaited(
          ref.read(routeWeatherProvider.notifier).refreshForStops(upcoming),
        );
      }
    }

    // 3. Turn-by-turn maneuver matching
    var instruction = visitedName != null
        ? 'You have arrived at $visitedName.'
        : (nextStop != null
            ? 'Continue toward ${nextStop.name}'
            : 'All stops visited');
    var maneuverType = visitedName != null ? 'arrive' : 'continue';
    var maneuverModifier = '';
    var currentRoadName = state.currentRoadName;
    var distToTurnMeters = distToStopMeters;

    if (visitedName == null && tour.navigationSteps.isNotEmpty) {
      final startIdx = _lastPassedStepIndex.clamp(
        0,
        tour.navigationSteps.length - 1,
      );
      var bestIdx = startIdx;
      var bestDist = double.infinity;

      for (var i = startIdx; i < tour.navigationSteps.length; i += 1) {
        final step = tour.navigationSteps[i];
        if (step.maneuverLocation == null) continue;
        final d = _dist.as(LengthUnit.Meter, currentPos, step.maneuverLocation!);
        if (d < 25.0 && i < tour.navigationSteps.length - 1) {
          _lastPassedStepIndex = i + 1;
          continue;
        }
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      final bestStep = tour.navigationSteps[bestIdx];
      instruction = bestStep.instruction;
      maneuverType = bestStep.maneuverType;
      maneuverModifier = bestStep.maneuverModifier;
      if (bestStep.name.isNotEmpty) {
        currentRoadName = bestStep.name;
      }
      distToTurnMeters =
          bestDist.isFinite ? bestDist : bestStep.distanceMeters;

      if (distToTurnMeters <= 550 && ref.read(voiceNavigationEnabledProvider)) {
        final bucket = distToTurnMeters <= 40
            ? 'now'
            : (distToTurnMeters <= 120
                ? '100'
                : (distToTurnMeters <= 280 ? '200' : '500'));
        final prompt = bucket == 'now'
            ? instruction
            : 'In $bucket metres, $instruction';
        unawaited(
          ref.read(voiceGuidanceServiceProvider).speak(
                prompt,
                enabled: true,
                dedupeKey: 'step_$bestIdx|$bucket',
              ),
        );
      }
    }

    // 4. Off-route detection & automatic OSRM rerouting
    var isOffRoute = false;
    var offRouteMeters = 0.0;
    if (tour.routePolyline.length >= 2 &&
        nextStop != null &&
        !tour.isCalculatingRoute) {
      offRouteMeters = OsrmRoutingService.distanceToPolylineMeters(
        currentPos,
        tour.routePolyline,
      );
      if (offRouteMeters > MapConfig.offRouteThresholdMeters) {
        isOffRoute = true;
        final canReroute = _lastRerouteAt == null ||
            now.difference(_lastRerouteAt!).inSeconds >= 20;
        if (canReroute) {
          _lastRerouteAt = now;
          unawaited(
            ref
                .read(tourSessionProvider.notifier)
                .recalculateActiveRoute(fromOrigin: currentPos),
          );
          unawaited(
            notifyService.notifyRouteChanged(
              reason: 'Off route detected, recalculating route',
              remainingKm: tour.remainingKm,
              notificationsEnabled: notificationsEnabled,
            ),
          );
        }
      }
    }

    // 5. Trip progress %
    final totalTargetKm = math.max(tour.totalKm, travelled + (distToStopMeters / 1000.0));
    final completedRatio = tour.totalKm > 0
        ? ((tour.completedKm + travelled).clamp(0.0, tour.totalKm) / tour.totalKm)
        : (totalTargetKm > 0 ? (travelled / totalTargetKm) : 0.0);
    final pct = (completedRatio * 100).round().clamp(0, 100);

    state = state.copyWith(
      distanceTravelledKm: double.parse(travelled.toStringAsFixed(2)),
      currentSpeedKmh: double.parse(speedKmh.toStringAsFixed(1)),
      nextInstruction: instruction,
      nextManeuverType: maneuverType,
      nextManeuverModifier: maneuverModifier,
      currentRoadName: currentRoadName,
      distanceToNextTurnMeters: distToTurnMeters,
      distanceToNextStopMeters: distToStopMeters,
      remainingRouteDistanceMeters: remainingRouteMeters,
      etaToNextStopMinutes: etaNextMins,
      estimatedArrivalTime: etaClock,
      progressPercent: pct,
      isOffRoute: isOffRoute,
      distanceOffRouteMeters: offRouteMeters,
      bearingDegrees: vehicleBearing,
      snappedPosition: snap.snappedPoint,
      isSnappedToRoute: snap.isSnappedToRoute,
      lastVisitedStopName: visitedName,
      arrivedStopName: visitedName,
    );
  }
}

final navigationProvider =
    NotifierProvider<NavigationController, NavigationState>(
  NavigationController.new,
);
