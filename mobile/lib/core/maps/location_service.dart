import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../utils/location_formatter.dart';
import 'geocoding_service.dart';
import 'map_config.dart';

enum LocationStatus {
  initial,
  loading,
  ready,
  poorAccuracy,
  serviceDisabled,
  permissionDenied,
  permissionPermanentlyDenied,
  timeout,
  error,
}

class GpsSnapshot {
  const GpsSnapshot({
    required this.status,
    this.position,
    this.accuracyMeters,
    this.speedKmh = 0.0,
    this.headingDegrees,
    this.locationName = '',
    this.timestamp,
    this.message,
  });

  final LocationStatus status;
  final LatLng? position;
  final double? accuracyMeters;
  final double speedKmh;
  final double? headingDegrees;
  final String locationName;
  final DateTime? timestamp;
  final String? message;

  bool get hasCoordinates => position != null;
  bool get isPoorAccuracy =>
      accuracyMeters != null &&
      accuracyMeters! > MapConfig.poorAccuracyThresholdMeters;

  GpsSnapshot copyWith({
    LocationStatus? status,
    LatLng? position,
    double? accuracyMeters,
    double? speedKmh,
    double? headingDegrees,
    String? locationName,
    DateTime? timestamp,
    String? message,
    bool clearMessage = false,
  }) {
    return GpsSnapshot(
      status: status ?? this.status,
      position: position ?? this.position,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      speedKmh: speedKmh ?? this.speedKmh,
      headingDegrees: headingDegrees ?? this.headingDegrees,
      locationName: locationName ?? this.locationName,
      timestamp: timestamp ?? this.timestamp,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

/// Manages GPS permissions (precise location), service availability checks,
/// actual current coordinates via `Geolocator.getCurrentPosition()`, live stream,
/// reverse-geocoded location name, and timeout/error states.
class LocationService {
  LocationService(this._geocodingService);

  final GeocodingService _geocodingService;
  final Distance _distance = const Distance();

  Future<GpsSnapshot> fetchCurrentLocation({
    bool requestPermissionIfNeeded = true,
  }) async {
    try {
      // 1. Check whether device GPS / location services are enabled.
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const GpsSnapshot(
          status: LocationStatus.serviceDisabled,
          message:
              'GPS / Location Services are disabled. Enable GPS in device settings.',
        );
      }

      // 2. Check and request location permission.
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied &&
          requestPermissionIfNeeded) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const GpsSnapshot(
          status: LocationStatus.permissionDenied,
          message:
              'Location permission denied. Allow precise location to see your GPS position.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const GpsSnapshot(
          status: LocationStatus.permissionPermanentlyDenied,
          message:
              'Location permission permanently denied. Open app settings to grant permission.',
        );
      }

      // 3. Request precise location accuracy when possible and fetch actual GPS position.
      bool isApproximateOnly = false;
      try {
        final accuracyStatus = await Geolocator.getLocationAccuracy();
        isApproximateOnly =
            accuracyStatus == LocationAccuracyStatus.reduced;
      } catch (_) {}

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );

      final latLng = LatLng(pos.latitude, pos.longitude);
      final accuracy = pos.accuracy;
      final isPoor = accuracy > MapConfig.poorAccuracyThresholdMeters ||
          isApproximateOnly;

      var locationName = 'Current Location';
      try {
        final rev =
            await _geocodingService.reverseGeocode(pos.latitude, pos.longitude);
        locationName = LocationFormatter.formatLocationName(
          rev.displayName,
          fallback: 'Current Location',
        );
      } catch (_) {}

      return GpsSnapshot(
        status: isPoor ? LocationStatus.poorAccuracy : LocationStatus.ready,
        position: latLng,
        accuracyMeters: accuracy,
        speedKmh: (pos.speed * 3.6).clamp(0.0, 250.0),
        headingDegrees: pos.heading.isFinite && pos.heading >= 0 && pos.speed >= 0.8
            ? pos.heading
            : null,
        locationName: locationName,
        timestamp: DateTime.now(),
        message: isApproximateOnly
            ? 'Approximate location granted. Enable Precise location in settings for exact GPS.'
            : (isPoor
                ? 'Weak GPS accuracy (±${accuracy.round()} m).'
                : null),
      );
    } on TimeoutException {
      return const GpsSnapshot(
        status: LocationStatus.timeout,
        message:
            'GPS fix timed out. Ensure GPS signal is active and tap Retry.',
      );
    } on LocationServiceDisabledException {
      return const GpsSnapshot(
        status: LocationStatus.serviceDisabled,
        message: 'GPS / Location Services are disabled. Enable GPS to continue.',
      );
    } on PermissionDeniedException {
      return const GpsSnapshot(
        status: LocationStatus.permissionDenied,
        message: 'Location permission denied. Allow location access to continue.',
      );
    } catch (e) {
      return GpsSnapshot(
        status: LocationStatus.error,
        message: 'GPS location unavailable: $e',
      );
    }
  }

  Stream<Position> watchPositionStream({int distanceFilterMeters = 10}) {
    return Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: distanceFilterMeters,
      ),
    );
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  double distanceMetersBetween(LatLng a, LatLng b) {
    return _distance.as(LengthUnit.Meter, a, b);
  }

  double distanceKmBetween(LatLng a, LatLng b) {
    return _distance.as(LengthUnit.Kilometer, a, b);
  }
}
