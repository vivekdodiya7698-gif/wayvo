import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../features/destinations/presentation/destinations_provider.dart';
import '../utils/location_formatter.dart';
import 'geocoding_service.dart';
import 'location_service.dart';
import 'map_config.dart';
import 'map_tile_service.dart';
import 'nearby_places_service.dart';
import 'routing_service.dart';

class MapViewTypeNotifier extends Notifier<MapViewType> {
  @override
  MapViewType build() => MapViewType.normal;

  void toggle() {
    state = state == MapViewType.normal
        ? MapViewType.satellite
        : MapViewType.normal;
  }

  void setViewType(MapViewType type) {
    state = type;
  }
}

final mapViewTypeProvider =
    NotifierProvider<MapViewTypeNotifier, MapViewType>(
  MapViewTypeNotifier.new,
);

final mapTileServiceProvider = Provider<MapTileService>(
  (ref) => OsmMapTileService(viewType: ref.watch(mapViewTypeProvider)),
);

final routingServiceProvider = Provider<RoutingService>(
  (ref) => OsrmRoutingService(),
);

final geocodingServiceProvider = Provider<GeocodingService>(
  (ref) => ConfigurableGeocodingService(ref.watch(destinationRepositoryProvider)),
);

final nearbyPlacesServiceProvider = Provider<NearbyPlacesService>(
  (ref) => OsmNearbyPlacesService(ref.watch(destinationRepositoryProvider)),
);

final locationServiceProvider = Provider<LocationService>(
  (ref) => LocationService(ref.watch(geocodingServiceProvider)),
);

class GpsNotifier extends Notifier<GpsSnapshot> {
  StreamSubscription<Position>? _sub;
  DateTime? _lastReverseGeocodeAt;
  Future<GpsSnapshot>? _inFlightFetch;

  @override
  GpsSnapshot build() {
    ref.onDispose(() {
      _sub?.cancel();
    });
    return const GpsSnapshot(
      status: LocationStatus.initial,
      locationName: 'Detecting GPS location...',
    );
  }

  Future<GpsSnapshot> refreshCurrentLocation({
    bool requestPermission = true,
  }) async {
    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    final completer = Completer<GpsSnapshot>();
    _inFlightFetch = completer.future;

    // Preserve previous position while refreshing so existing marker does not flicker away.
    state = state.copyWith(status: LocationStatus.loading, clearMessage: true);
    try {
      final svc = ref.read(locationServiceProvider);
      final snapshot = await svc.fetchCurrentLocation(
        requestPermissionIfNeeded: requestPermission,
      );
      state = snapshot;
      completer.complete(snapshot);
      return snapshot;
    } catch (e) {
      final errSnap = GpsSnapshot(
        status: LocationStatus.error,
        message: 'GPS unavailable: $e',
      );
      state = errSnap;
      completer.complete(errSnap);
      return errSnap;
    } finally {
      _inFlightFetch = null;
    }
  }

  Future<void> startLiveTracking() async {
    final current = await refreshCurrentLocation(requestPermission: true);
    if (!ref.mounted || !current.hasCoordinates) return;

    await _sub?.cancel();
    if (!ref.mounted) return;
    final svc = ref.read(locationServiceProvider);
    final geocoder = ref.read(geocodingServiceProvider);

    _sub = svc.watchPositionStream(distanceFilterMeters: 10).listen(
      (pos) async {
        if (!ref.mounted) return;
        final latLng = LatLng(pos.latitude, pos.longitude);
        final isPoor = pos.accuracy > MapConfig.poorAccuracyThresholdMeters;
        var locName = LocationFormatter.formatLocationName(
          state.locationName,
          fallback: 'Current Location',
        );

        // Throttle reverse geocoding during live travel to once every 30s.
        final now = DateTime.now();
        if (_lastReverseGeocodeAt == null ||
            now.difference(_lastReverseGeocodeAt!).inSeconds >= 30) {
          _lastReverseGeocodeAt = now;
          try {
            final rev =
                await geocoder.reverseGeocode(pos.latitude, pos.longitude);
            if (!ref.mounted) return;
            final clean = LocationFormatter.formatLocationName(
              rev.displayName,
              fallback: '',
            );
            if (clean.isNotEmpty) {
              locName = clean;
            }
          } catch (_) {}
        }

        if (!ref.mounted) return;

        state = GpsSnapshot(
          status: isPoor ? LocationStatus.poorAccuracy : LocationStatus.ready,
          position: latLng,
          accuracyMeters: pos.accuracy,
          speedKmh: (pos.speed * 3.6).clamp(0.0, 250.0),
          headingDegrees:
              pos.heading.isFinite && pos.heading >= 0 && pos.speed >= 0.8
                  ? pos.heading
                  : state.headingDegrees,
          locationName: locName,
          timestamp: now,
          message: isPoor
              ? 'Weak GPS accuracy (±${pos.accuracy.round()} m)'
              : null,
        );
      },
      onError: (Object err) {
        state = state.copyWith(
          status: LocationStatus.error,
          message: 'Live GPS stream interrupted: $err',
        );
      },
    );
  }

  Future<void> stopLiveTracking() async {
    await _sub?.cancel();
    _sub = null;
  }

  Future<void> openLocationSettings() async {
    await ref.read(locationServiceProvider).openLocationSettings();
  }

  Future<void> openAppSettings() async {
    await ref.read(locationServiceProvider).openAppSettings();
  }
}

final gpsProvider = NotifierProvider<GpsNotifier, GpsSnapshot>(
  GpsNotifier.new,
);
