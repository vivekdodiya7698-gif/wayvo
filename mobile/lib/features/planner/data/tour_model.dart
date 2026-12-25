import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
import '../../../core/maps/routing_service.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../destinations/data/destination_model.dart';

enum TourStatus { planned, active, paused, completed, cancelled }

enum StopStatus { upcoming, completed, skipped, replaced }

class TourStop {
  const TourStop({
    required this.id,
    required this.destination,
    required this.seq,
    required this.dayNo,
    required this.etaLabel,
    required this.driveKmFromPrev,
    required this.driveMinutesFromPrev,
    this.status = StopStatus.upcoming,
  });

  final String id;
  final Destination destination;
  final int seq;
  final int dayNo;
  final String etaLabel;
  final double driveKmFromPrev;
  final int driveMinutesFromPrev;
  final StopStatus status;

  String get name => destination.name;
  double get latitude => destination.latitude;
  double get longitude => destination.longitude;
  bool get hasSevereWeatherWarning => destination.weather.isSevere;
  LatLng get latLng => LatLng(destination.latitude, destination.longitude);

  TourStop copyWith({
    Destination? destination,
    int? seq,
    int? dayNo,
    String? etaLabel,
    double? driveKmFromPrev,
    int? driveMinutesFromPrev,
    StopStatus? status,
  }) {
    return TourStop(
      id: id,
      destination: destination ?? this.destination,
      seq: seq ?? this.seq,
      dayNo: dayNo ?? this.dayNo,
      etaLabel: etaLabel ?? this.etaLabel,
      driveKmFromPrev: driveKmFromPrev ?? this.driveKmFromPrev,
      driveMinutesFromPrev: driveMinutesFromPrev ?? this.driveMinutesFromPrev,
      status: status ?? this.status,
    );
  }
}

class Tour {
  const Tour({
    required this.id,
    required this.title,
    required this.dateLabel,
    required this.status,
    required this.stops,
    required this.totalKm,
    required this.totalMinutes,
    required this.totalDays,
    this.startName = 'Current Location',
    this.startLat,
    this.startLng,
    this.routePolyline = const [],
    this.alternativeRoutes = const [],
    this.selectedRouteIndex = 0,
    this.isOsrmRoute = false,
    this.isCalculatingRoute = false,
    this.routeError,
    this.backendTripId,
    this.navigationSteps = const [],
    this.startedAt,
    this.completedAt,
    this.actualDistanceKm,
    this.gpsTrackingEnabled = false,
    this.travellersCount = 1,
    this.estimatedFuelCostInr,
  });

  final String id;
  final String title;
  final String dateLabel;
  final TourStatus status;
  final List<TourStop> stops;
  final double totalKm;
  final int totalMinutes;
  final int totalDays;

  final String startName;
  final double? startLat;
  final double? startLng;
  final List<LatLng> routePolyline;
  final List<RouteOption> alternativeRoutes;
  final int selectedRouteIndex;
  final bool isOsrmRoute;
  final bool isCalculatingRoute;
  final String? routeError;
  final int? backendTripId;
  final List<RouteStep> navigationSteps;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final double? actualDistanceKm;
  final bool gpsTrackingEnabled;
  final int travellersCount;
  final double? estimatedFuelCostInr;

  /// Only explicitly started (`active`) or temporarily `paused` trips may be
  /// shown in the Home Screen Resume Trip card.
  bool get isResumable =>
      status == TourStatus.active || status == TourStatus.paused;

  int get completedVisibleCount =>
      visibleStops.where((s) => s.status == StopStatus.completed).length;

  LatLng? get startLatLng =>
      (startLat != null && startLng != null) ? LatLng(startLat!, startLng!) : null;

  List<TourStop> get visibleStops =>
      stops.where((s) => s.status != StopStatus.replaced).toList();

  TourStop? get currentStop {
    for (final stop in stops) {
      if (stop.status == StopStatus.upcoming) return stop;
    }
    return null;
  }

  TourStop? get nextAfterCurrent {
    var skippedFirst = false;
    for (final stop in stops) {
      if (stop.status == StopStatus.upcoming) {
        if (!skippedFirst) {
          skippedFirst = true;
        } else {
          return stop;
        }
      }
    }
    return null;
  }

  TourStop? get finalDestinationStop {
    final active = visibleStops;
    return active.isEmpty ? null : active.last;
  }

  /// Current trip day derived from the next unvisited stop (or final day).
  int get currentDayNo => currentStop?.dayNo ?? math.max(1, totalDays);

  double get completedKm {
    var sum = 0.0;
    for (final stop in stops) {
      if (stop.status == StopStatus.completed) {
        sum += stop.driveKmFromPrev;
      }
    }
    return double.parse(sum.toStringAsFixed(1));
  }

  double get remainingKm {
    final rem = math.max(0.0, totalKm - completedKm);
    return double.parse(rem.toStringAsFixed(1));
  }

  String get formattedDuration =>
      DurationFormatter.formatHoursMinutes(totalMinutes);

  String get formattedActualDuration {
    if (startedAt == null) return formattedDuration;
    final end = completedAt ?? DateTime.now();
    final mins = math.max(1, end.difference(startedAt!).inMinutes);
    return DurationFormatter.formatHoursMinutes(mins);
  }

  Tour copyWith({
    String? title,
    String? dateLabel,
    TourStatus? status,
    List<TourStop>? stops,
    double? totalKm,
    int? totalMinutes,
    int? totalDays,
    String? startName,
    double? startLat,
    double? startLng,
    List<LatLng>? routePolyline,
    List<RouteOption>? alternativeRoutes,
    int? selectedRouteIndex,
    bool? isOsrmRoute,
    bool? isCalculatingRoute,
    String? routeError,
    bool clearRouteError = false,
    int? backendTripId,
    List<RouteStep>? navigationSteps,
    DateTime? startedAt,
    DateTime? completedAt,
    double? actualDistanceKm,
    bool? gpsTrackingEnabled,
    int? travellersCount,
    double? estimatedFuelCostInr,
  }) {
    return Tour(
      id: id,
      title: title ?? this.title,
      dateLabel: dateLabel ?? this.dateLabel,
      status: status ?? this.status,
      stops: stops ?? this.stops,
      totalKm: totalKm ?? this.totalKm,
      totalMinutes: totalMinutes ?? this.totalMinutes,
      totalDays: totalDays ?? this.totalDays,
      startName: startName ?? this.startName,
      startLat: startLat ?? this.startLat,
      startLng: startLng ?? this.startLng,
      routePolyline: routePolyline ?? this.routePolyline,
      alternativeRoutes: alternativeRoutes ?? this.alternativeRoutes,
      selectedRouteIndex: selectedRouteIndex ?? this.selectedRouteIndex,
      isOsrmRoute: isOsrmRoute ?? this.isOsrmRoute,
      isCalculatingRoute: isCalculatingRoute ?? this.isCalculatingRoute,
      routeError: clearRouteError ? null : (routeError ?? this.routeError),
      backendTripId: backendTripId ?? this.backendTripId,
      navigationSteps: navigationSteps ?? this.navigationSteps,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      actualDistanceKm: actualDistanceKm ?? this.actualDistanceKm,
      gpsTrackingEnabled: gpsTrackingEnabled ?? this.gpsTrackingEnabled,
      travellersCount: travellersCount ?? this.travellersCount,
      estimatedFuelCostInr: estimatedFuelCostInr ?? this.estimatedFuelCostInr,
    );
  }
}
