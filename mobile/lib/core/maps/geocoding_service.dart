import 'package:dio/dio.dart';
import 'package:geocoding/geocoding.dart' as device_geocoding;
import 'package:latlong2/latlong.dart';
import '../../features/destinations/data/destination_model.dart';
import '../../features/destinations/data/destination_repository.dart';
import '../network/api_client.dart';
import '../utils/location_formatter.dart';
import 'map_config.dart';

class PlaceSearchResult {
  const PlaceSearchResult({
    required this.id,
    required this.name,
    required this.displayName,
    required this.latitude,
    required this.longitude,
    this.destinationId,
    this.city = '',
    this.state = '',
    this.district = '',
    this.category = 'Place',
    this.source = 'curated_db',
    this.imageUrl = '',
  });

  final String id;
  final String? destinationId;
  final String name;
  final String displayName;
  final String city;
  final String state;
  final String district;
  final String category;
  final double latitude;
  final double longitude;
  final String source;
  final String imageUrl;

  LatLng get latLng => LatLng(latitude, longitude);

  Destination toDestination() {
    return Destination(
      id: destinationId ?? id,
      name: name,
      city: city.isNotEmpty ? city : name,
      stateName: state.isNotEmpty ? state : 'India',
      district: district,
      address: displayName,
      category: category,
      description: 'Selected location: $displayName',
      imageUrl: '',
      latitude: latitude,
      longitude: longitude,
      isIndoor: false,
      openingHours: 'Hours vary',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 60,
      weather: Destination.fromApiJson({
        'id': destinationId ?? id,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
      }).weather,
    );
  }
}

class ReverseGeocodeResult {
  const ReverseGeocodeResult({
    required this.displayName,
    required this.city,
    required this.state,
    required this.district,
    required this.latitude,
    required this.longitude,
  });

  final String displayName;
  final String city;
  final String state;
  final String district;
  final double latitude;
  final double longitude;
}

/// Configurable geocoding service.
/// Policy rule: Live autocomplete NEVER queries the public Nominatim server.
/// Autocomplete uses the curated destination database; explicit submit / reverse
/// geocoding uses the backend proxy or configured geocoding provider with caching.
abstract class GeocodingService {
  Future<List<PlaceSearchResult>> autocompleteFromDatabase(String query);
  Future<List<PlaceSearchResult>> searchPlaceOnSubmit(String query);
  Future<ReverseGeocodeResult> reverseGeocode(double lat, double lng);
}

