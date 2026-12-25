import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';
import '../network/api_client.dart';
import '../utils/duration_formatter.dart';
import 'map_config.dart';

class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.name,
    required this.distanceMeters,
    required this.durationSeconds,
    this.maneuverType = '',
    this.maneuverModifier = '',
    this.maneuverLocation,
  });

  final String instruction;
  final String name;
  final double distanceMeters;
  final double durationSeconds;
  final String maneuverType;
  final String maneuverModifier;
  final LatLng? maneuverLocation;
}

class RouteLeg {
  const RouteLeg({
    required this.distanceMeters,
    required this.durationSeconds,
    this.summary = '',
    this.steps = const [],
  });

  final double distanceMeters;
  final double durationSeconds;
  final String summary;
  final List<RouteStep> steps;

  double get distanceKm => distanceMeters / 1000.0;
  int get durationMinutes => math.max(1, (durationSeconds / 60.0).round());
}

class RouteOption {
  const RouteOption({
    required this.index,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.polylinePoints,
    required this.legs,
    this.isOsrmVerified = true,
  });

  final int index;
  final double distanceMeters;
  final double durationSeconds;
  final List<LatLng> polylinePoints;
  final List<RouteLeg> legs;
  final bool isOsrmVerified;

  double get distanceKm => double.parse((distanceMeters / 1000.0).toStringAsFixed(1));
  int get durationMinutes => math.max(1, (durationSeconds / 60.0).round());

  String get formattedDuration =>
      DurationFormatter.formatHoursMinutes(durationMinutes);
}

class RouteCalculationResult {
  const RouteCalculationResult({
    required this.primary,
    this.alternatives = const [],
    this.source = 'osrm',
    this.errorMessage,
  });

  final RouteOption primary;
  final List<RouteOption> alternatives;
  final String source;
  final String? errorMessage;

  List<RouteOption> get allOptions => [primary, ...alternatives];
}

class OptimizedOrderResult {
  const OptimizedOrderResult({
    required this.orderedIndices,
    required this.route,
    required this.source,
  });

  /// Indices into the original input list (excluding fixed start if prepended).
  final List<int> orderedIndices;
  final RouteOption route;
  final String source;
}

class RoutingException implements Exception {
  const RoutingException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Provider-agnostic routing interface so OSRM can be replaced with a self-hosted
/// OSRM/Valhalla/GraphHopper instance without touching UI widgets.
abstract class RoutingService {
  Future<RouteCalculationResult> calculateRoute(
    List<LatLng> waypoints, {
    bool alternatives = true,
    bool steps = true,
  });

