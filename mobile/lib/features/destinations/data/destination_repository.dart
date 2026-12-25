import 'dart:math' as math;
import '../../../core/network/api_client.dart';
import 'destination_model.dart';
import 'gujarat_sample_data.dart';

/// Repository connecting WAYVO to `/api/destinations` and `/api/weather`
/// with graceful fallback to curated local records when offline or in tests.
abstract class DestinationRepository {
  List<Destination> getAll();
  Destination? getById(String id);
  List<Destination> getIndoorAlternatives(Destination riskyStop, {double maxKm = 10});

  Future<List<Destination>> fetchDestinations({
    String? query,
    String? state,
    String? category,
  });
  Future<List<IndianState>> fetchStates();
  Future<Destination?> fetchDestinationDetail(String id);
}

class SampleDestinationRepository implements DestinationRepository {
  final Map<String, Destination> _cache = {
    for (final d in GujaratSampleData.destinations) d.id: d,
  };

  @override
  List<Destination> getAll() => _cache.values.toList();

  @override
  Destination? getById(String id) => _cache[id];

  @override
  Future<List<IndianState>> fetchStates() async {
    try {
      final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
        '/destinations/states',
      );
      final raw = (res.data?['data']?['states'] as List<dynamic>?) ?? const [];
      if (raw.isNotEmpty) {
        final withDests = raw
            .map((e) => IndianState.fromJson(e as Map<String, dynamic>))
            .where((s) => s.destinationCount > 0)
            .toList();
        if (withDests.isNotEmpty) return withDests;
      }
    } catch (_) {}

    return [
      for (var i = 0; i < GujaratSampleData.allIndianStates.length - 1; i++)
        IndianState(
          id: i + 1,
          name: GujaratSampleData.allIndianStates[i + 1],
          code: 'IN',
          type: i >= 28 ? 'ut' : 'state',
          region: 'India',
        ),
    ];
  }

  @override
  Future<List<Destination>> fetchDestinations({
    String? query,
    String? state,
    String? category,
  }) async {
    try {
      final collected = <Destination>[];
      var page = 1;
      var totalPages = 1;
      while (page <= totalPages) {
        final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
          '/destinations',
          queryParameters: {
            if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
            if (state != null && state != 'All States' && state.isNotEmpty)
              'state': state,
            if (category != null && category != 'All' && category.isNotEmpty)
              'category': category,
            'page': page,
            'limit': 100,
          },
        );
        final data = res.data?['data'] as Map<String, dynamic>?;
        final items = (data?['items'] as List<dynamic>?) ?? const [];
        final parsed = items
            .map((e) => Destination.fromApiJson(e as Map<String, dynamic>))
            .where((d) => d.id.isNotEmpty)
            .toList();
        collected.addAll(parsed);
        final pagination = data?['pagination'] as Map<String, dynamic>?;
        totalPages = (pagination?['totalPages'] as num?)?.toInt() ?? 1;
        if (items.isEmpty) break;
        page += 1;
      }

      for (final d in collected) {
        _cache[d.id] = d;
      }
      final hasFilter = (query != null && query.trim().isNotEmpty) ||
          (state != null && state != 'All States') ||
          (category != null && category != 'All');
      if (collected.isNotEmpty || hasFilter) {
        return collected;
      }
      return _cache.values.toList();
    } catch (_) {
      return GujaratSampleData.destinations.where((d) {
        final matchState = state == null ||
            state == 'All States' ||
            d.stateName.toLowerCase() == state.toLowerCase();
        final matchCat = category == null ||
            category == 'All' ||
            d.category.toLowerCase().contains(category.toLowerCase());
        final q = query?.trim().toLowerCase() ?? '';
        final matchQ = q.isEmpty ||
            d.name.toLowerCase().contains(q) ||
            d.city.toLowerCase().contains(q) ||
            d.stateName.toLowerCase().contains(q) ||
            d.district.toLowerCase().contains(q);
        return matchState && matchCat && matchQ;
      }).toList();
    }
  }

  @override
  Future<Destination?> fetchDestinationDetail(String id) async {
    try {
      final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
        '/destinations/$id',
      );
      final raw = res.data?['data']?['destination'] as Map<String, dynamic>?;
      if (raw != null) {
        final parsed = Destination.fromApiJson(raw);
        _cache[parsed.id] = parsed;
        return parsed;
      }
    } catch (_) {}
    return getById(id);
  }

  @override
  List<Destination> getIndoorAlternatives(Destination riskyStop, {double maxKm = 10}) {
    final indoor = _cache.values
        .where((d) => d.id != riskyStop.id && d.isIndoor && !d.isClosedToday)
        .map((d) => _WithDist(d, _distanceKm(riskyStop, d)))
        .where((item) => item.km <= maxKm)
        .toList()
      ..sort((a, b) => a.km.compareTo(b.km));

    if (indoor.isNotEmpty) {
      return indoor
          .map(
            (e) => Destination(
              id: e.dest.id,
              name: e.dest.name,
              city: e.dest.city,
              stateName: e.dest.stateName,
              district: e.dest.district,
              address: e.dest.address,
              category: e.dest.category,
              description: e.dest.description,
              imageUrl: e.dest.imageUrl,
              latitude: e.dest.latitude,
              longitude: e.dest.longitude,
              isIndoor: e.dest.isIndoor,
              openingHours: e.dest.openingHours,
              isClosedToday: e.dest.isClosedToday,
              adultPriceInr: e.dest.adultPriceInr,
              childPriceInr: e.dest.childPriceInr,
              visitMinutes: e.dest.visitMinutes,
              rating: e.dest.rating,
              weather: e.dest.weather,
              isPopular: e.dest.isPopular,
              isFeatured: e.dest.isFeatured,
              nearbyDestinationIds: e.dest.nearbyDestinationIds,
              distanceHintKm: double.parse(e.km.toStringAsFixed(1)),
              photoUrls: e.dest.photoUrls,
              photos: e.dest.photos,
              history: e.dest.history,
            ),
          )
          .toList();
    }

    return _cache.values.where((d) => d.isIndoor).take(3).toList();
  }

  static double _distanceKm(Destination a, Destination b) {
    const r = 6371.0;
    final dLat = _degToRad(b.latitude - a.latitude);
    final dLon = _degToRad(b.longitude - a.longitude);
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) * math.cos(lat2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(h));
  }

  static double _degToRad(double deg) => deg * math.pi / 180.0;
}

class _WithDist {
  const _WithDist(this.dest, this.km);
  final Destination dest;
  final double km;
}