class ConfigurableGeocodingService implements GeocodingService {
  ConfigurableGeocodingService(
    this._destinationRepo, {
    Dio? directDio,
  }) : _directDio = directDio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 7),
                receiveTimeout: const Duration(seconds: 10),
                headers: const {'User-Agent': MapConfig.userAgent},
              ),
            );

  final DestinationRepository _destinationRepo;
  final Dio _directDio;
  final Map<String, List<PlaceSearchResult>> _searchCache = {};
  final Map<String, ReverseGeocodeResult> _reverseCache = {};

  @override
  Future<List<PlaceSearchResult>> autocompleteFromDatabase(String query) async {
    final trimmed = query.trim();
    // Always fetch dynamically from the backend approved destinations API
    // (with automatic offline fallback inside fetchDestinations) and never truncate.
    final destinations = await _destinationRepo.fetchDestinations(query: trimmed);
    return destinations.map(_fromDestination).toList();
  }

  @override
  Future<List<PlaceSearchResult>> searchPlaceOnSubmit(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return [];

    final cacheKey = trimmed.toLowerCase();
    final cached = _searchCache[cacheKey];
    if (cached != null) return cached;

    final results = await autocompleteFromDatabase(trimmed);

    try {
      final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
        '/maps/geocode',
        queryParameters: {'q': trimmed, 'limit': 50},
      );
      final items = (res.data?['data']?['items'] as List<dynamic>?) ?? const [];
      for (final raw in items) {
        final m = raw as Map<String, dynamic>;
        final destId = m['destinationId']?.toString();
        if (destId == null) continue;
        final parsed = PlaceSearchResult(
          id: m['id']?.toString() ?? '',
          destinationId: destId,
          name: m['name']?.toString() ?? '',
          displayName: m['displayName']?.toString() ?? '',
          city: m['city']?.toString() ?? '',
          state: m['state']?.toString() ?? '',
          district: m['district']?.toString() ?? '',
          category: m['category']?.toString() ?? 'Place',
          latitude: (m['latitude'] as num).toDouble(),
          longitude: (m['longitude'] as num).toDouble(),
          source: m['source']?.toString() ?? 'mysql_curated',
        );
        if (!results.any((r) => r.name.toLowerCase() == parsed.name.toLowerCase())) {
          results.add(parsed);
        }
      }
      _searchCache[cacheKey] = results;
      return results;
    } catch (_) {}

    _searchCache[cacheKey] = results;
    return results;
  }

  @override
  Future<ReverseGeocodeResult> reverseGeocode(double lat, double lng) async {
    final cacheKey = '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';
    final cached = _reverseCache[cacheKey];
    if (cached != null) return cached;

    // 1. Try native platform geocoder first (free on Android/iOS).
    try {
      final geocoder = device_geocoding.Geocoding();
      final placemarks = await geocoder.placemarkFromCoordinates(lat, lng);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final city = LocationFormatter.formatLocationName(
          (p.locality ?? '').isNotEmpty
              ? p.locality!
              : (p.subAdministrativeArea ?? ''),
          fallback: '',
        );
        final state = LocationFormatter.formatLocationName(
          p.administrativeArea ?? '',
          fallback: '',
        );
        final district = LocationFormatter.formatLocationName(
          p.subAdministrativeArea ?? '',
          fallback: '',
        );
        final display = LocationFormatter.buildReadablePlacemark(
          name: p.name,
          subLocality: p.subLocality,
          thoroughfare: p.thoroughfare,
          locality: p.locality,
          subAdministrativeArea: p.subAdministrativeArea,
          administrativeArea: p.administrativeArea,
          fallback: '',
        );
        if (display.isNotEmpty) {
          final res = ReverseGeocodeResult(
            displayName: display,
            city: city,
            state: state,
            district: district,
            latitude: lat,
            longitude: lng,
          );
          _reverseCache[cacheKey] = res;
          return res;
        }
      }
    } catch (_) {}

    // 2. Try backend /maps/reverse.
    try {
      final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
        '/maps/reverse',
        queryParameters: {'lat': lat, 'lng': lng},
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (data != null) {
        final city = LocationFormatter.formatLocationName(
          data['city']?.toString(),
          fallback: '',
        );
        final state = LocationFormatter.formatLocationName(
          data['state']?.toString(),
          fallback: '',
        );
        final district = LocationFormatter.formatLocationName(
          data['district']?.toString(),
          fallback: '',
        );
        final cleanDisplay = LocationFormatter.formatLocationName(
          data['displayName']?.toString(),
          fallback: [city, state].where((e) => e.isNotEmpty).join(', '),
        );
        final parsed = ReverseGeocodeResult(
          displayName: cleanDisplay.isNotEmpty ? cleanDisplay : 'Current Location',
          city: city,
          state: state,
          district: district,
          latitude: lat,
          longitude: lng,
        );
        _reverseCache[cacheKey] = parsed;
        return parsed;
      }
    } catch (_) {}

    // 3. Direct Nominatim fallback.
    try {
      final res = await _directDio.get<Map<String, dynamic>>(
        '${MapConfig.nominatimBaseUrl}/reverse',
        queryParameters: {
          'lat': lat,
          'lon': lng,
          'format': 'jsonv2',
          'addressdetails': 1,
        },
      );
      final addr = (res.data?['address'] as Map<String, dynamic>?) ?? const {};
      final area = LocationFormatter.formatLocationName(
        addr['neighbourhood']?.toString() ??
            addr['suburb']?.toString() ??
            addr['road']?.toString(),
        fallback: '',
      );
      final city = LocationFormatter.formatLocationName(
        addr['city']?.toString() ??
            addr['town']?.toString() ??
            addr['village']?.toString() ??
            '',
        fallback: '',
      );
      final state = LocationFormatter.formatLocationName(
        addr['state']?.toString() ?? '',
        fallback: '',
      );
      final structured = [
        if (area.isNotEmpty && area.toLowerCase() != city.toLowerCase()) area,
        if (city.isNotEmpty) city,
        if (state.isNotEmpty) state,
      ].join(', ');
      final display = structured.isNotEmpty
          ? structured
          : LocationFormatter.formatLocationName(
              res.data?['display_name']?.toString(),
              fallback: 'Current Location',
            );
      final parsed = ReverseGeocodeResult(
        displayName: display,
        city: city,
        state: state,
        district: LocationFormatter.formatLocationName(
          addr['state_district']?.toString() ?? '',
          fallback: '',
        ),
        latitude: lat,
        longitude: lng,
      );
      _reverseCache[cacheKey] = parsed;
      return parsed;
    } catch (_) {}

    return ReverseGeocodeResult(
      displayName: 'Current Location',
      city: '',
      state: '',
      district: '',
      latitude: lat,
      longitude: lng,
    );
  }

  PlaceSearchResult _fromDestination(Destination d) {
    return PlaceSearchResult(
      id: d.id,
      destinationId: d.id,
      name: d.name,
      displayName: '${d.name}, ${d.city}, ${d.stateName}',
      city: d.city,
      state: d.stateName,
      district: d.district,
      category: d.category,
      latitude: d.latitude,
      longitude: d.longitude,
      source: 'curated_db',
      imageUrl: d.imageUrl,
    );
  }
}
