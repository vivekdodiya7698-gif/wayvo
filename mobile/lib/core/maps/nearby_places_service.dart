import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';
import '../../features/destinations/data/destination_model.dart';
import '../../features/destinations/data/destination_repository.dart';
import '../network/api_client.dart';
import 'map_config.dart';

enum NearbyCategory {
  all('all', 'All'),
  touristAttractions('tourist_attractions', 'Tourist attractions'),
  restaurants('restaurants', 'Restaurants'),
  hotels('hotels', 'Hotels'),
  petrolPumps('petrol_pumps', 'Petrol pumps'),
  hospitals('hospitals', 'Hospitals'),
  policeStations('police_stations', 'Police stations'),
  parking('parking', 'Parking'),
  religiousPlaces('religious_places', 'Religious places'),
  historicalPlaces('historical_places', 'Historical places'),
  natureAttractions('nature_attractions', 'Nature attractions');

  const NearbyCategory(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

class NearbyPlace {
  const NearbyPlace({
    required this.id,
    required this.name,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.distanceKm,
    this.destinationId,
    this.address = '',
    this.openingHours,
    this.photoUrl,
    this.rating,
    this.reviewsNote = 'Ratings & reviews unavailable (OSM data)',
    this.source = 'osm_overpass',
  });

  final String id;
  final String? destinationId;
  final String name;
  final String category;
  final String address;
  final double latitude;
  final double longitude;
  final double distanceKm;
  final String? openingHours;
  final String? photoUrl;
  final double? rating;
  final String reviewsNote;
  final String source;

  LatLng get latLng => LatLng(latitude, longitude);

  Destination toDestination() {
    return Destination(
      id: destinationId ?? id,
      name: name,
      city: address.isNotEmpty ? address.split(',').first.trim() : category,
      stateName: 'India',
      address: address.isNotEmpty ? address : 'Location unavailable',
      category: category,
      description: '$category ($reviewsNote)',
      imageUrl: photoUrl ?? '',
      latitude: latitude,
      longitude: longitude,
      isIndoor: category.toLowerCase().contains('museum') ||
          category.toLowerCase().contains('restaurant') ||
          category.toLowerCase().contains('hotel'),
      openingHours: openingHours ?? 'Opening hours unavailable',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 45,
      rating: rating,
      weather: Destination.fromApiJson({
        'id': destinationId ?? id,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
      }).weather,
    );
  }
}

/// Configurable nearby POI & restaurant-along-route service using curated MySQL
/// destinations + OSM Overpass API with caching, deduplication, and honest
/// handling when ratings/reviews/hours are not present in OSM data.
abstract class NearbyPlacesService {
  Future<List<NearbyPlace>> fetchNearbyPlaces({
    required double lat,
    required double lng,
    double radiusKm = 10,
    NearbyCategory category = NearbyCategory.all,
  });

  Future<List<NearbyPlace>> fetchRestaurantsAlongRoute(
    List<LatLng> routePoints, {
    double bufferKm = 5,
  });
}

class OsmNearbyPlacesService implements NearbyPlacesService {
  OsmNearbyPlacesService(
    this._destinationRepo, {
    Dio? directDio,
  }) : _directDio = directDio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 14),
                headers: const {'User-Agent': MapConfig.userAgent},
              ),
            );

  final DestinationRepository _destinationRepo;
  final Dio _directDio;
  final Distance _distance = const Distance();

  final Map<String, _CacheEntry<List<NearbyPlace>>> _nearbyCache = {};
  final Map<String, _CacheEntry<List<NearbyPlace>>> _routeRestCache = {};

  static const _ttl = Duration(minutes: 15);

  @override
  Future<List<NearbyPlace>> fetchNearbyPlaces({
    required double lat,
    required double lng,
    double radiusKm = 10,
    NearbyCategory category = NearbyCategory.all,
  }) async {
    final key = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}:${radiusKm.round()}:${category.apiValue}';
    final cached = _nearbyCache[key];
    if (cached != null && !cached.isExpired) {
      return cached.value;
    }

    final results = <NearbyPlace>[];

    // 1. Try backend /api/maps/nearby (merges MySQL + Overpass with server cache).
    try {
      final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
        '/maps/nearby',
        queryParameters: {
          'lat': lat,
          'lng': lng,
          'radiusKm': radiusKm,
          'category': category.apiValue,
          'limit': 30,
        },
      );
      final items = (res.data?['data']?['items'] as List<dynamic>?) ?? const [];
      if (items.isNotEmpty) {
        final parsed = items.map((e) => _parseApiPlace(e as Map<String, dynamic>)).toList();
        _nearbyCache[key] = _CacheEntry(parsed, DateTime.now().add(_ttl));
        return parsed;
      }
    } catch (_) {}

    // 2. Include matching curated local destinations within radius.
    for (final d in _destinationRepo.getAll()) {
      final km = _distance.as(LengthUnit.Kilometer, LatLng(lat, lng), LatLng(d.latitude, d.longitude));
      if (km <= radiusKm && _matchesCategory(d.category, category)) {
        results.add(
          NearbyPlace(
            id: 'curated_${d.id}',
            destinationId: d.id,
            name: d.name,
            category: d.category,
            address: d.address.isNotEmpty ? d.address : d.locationLabel,
            latitude: d.latitude,
            longitude: d.longitude,
            distanceKm: double.parse(km.toStringAsFixed(2)),
            openingHours: d.openingHours,
            photoUrl: d.imageUrl,
            rating: null,
            reviewsNote: 'Ratings & reviews unavailable (OSM comparison)',
            source: 'curated_local',
          ),
        );
      }
    }

    // 3. Direct Overpass fallback for POIs.
    try {
      final overpassItems = await _queryOverpassNearby(
        lat: lat,
        lng: lng,
        radiusMeters: (radiusKm * 1000).round(),
        category: category,
      );
      results.addAll(overpassItems);
    } catch (_) {}

    final deduped = _deduplicate(results)..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    _nearbyCache[key] = _CacheEntry(deduped, DateTime.now().add(_ttl));
    return deduped;
  }

  @override
  Future<List<NearbyPlace>> fetchRestaurantsAlongRoute(
    List<LatLng> routePoints, {
    double bufferKm = 5,
  }) async {
    if (routePoints.isEmpty) return [];

    // Sample up to 4 points along the route to avoid excessive Overpass queries.
    final sampled = _sampleRoutePoints(routePoints, maxSamples: 4);
    final key = '${sampled.map((p) => '${p.latitude.toStringAsFixed(2)},${p.longitude.toStringAsFixed(2)}').join('|')}:${bufferKm.round()}';
    final cached = _routeRestCache[key];
    if (cached != null && !cached.isExpired) {
      return cached.value;
    }

    // 1. Try backend /api/maps/restaurants-along-route.
    try {
      final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
        '/maps/restaurants-along-route',
        data: {
          'points': sampled
              .map((p) => {'lat': p.latitude, 'lng': p.longitude})
              .toList(),
          'bufferKm': bufferKm,
          'limit': 30,
        },
      );
      final items = (res.data?['data']?['items'] as List<dynamic>?) ?? const [];
      if (items.isNotEmpty) {
        final parsed = items
            .map((e) => _parseApiPlace(e as Map<String, dynamic>, isRoute: true))
            .toList();
        _routeRestCache[key] = _CacheEntry(parsed, DateTime.now().add(_ttl));
        return parsed;
      }
    } catch (_) {}

    // 2. Direct Overpass query around sampled route coordinates.
    final collected = <NearbyPlace>[];
    for (final pt in sampled) {
      try {
        final items = await _queryOverpassNearby(
          lat: pt.latitude,
          lng: pt.longitude,
          radiusMeters: (bufferKm * 1000).round(),
          category: NearbyCategory.restaurants,
        );
        collected.addAll(items);
      } catch (_) {}
    }

    final deduped = _deduplicate(collected).map((place) {
      var minDist = double.infinity;
      for (final pt in routePoints) {
        final d = _distance.as(LengthUnit.Kilometer, pt, place.latLng);
        if (d < minDist) minDist = d;
      }
      return NearbyPlace(
        id: place.id,
        destinationId: place.destinationId,
        name: place.name,
        category: place.category,
        address: place.address,
        latitude: place.latitude,
        longitude: place.longitude,
        distanceKm: double.parse(minDist.toStringAsFixed(2)),
        openingHours: place.openingHours,
        photoUrl: place.photoUrl,
        rating: null,
        reviewsNote: 'Ratings & reviews unavailable (OSM data)',
        source: place.source,
      );
    }).toList()
      ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));

    final limited = deduped.take(30).toList();
    _routeRestCache[key] = _CacheEntry(limited, DateTime.now().add(_ttl));
    return limited;
  }

  Future<List<NearbyPlace>> _queryOverpassNearby({
    required double lat,
    required double lng,
    required int radiusMeters,
    required NearbyCategory category,
  }) async {
    final filters = _overpassFilters(category)
        .map((f) => '$f(around:$radiusMeters,$lat,$lng);')
        .join('\n');
    final query = '[out:json][timeout:12];\n(\n$filters\n);\nout center 35;';

    final res = await _directDio.post<Map<String, dynamic>>(
      MapConfig.overpassBaseUrl,
      data: 'data=${Uri.encodeQueryComponent(query)}',
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );

    final elements = (res.data?['elements'] as List<dynamic>?) ?? const [];
    final out = <NearbyPlace>[];
    for (final raw in elements) {
      final el = raw as Map<String, dynamic>;
      final tags = (el['tags'] as Map<String, dynamic>?) ?? const {};
      final name = tags['name']?.toString() ?? tags['name:en']?.toString();
      final center = el['center'] as Map<String, dynamic>?;
      final pLat = (el['lat'] as num?)?.toDouble() ?? (center?['lat'] as num?)?.toDouble();
      final pLng = (el['lon'] as num?)?.toDouble() ?? (center?['lon'] as num?)?.toDouble();
      if (name == null || name.trim().isEmpty || pLat == null || pLng == null) {
        continue;
      }
      final distKm = _distance.as(LengthUnit.Kilometer, LatLng(lat, lng), LatLng(pLat, pLng));
      out.add(
        NearbyPlace(
          id: 'osm_${el['type']}_${el['id']}',
          name: name,
          category: _normalizeCategory(tags),
          address: _formatAddress(tags),
          latitude: pLat,
          longitude: pLng,
          distanceKm: double.parse(distKm.toStringAsFixed(2)),
          openingHours: tags['opening_hours']?.toString(),
          rating: null,
          reviewsNote: 'Ratings & reviews unavailable (OSM data)',
          source: 'osm_overpass',
        ),
      );
    }
    return out;
  }

  List<String> _overpassFilters(NearbyCategory category) {
    return switch (category) {
      NearbyCategory.touristAttractions => [
          'nwr["tourism"~"attraction|viewpoint|museum|monument|theme_park|zoo|gallery"]',
        ],
      NearbyCategory.restaurants => [
          'nwr["amenity"~"restaurant|cafe|fast_food|food_court"]',
        ],
      NearbyCategory.hotels => [
          'nwr["tourism"~"hotel|guest_house|resort|hostel|motel"]',
        ],
      NearbyCategory.petrolPumps => ['nwr["amenity"="fuel"]'],
      NearbyCategory.hospitals => ['nwr["amenity"~"hospital|clinic"]'],
      NearbyCategory.policeStations => ['nwr["amenity"="police"]'],
      NearbyCategory.parking => ['nwr["amenity"="parking"]'],
      NearbyCategory.religiousPlaces => ['nwr["amenity"="place_of_worship"]'],
      NearbyCategory.historicalPlaces => ['nwr["historic"]'],
      NearbyCategory.natureAttractions => [
          'nwr["natural"~"peak|waterfall|beach|wood"]',
          'nwr["leisure"~"park|nature_reserve"]',
        ],
      NearbyCategory.all => [
          'nwr["tourism"~"attraction|viewpoint|museum|hotel"]',
          'nwr["amenity"~"restaurant|fuel|hospital|police|parking|place_of_worship"]',
          'nwr["historic"]',
        ],
    };
  }

  NearbyPlace _parseApiPlace(Map<String, dynamic> m, {bool isRoute = false}) {
    final dist = isRoute
        ? (m['distanceFromRouteKm'] as num?)?.toDouble()
        : (m['distanceKm'] as num?)?.toDouble();
    return NearbyPlace(
      id: m['id']?.toString() ?? '',
      destinationId: m['destinationId']?.toString(),
      name: m['name']?.toString() ?? '',
      category: m['category']?.toString() ?? 'Place',
      address: m['address']?.toString() ?? '',
      latitude: (m['latitude'] as num).toDouble(),
      longitude: (m['longitude'] as num).toDouble(),
      distanceKm: dist ?? 0.0,
      openingHours: m['openingHours']?.toString(),
      photoUrl: m['photoUrl']?.toString(),
      rating: null,
      reviewsNote: m['reviewsNote']?.toString() ?? 'Ratings & reviews unavailable (OSM data)',
      source: m['source']?.toString() ?? 'osm_overpass',
    );
  }

  List<NearbyPlace> _deduplicate(List<NearbyPlace> items) {
    final unique = <NearbyPlace>[];
    for (final item in items) {
      final exists = unique.any(
        (u) =>
            u.name.toLowerCase() == item.name.toLowerCase() &&
            _distance.as(LengthUnit.Meter, u.latLng, item.latLng) < 150,
      );
      if (!exists) unique.add(item);
    }
    return unique;
  }

  List<LatLng> _sampleRoutePoints(List<LatLng> points, {int maxSamples = 4}) {
    if (points.length <= maxSamples) return points;
    final out = <LatLng>[];
    for (var i = 0; i < maxSamples; i++) {
      final idx = (i * (points.length - 1) / (maxSamples - 1)).round();
      out.add(points[idx]);
    }
    return out;
  }

  bool _matchesCategory(String destCategory, NearbyCategory filter) {
    if (filter == NearbyCategory.all) return true;
    final lower = destCategory.toLowerCase();
    return switch (filter) {
      NearbyCategory.touristAttractions => true,
      NearbyCategory.religiousPlaces => lower.contains('religious'),
      NearbyCategory.historicalPlaces => lower.contains('historical') || lower.contains('fort'),
      NearbyCategory.natureAttractions =>
        lower.contains('nature') || lower.contains('hill') || lower.contains('beach') || lower.contains('waterfall') || lower.contains('lake') || lower.contains('wildlife'),
      _ => false,
    };
  }

  static String _formatAddress(Map<String, dynamic> tags) {
    final parts = [
      tags['addr:housename']?.toString(),
      tags['addr:street']?.toString(),
      tags['addr:suburb']?.toString(),
      tags['addr:city']?.toString() ?? tags['addr:town']?.toString() ?? tags['addr:village']?.toString(),
      tags['addr:state']?.toString(),
    ].where((e) => e != null && e.trim().isNotEmpty).cast<String>().toList();
    return parts.join(', ');
  }

  static String _normalizeCategory(Map<String, dynamic> tags) {
    final amenity = tags['amenity']?.toString();
    final tourism = tags['tourism']?.toString();
    if (amenity == 'fuel') return 'Petrol pumps';
    if (amenity == 'hospital' || amenity == 'clinic') return 'Hospitals';
    if (amenity == 'police') return 'Police stations';
    if (amenity == 'parking') return 'Parking';
    if (amenity == 'place_of_worship') return 'Religious places';
    if (amenity == 'restaurant' || amenity == 'cafe' || amenity == 'fast_food') {
      final cuisine = tags['cuisine']?.toString();
      return cuisine != null && cuisine.isNotEmpty ? 'Restaurant ($cuisine)' : 'Restaurants';
    }
    if (tourism == 'hotel' || tourism == 'guest_house' || tourism == 'resort') return 'Hotels';
    if (tags['historic'] != null) return 'Historical places';
    if (tags['natural'] != null || tags['leisure'] == 'park' || tags['leisure'] == 'nature_reserve') {
      return 'Nature attractions';
    }
    return 'Tourist attractions';
  }
}

class _CacheEntry<T> {
  const _CacheEntry(this.value, this.expiresAt);
  final T value;
  final DateTime expiresAt;
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}
