import 'package:flutter_map/flutter_map.dart';
import 'map_config.dart';

enum MapViewType { normal, satellite }

/// Abstracts map tile source configuration so tile providers (public OSM dev
/// tiles, hosted OSM tiles, or satellite imagery) can be swapped cleanly.
abstract class MapTileService {
  String get providerId;
  String get tileUrlTemplate;
  String get attributionText;
  String get userAgentPackageName;
  Map<String, String> get headers;
  double get minZoom;
  double get maxZoom;
  TileProvider buildTileProvider();
}

class OsmMapTileService implements MapTileService {
  const OsmMapTileService({
    this.viewType = MapViewType.normal,
    this.customTileUrl,
    this.customAttribution,
  });

  final MapViewType viewType;
  final String? customTileUrl;
  final String? customAttribution;

  @override
  String get providerId =>
      viewType == MapViewType.satellite ? 'satellite' : MapConfig.mapProvider;

  @override
  String get tileUrlTemplate =>
      customTileUrl ??
      (viewType == MapViewType.satellite
          ? MapConfig.satelliteTileUrl
          : MapConfig.osmTileUrl);

  @override
  String get attributionText =>
      customAttribution ??
      (viewType == MapViewType.satellite
          ? MapConfig.satelliteAttribution
          : MapConfig.osmAttribution);

  @override
  String get userAgentPackageName => MapConfig.appPackageName;

  @override
  Map<String, String> get headers => <String, String>{
        'User-Agent': MapConfig.userAgent,
      };

  @override
  double get minZoom => MapConfig.worldMinZoom;

  @override
  double get maxZoom => 19.0;

  @override
  TileProvider buildTileProvider() {
    return NetworkTileProvider(headers: headers);
  }
}
