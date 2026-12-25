import 'package:latlong2/latlong.dart';

/// Central configuration for WAYVO's open-source mapping stack.
/// Providers can be swapped via `--dart-define` without modifying UI widgets.
abstract final class MapConfig {
  static const String mapProvider = String.fromEnvironment(
    'MAP_PROVIDER',
    defaultValue: 'osm',
  );

  static const String routingProvider = String.fromEnvironment(
    'ROUTING_PROVIDER',
    defaultValue: 'osrm',
  );

  static const String geocodingProvider = String.fromEnvironment(
    'GEOCODING_PROVIDER',
    defaultValue: 'configurable',
  );

  static const String poiProvider = String.fromEnvironment(
    'POI_PROVIDER',
    defaultValue: 'configurable',
  );

  static const String osmTileUrl = String.fromEnvironment(
    'OSM_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  static const String satelliteTileUrl = String.fromEnvironment(
    'SATELLITE_TILE_URL',
    defaultValue:
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
  );

  static const String osrmBaseUrl = String.fromEnvironment(
    'OSRM_BASE_URL',
    defaultValue: 'https://router.project-osrm.org',
  );

  static const String nominatimBaseUrl = String.fromEnvironment(
    'NOMINATIM_BASE_URL',
    defaultValue: 'https://nominatim.openstreetmap.org',
  );

  static const String overpassBaseUrl = String.fromEnvironment(
    'OVERPASS_BASE_URL',
    defaultValue: 'https://overpass-api.de/api/interpreter',
  );

  static const String userAgent = String.fromEnvironment(
    'MAP_USER_AGENT',
    defaultValue: 'WAYVO/1.0 (https://wayvo.app; contact@wayvo.app)',
  );

  static const String appPackageName = 'com.smarttourguide.smart_tour_guide';

  static const String osmAttribution = '© OpenStreetMap contributors';
  static const String satelliteAttribution = 'Tiles © Esri · © OpenStreetMap contributors';

  /// Geographical centre of India for default regional view.
  static const LatLng indiaCenter = LatLng(22.5937, 78.9629);
  static const double indiaInitialZoom = 4.7;

  /// Worldwide map centre & zoom limits.
  static const LatLng worldCenter = LatLng(20.0, 0.0);
  static const double worldInitialZoom = 2.4;
  static const double worldMinZoom = 2.0;

  /// Off-route deviation threshold (metres) before triggering automatic OSRM reroute.
  static const double offRouteThresholdMeters = 150.0;

  /// Approaching destination alert distance (metres).
  static const double approachingThresholdMeters = 1000.0;

  /// Auto-visited proximity arrival distance (metres) when stop geofence isn't set.
  static const double arrivalThresholdMeters = 200.0;

  /// Bounding coordinates covering all of India (including islands).
  static const LatLng indiaSouthWest = LatLng(6.5, 68.0);
  static const LatLng indiaNorthEast = LatLng(37.5, 97.5);

  /// Poor GPS accuracy threshold in metres.
  static const double poorAccuracyThresholdMeters = 50.0;
}