  Future<OptimizedOrderResult> optimizeTripWaypoints(
    List<LatLng> waypoints, {
    bool fixFirst = true,
    bool fixLast = false,
  });
}

class OsrmRoutingService implements RoutingService {
  OsrmRoutingService({Dio? directDio})
      : _directDio = directDio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 12),
                headers: const {'User-Agent': MapConfig.userAgent},
              ),
            );

  final Dio _directDio;
  final Map<String, RouteCalculationResult> _routeCache = {};

  static String formatOsrmCoordinates(List<LatLng> waypoints) {
    // OSRM strictly expects longitude,latitude order.
    return waypoints
        .map((p) => '${p.longitude.toStringAsFixed(6)},${p.latitude.toStringAsFixed(6)}')
        .join(';');
  }

  static List<LatLng> decodeGeoJsonCoordinates(List<dynamic> coords) {
    final points = <LatLng>[];
    for (final item in coords) {
      if (item is List && item.length >= 2) {
        final lng = (item[0] as num).toDouble();
        final lat = (item[1] as num).toDouble();
        points.add(LatLng(lat, lng));
      }
    }
    return points;
  }

  @override
  Future<RouteCalculationResult> calculateRoute(
    List<LatLng> waypoints, {
    bool alternatives = true,
    bool steps = true,
  }) async {
    if (waypoints.length < 2) {
      throw const RoutingException('At least 2 points are required to calculate a route.');
    }

    final coordStr = formatOsrmCoordinates(waypoints);
    final cacheKey = '$coordStr|$alternatives|$steps';
    final cached = _routeCache[cacheKey];
    if (cached != null) return cached;

    // 1. Try WAYVO backend proxy first (provides server caching & throttling).
    try {
      final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
        '/maps/route',
        queryParameters: {
          'coordinates': coordStr,
          'alternatives': alternatives.toString(),
          'steps': steps.toString(),
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (res.data?['success'] == true && data != null) {
        final parsed = _parseBackendRoutes(data);
        _routeCache[cacheKey] = parsed;
        return parsed;
      }
    } catch (_) {
      // Fallback to direct OSRM endpoint if backend isn't running locally.
    }

    // 2. Direct OSRM endpoint: /route/v1/driving/lon,lat;lon,lat?overview=full&geometries=geojson&steps=true
    try {
      final url = '${MapConfig.osrmBaseUrl}/route/v1/driving/$coordStr';
      final res = await _directDio.get<Map<String, dynamic>>(
        url,
        queryParameters: {
          'overview': 'full',
          'geometries': 'geojson',
          'steps': steps.toString(),
          'alternatives': alternatives.toString(),
        },
      );

      final body = res.data;
      if (body == null || body['code'] != 'Ok') {
        throw RoutingException(
          body?['message']?.toString() ?? 'OSRM did not return a valid route.',
        );
      }

      final rawRoutes = (body['routes'] as List<dynamic>?) ?? const [];
      if (rawRoutes.isEmpty) {
        throw const RoutingException('No drivable road route found between selected stops.');
      }

      final options = <RouteOption>[];
      for (var i = 0; i < rawRoutes.length; i++) {
        final r = rawRoutes[i] as Map<String, dynamic>;
        final geom = (r['geometry'] as Map<String, dynamic>?) ?? const {};
        final coords = (geom['coordinates'] as List<dynamic>?) ?? const [];
        final legsRaw = (r['legs'] as List<dynamic>?) ?? const [];

        options.add(
          RouteOption(
            index: i,
            distanceMeters: (r['distance'] as num?)?.toDouble() ?? 0.0,
            durationSeconds: (r['duration'] as num?)?.toDouble() ?? 0.0,
            polylinePoints: decodeGeoJsonCoordinates(coords),
            legs: legsRaw.map((l) => _parseOsrmLeg(l as Map<String, dynamic>)).toList(),
            isOsrmVerified: true,
          ),
        );
      }

      final result = RouteCalculationResult(
        primary: options.first,
        alternatives: options.skip(1).toList(),
        source: 'osrm_direct',
      );
      _routeCache[cacheKey] = result;
      return result;
    } on RoutingException {
      rethrow;
    } catch (e) {
      throw RoutingException('Unable to reach OSRM routing service: $e');
    }
  }

  @override
  Future<OptimizedOrderResult> optimizeTripWaypoints(
    List<LatLng> waypoints, {
    bool fixFirst = true,
    bool fixLast = false,
  }) async {
    if (waypoints.length < 2) {
      throw const RoutingException('At least 2 waypoints are required for optimization.');
    }

    final coordStr = formatOsrmCoordinates(waypoints);
    final sourceParam = fixFirst ? 'first' : 'any';
    final destParam = fixLast ? 'last' : 'any';

    // 1. Try backend /maps/optimize first.
    try {
      final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
        '/maps/optimize',
        queryParameters: {
          'coordinates': coordStr,
          'roundtrip': 'false',
          'source': sourceParam,
          'destination': destParam,
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (res.data?['success'] == true && data != null) {
        final geom = (data['geometry'] as Map<String, dynamic>?) ?? const {};
        final coords = (geom['coordinates'] as List<dynamic>?) ?? const [];
        final legsRaw = (data['legs'] as List<dynamic>?) ?? const [];
        final wpsRaw = (data['waypoints'] as List<dynamic>?) ?? const [];

        final sortedWps = wpsRaw
            .map((e) => e as Map<String, dynamic>)
            .toList()
          ..sort(
            (a, b) => ((a['tripsIndex'] ?? a['waypoint_index']) as num)
                .compareTo((b['tripsIndex'] ?? b['waypoint_index']) as num),
          );
        final indices = sortedWps
            .map((w) => ((w['inputIndex'] ?? w['waypoint_index']) as num).toInt())
            .toList();

        return OptimizedOrderResult(
          orderedIndices: indices,
          route: RouteOption(
            index: 0,
            distanceMeters: (data['distanceMeters'] as num?)?.toDouble() ?? 0.0,
            durationSeconds: (data['durationSeconds'] as num?)?.toDouble() ?? 0.0,
            polylinePoints: decodeGeoJsonCoordinates(coords),
            legs: legsRaw.map((l) => _parseBackendLeg(l as Map<String, dynamic>)).toList(),
            isOsrmVerified: true,
          ),
          source: 'osrm_trip_backend',
        );
      }
    } catch (_) {}

    // 2. Direct OSRM /trip/v1/driving/
    try {
      final url = '${MapConfig.osrmBaseUrl}/trip/v1/driving/$coordStr';
      final res = await _directDio.get<Map<String, dynamic>>(
        url,
        queryParameters: {
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'true',
          'roundtrip': 'false',
          'source': sourceParam,
          'destination': destParam,
        },
      );

      final body = res.data;
      if (body == null || body['code'] != 'Ok') {
        throw RoutingException(body?['message']?.toString() ?? 'OSRM trip optimization failed.');
      }

      final trips = (body['trips'] as List<dynamic>?) ?? const [];
      if (trips.isEmpty) {
        throw const RoutingException('OSRM returned no optimized trip.');
      }

      final trip = trips.first as Map<String, dynamic>;
      final geom = (trip['geometry'] as Map<String, dynamic>?) ?? const {};
      final coords = (geom['coordinates'] as List<dynamic>?) ?? const [];
      final legsRaw = (trip['legs'] as List<dynamic>?) ?? const [];
      final rawWaypoints = (body['waypoints'] as List<dynamic>?) ?? const [];

      // Each item in body['waypoints'] corresponds to input index i, and has waypoint_index = order in trip.
      final indexed = <MapEntry<int, int>>[];
      for (var inputIdx = 0; inputIdx < rawWaypoints.length; inputIdx++) {
        final wp = rawWaypoints[inputIdx] as Map<String, dynamic>;
        final tripPos = (wp['waypoint_index'] as num?)?.toInt() ?? inputIdx;
        indexed.add(MapEntry(inputIdx, tripPos));
      }
      indexed.sort((a, b) => a.value.compareTo(b.value));

      return OptimizedOrderResult(
        orderedIndices: indexed.map((e) => e.key).toList(),
        route: RouteOption(
          index: 0,
          distanceMeters: (trip['distance'] as num?)?.toDouble() ?? 0.0,
          durationSeconds: (trip['duration'] as num?)?.toDouble() ?? 0.0,
          polylinePoints: decodeGeoJsonCoordinates(coords),
          legs: legsRaw.map((l) => _parseOsrmLeg(l as Map<String, dynamic>)).toList(),
          isOsrmVerified: true,
        ),
        source: 'osrm_trip_direct',
      );
    } on RoutingException {
      rethrow;
    } catch (e) {
      throw RoutingException('Unable to optimize trip via OSRM: $e');
    }
  }

  RouteCalculationResult _parseBackendRoutes(Map<String, dynamic> data) {
    final rawRoutes = (data['routes'] as List<dynamic>?) ?? const [];
    final options = <RouteOption>[];
    for (var i = 0; i < rawRoutes.length; i++) {
      final r = rawRoutes[i] as Map<String, dynamic>;
      final geom = (r['geometry'] as Map<String, dynamic>?) ?? const {};
      final coords = (geom['coordinates'] as List<dynamic>?) ?? const [];
      final legsRaw = (r['legs'] as List<dynamic>?) ?? const [];
      options.add(
        RouteOption(
          index: i,
          distanceMeters: (r['distanceMeters'] as num?)?.toDouble() ?? 0.0,
          durationSeconds: (r['durationSeconds'] as num?)?.toDouble() ?? 0.0,
          polylinePoints: decodeGeoJsonCoordinates(coords),
          legs: legsRaw.map((l) => _parseBackendLeg(l as Map<String, dynamic>)).toList(),
          isOsrmVerified: true,
        ),
      );
    }
    return RouteCalculationResult(
      primary: options.first,
      alternatives: options.skip(1).toList(),
      source: 'osrm_backend',
    );
  }

  RouteLeg _parseBackendLeg(Map<String, dynamic> leg) {
    final stepsRaw = (leg['steps'] as List<dynamic>?) ?? const [];
    return RouteLeg(
      distanceMeters: (leg['distanceMeters'] as num?)?.toDouble() ?? 0.0,
      durationSeconds: (leg['durationSeconds'] as num?)?.toDouble() ?? 0.0,
      summary: leg['summary']?.toString() ?? '',
      steps: stepsRaw.map((s) {
        final m = s as Map<String, dynamic>;
        return RouteStep(
          instruction: m['instruction']?.toString() ?? '',
          name: m['name']?.toString() ?? '',
          distanceMeters: (m['distanceMeters'] as num?)?.toDouble() ?? 0.0,
          durationSeconds: (m['durationSeconds'] as num?)?.toDouble() ?? 0.0,
        );
      }).toList(),
    );
  }

  RouteLeg _parseOsrmLeg(Map<String, dynamic> leg) {
    final stepsRaw = (leg['steps'] as List<dynamic>?) ?? const [];
    return RouteLeg(
      distanceMeters: (leg['distance'] as num?)?.toDouble() ?? 0.0,
      durationSeconds: (leg['duration'] as num?)?.toDouble() ?? 0.0,
      summary: leg['summary']?.toString() ?? '',
      steps: stepsRaw.map((s) {
        final m = s as Map<String, dynamic>;
        final maneuver = (m['maneuver'] as Map<String, dynamic>?) ?? const {};
        final type = maneuver['type']?.toString() ?? '';
        final modifier = maneuver['modifier']?.toString() ?? '';
        final rawLoc = maneuver['location'];
        LatLng? maneuverLocation;
        if (rawLoc is List && rawLoc.length >= 2) {
          maneuverLocation = LatLng(
            (rawLoc[1] as num).toDouble(),
            (rawLoc[0] as num).toDouble(),
          );
        }
        final roadName = m['name']?.toString() ?? '';
        final instruction = _formatManeuver(type, modifier, roadName);
        return RouteStep(
          instruction: instruction,
          name: roadName,
          distanceMeters: (m['distance'] as num?)?.toDouble() ?? 0.0,
          durationSeconds: (m['duration'] as num?)?.toDouble() ?? 0.0,
          maneuverType: type,
          maneuverModifier: modifier,
          maneuverLocation: maneuverLocation,
        );
      }).toList(),
    );
  }

  static String _formatManeuver(String type, String modifier, String roadName) {
    final road = roadName.isNotEmpty ? ' onto $roadName' : '';
    switch (type) {
      case 'depart':
        return roadName.isNotEmpty ? 'Head toward $roadName' : 'Start driving';
      case 'arrive':
        return 'Arrive at your destination';
      case 'roundabout':
      case 'rotary':
        return 'Enter roundabout${modifier.isNotEmpty ? ' and turn $modifier' : ''}$road';
      case 'turn':
      case 'new name':
      case 'merge':
      case 'fork':
      case 'off ramp':
      case 'on ramp':
      case 'end of road':
        final dir = modifier.isNotEmpty ? modifier : 'ahead';
        return 'Turn $dir$road';
      case 'continue':
      default:
        if (modifier.contains('left')) return 'Keep left$road';
        if (modifier.contains('right')) return 'Keep right$road';
        return 'Continue straight$road';
    }
  }

  /// Computes shortest distance in metres from a GPS point to a route polyline.
  static double distanceToPolylineMeters(LatLng point, List<LatLng> polyline) {
    if (polyline.isEmpty) return 0.0;
    const dist = Distance();
    if (polyline.length == 1) {
      return dist.as(LengthUnit.Meter, point, polyline.first);
    }

    var minMeters = double.infinity;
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
      final closest = LatLng(
        a.latitude + t * (b.latitude - a.latitude),
        a.longitude + t * (b.longitude - a.longitude),
      );
      final d = dist.as(LengthUnit.Meter, point, closest);
      if (d < minMeters) minMeters = d;
    }
    return minMeters.isFinite ? minMeters : 0.0;
  }
}
