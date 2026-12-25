import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

/// Result of matching a raw GPS coordinate against a route polyline.
class RoadSnapResult {
  const RoadSnapResult({
    required this.snappedPoint,
    required this.bearingDegrees,
    required this.distanceFromRouteMeters,
    required this.segmentIndex,
    required this.isSnappedToRoute,
    required this.remainingDistanceMeters,
  });

  final LatLng snappedPoint;
  final double bearingDegrees;
  final double distanceFromRouteMeters;
  final int segmentIndex;
  final bool isSnappedToRoute;
  final double remainingDistanceMeters;
}

/// Pure geometry helpers for road snapping, bearing calculation, shortest-angle
/// interpolation, and remaining route distance computation.
abstract final class RoadMatcher {
  static const Distance _distance = Distance();

  static double distanceMeters(LatLng a, LatLng b) {
    return _distance.as(LengthUnit.Meter, a, b);
  }

  /// Computes true forward azimuth/bearing in degrees [0, 360) from [from] to [to].
  static double computeBearingDegrees(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180.0;
    final lat2 = to.latitude * math.pi / 180.0;
    final dLon = (to.longitude - from.longitude) * math.pi / 180.0;
    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final rad = math.atan2(y, x);
    final deg = (rad * 180.0 / math.pi + 360.0) % 360.0;
    return deg.isFinite ? deg : 0.0;
  }

  /// Normalizes any angle to [0, 360).
  static double normalizeDegrees(double deg) {
    if (!deg.isFinite) return 0.0;
    return (deg % 360.0 + 360.0) % 360.0;
  }

  /// Returns shortest signed angular delta in (-180, 180] from [fromDeg] to [toDeg].
  static double shortestAngleDeltaDegrees(double fromDeg, double toDeg) {
    final diff = (toDeg - fromDeg + 540.0) % 360.0 - 180.0;
    return diff == -180.0 ? 180.0 : diff;
  }

  /// Smoothly interpolates between two bearings along the shortest arc.
  static double lerpBearingDegrees(double fromDeg, double toDeg, double t) {
    final clamped = t.clamp(0.0, 1.0);
    return normalizeDegrees(
      fromDeg + shortestAngleDeltaDegrees(fromDeg, toDeg) * clamped,
    );
  }

  /// Linearly interpolates between two geographic points.
  static LatLng lerpLatLng(LatLng from, LatLng to, double t) {
    final clamped = t.clamp(0.0, 1.0);
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * clamped,
      from.longitude + (to.longitude - from.longitude) * clamped,
    );
  }

  /// Projects [point] onto the closest segment of [polyline].
  /// If within [maxSnapMeters], returns the snapped point on the road and the
  /// segment's forward bearing. Otherwise returns the raw [point].
  static RoadSnapResult snapToPolyline(
    LatLng point,
    List<LatLng> polyline, {
    double maxSnapMeters = 60.0,
    double fallbackBearingDegrees = 0.0,
  }) {
    if (polyline.length < 2) {
      return RoadSnapResult(
        snappedPoint: point,
        bearingDegrees: normalizeDegrees(fallbackBearingDegrees),
        distanceFromRouteMeters: polyline.isEmpty
            ? 0.0
            : distanceMeters(point, polyline.first),
        segmentIndex: 0,
        isSnappedToRoute: false,
        remainingDistanceMeters: 0.0,
      );
    }

    var minMeters = double.infinity;
    var bestPoint = point;
    var bestSegmentIndex = 0;
    var bestBearing = normalizeDegrees(fallbackBearingDegrees);
    final cosLat = math.cos(point.latitude * math.pi / 180.0);

    for (var i = 0; i < polyline.length - 1; i += 1) {
      final a = polyline[i];
      final b = polyline[i + 1];
      final ax = (a.longitude - point.longitude) * cosLat;
      final ay = a.latitude - point.latitude;
      final bx = (b.longitude - point.longitude) * cosLat;
      final by = b.latitude - point.latitude;
      final dx = bx - ax;
      final dy = by - ay;
      final lenSq = dx * dx + dy * dy;
      var t = lenSq > 1e-12 ? (-(ax * dx + ay * dy) / lenSq) : 0.0;
      t = t.clamp(0.0, 1.0);
      final candidate = LatLng(
        a.latitude + t * (b.latitude - a.latitude),
        a.longitude + t * (b.longitude - a.longitude),
      );
      final d = distanceMeters(point, candidate);
      if (d < minMeters) {
        minMeters = d;
        bestPoint = candidate;
        bestSegmentIndex = i;
        if (distanceMeters(a, b) > 1.0) {
          bestBearing = computeBearingDegrees(a, b);
        }
      }
    }

    final snapped = minMeters.isFinite && minMeters <= maxSnapMeters;
    final remaining = snapped
        ? remainingPolylineDistanceMeters(bestPoint, bestSegmentIndex, polyline)
        : 0.0;

    return RoadSnapResult(
      snappedPoint: snapped ? bestPoint : point,
      bearingDegrees: snapped
          ? bestBearing
          : normalizeDegrees(fallbackBearingDegrees),
      distanceFromRouteMeters: minMeters.isFinite ? minMeters : 0.0,
      segmentIndex: bestSegmentIndex,
      isSnappedToRoute: snapped,
      remainingDistanceMeters: remaining,
    );
  }

  /// Sums road distance in metres from [snappedPoint] on [segmentIndex] to the
  /// end of [polyline].
  static double remainingPolylineDistanceMeters(
    LatLng snappedPoint,
    int segmentIndex,
    List<LatLng> polyline,
  ) {
    if (polyline.length < 2) return 0.0;
    final safeIndex = segmentIndex.clamp(0, polyline.length - 2);
    var total = distanceMeters(snappedPoint, polyline[safeIndex + 1]);
    for (var i = safeIndex + 1; i < polyline.length - 1; i += 1) {
      total += distanceMeters(polyline[i], polyline[i + 1]);
    }
    return total;
  }
}
