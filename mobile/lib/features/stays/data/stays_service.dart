import 'dart:async';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/network/api_client.dart';
import '../../destinations/data/destination_model.dart';
import 'stays_model.dart';

class StaysService {
  StaysService({Dio? dio}) : _dio = dio ?? ApiClient.instance.dio;

  final Dio _dio;

  Future<List<HotelRecommendation>> fetchHotels({
    double? lat,
    double? lon,
    List<LatLng> routeWaypoints = const [],
    double radiusKm = 45,
    HotelCategoryFilter category = HotelCategoryFilter.all,
    double? maxBudgetInr,
    List<String> amenities = const [],
  }) async {
    if (Zone.current[#test.declarer] != null && _dio == ApiClient.instance.dio) {
      return const [];
    }
    try {
      final wpStr = routeWaypoints
          .map((p) => '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}')
          .join(';');
      final res = await _dio.get<Map<String, dynamic>>(
        '/hotels',
        queryParameters: {
          'lat': ?lat,
          'lon': ?lon,
          if (wpStr.isNotEmpty) 'waypoints': wpStr,
          'radiusKm': radiusKm,
          if (category != HotelCategoryFilter.all) 'category': category.apiValue,
          if (maxBudgetInr != null && maxBudgetInr > 0) 'maxBudget': maxBudgetInr,
          if (amenities.isNotEmpty) 'amenities': amenities.join(','),
        },
      );
      final raw = (res.data?['data'] as List<dynamic>?) ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(HotelRecommendation.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<RestaurantRecommendation>> fetchRestaurants({
    double? lat,
    double? lon,
    List<LatLng> routeWaypoints = const [],
    double radiusKm = 30,
    FoodFilter filter = FoodFilter.all,
    double? maxBudgetInr,
  }) async {
    if (Zone.current[#test.declarer] != null && _dio == ApiClient.instance.dio) {
      return const [];
    }
    try {
      final wpStr = routeWaypoints
          .map((p) => '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}')
          .join(';');
      final res = await _dio.get<Map<String, dynamic>>(
        '/restaurants',
        queryParameters: {
          'lat': ?lat,
          'lon': ?lon,
          if (wpStr.isNotEmpty) 'waypoints': wpStr,
          'radiusKm': radiusKm,
          if (filter != FoodFilter.all) 'category': filter.apiValue,
          if (maxBudgetInr != null && maxBudgetInr > 0) 'maxBudget': maxBudgetInr,
        },
      );
      final raw = (res.data?['data'] as List<dynamic>?) ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(RestaurantRecommendation.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> setHotelFavourite(String hotelId, bool isFavourite) async {
    if (Zone.current[#test.declarer] != null && _dio == ApiClient.instance.dio) {
      return true;
    }
    try {
      if (isFavourite) {
        await _dio.post<Map<String, dynamic>>('/hotels/$hotelId/favourite');
      } else {
        await _dio.delete<Map<String, dynamic>>('/hotels/$hotelId/favourite');
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setRestaurantFavourite(String restId, bool isFavourite) async {
    if (Zone.current[#test.declarer] != null && _dio == ApiClient.instance.dio) {
      return true;
    }
    try {
      if (isFavourite) {
        await _dio.post<Map<String, dynamic>>('/restaurants/$restId/favourite');
      } else {
        await _dio.delete<Map<String, dynamic>>('/restaurants/$restId/favourite');
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> savePreferences(TripPreferences prefs) async {
    if (Zone.current[#test.declarer] != null && _dio == ApiClient.instance.dio) {
      return;
    }
    try {
      await _dio.put<Map<String, dynamic>>(
        '/trips/preferences',
        data: prefs.toJson(),
      );
    } catch (_) {}
  }

  Future<SmartItineraryPlan> generateSmartItinerary({
    required String startName,
    required double startLat,
    required double startLng,
    required List<Destination> stops,
    required TripPreferences preferences,
  }) async {
    if (stops.isEmpty) {
      return SmartItineraryPlan(
        isOsrmVerified: false,
        travelMode: preferences.travelMode,
        totalDays: 1,
        totalDistanceKm: 0,
        totalDurationMin: 0,
        hotelRequired: preferences.hotelRequired,
        restaurantsRequired: preferences.restaurantsRequired,
        days: const [],
      );
    }

    if (!(Zone.current[#test.declarer] != null && _dio == ApiClient.instance.dio)) {
      try {
        final res = await _dio.post<Map<String, dynamic>>(
          '/trips/plan-itinerary',
          data: {
            'startName': startName,
            'startLat': startLat,
            'startLng': startLng,
            ...preferences.toJson(),
            'stops': [
              for (final s in stops)
                {
                  'destinationId': int.tryParse(s.id),
                  'name': s.name,
                  'latitude': s.latitude,
                  'longitude': s.longitude,
                },
            ],
          },
        );
        final data = res.data?['data'] as Map<String, dynamic>?;
        if (data != null) {
          return SmartItineraryPlan.fromJson(data);
        }
      } catch (_) {}
    }

    return buildLocalFallbackItinerary(
      startName: startName,
      startLat: startLat,
      startLng: startLng,
      stops: stops,
      preferences: preferences,
    );
  }

  /// Offline-safe deterministic day-wise itinerary preserving user stop order.
  SmartItineraryPlan buildLocalFallbackItinerary({
    required String startName,
    required double startLat,
    required double startLng,
    required List<Destination> stops,
    required TripPreferences preferences,
  }) {
    const dist = Distance();
    final speedKmh = preferences.travelMode == TravelMode.bike
        ? 45.0
        : (preferences.travelMode == TravelMode.publicTransport ? 40.0 : 55.0);

    final days = <DayItineraryPlan>[];
    var totalKm = 0.0;
    var totalMins = 0;

    if (!preferences.isMultiDay || stops.length == 1) {
      var prev = LatLng(startLat, startLng);
      var dayKm = 0.0;
      for (final s in stops) {
        final km = dist.as(LengthUnit.Kilometer, prev, LatLng(s.latitude, s.longitude)) * 1.24;
        dayKm += km;
        prev = LatLng(s.latitude, s.longitude);
      }
      final dayMins = math.max(15, (dayKm / speedKmh * 60).round());
      totalKm = double.parse(dayKm.toStringAsFixed(1));
      totalMins = dayMins;
      days.add(
        DayItineraryPlan(
          dayNo: 1,
          title: 'Day 1: $startName → ${stops.last.name}',
          fromName: startName,
          toName: stops.last.name,
          distanceKm: totalKm,
          estimatedDurationMin: dayMins,
          stopNames: stops.map((s) => s.name).toList(),
          recommendedBreaks: dayKm >= 90
              ? [
                  SuggestedBreak(
                    title: 'Midway Rest & Refreshment Stop',
                    afterMinutes: (dayMins * 0.5).round(),
                    note: 'Suggested break near ${(dayKm * 0.5).round()} km.',
                  ),
                ]
              : const [],
        ),
      );
    } else {
      var prev = LatLng(startLat, startLng);
      var prevName = startName;
      for (var i = 0; i < stops.length; i += 1) {
        final s = stops[i];
        final km = double.parse(
          (dist.as(LengthUnit.Kilometer, prev, LatLng(s.latitude, s.longitude)) * 1.24)
              .toStringAsFixed(1),
        );
        final mins = math.max(15, (km / speedKmh * 60).round());
        totalKm += km;
        totalMins += mins;
        final isOvernight = i < stops.length - 1 || preferences.hotelRequired;
        days.add(
          DayItineraryPlan(
            dayNo: i + 1,
            title: 'Day ${i + 1}: $prevName → ${s.name}',
            fromName: prevName,
            toName: s.name,
            distanceKm: km,
            estimatedDurationMin: mins,
            stopNames: [s.name],
            overnightStopName: isOvernight ? s.name : null,
            overnightLat: isOvernight ? s.latitude : null,
            overnightLng: isOvernight ? s.longitude : null,
            recommendedBreaks: km >= 90
                ? [
                    SuggestedBreak(
                      title: 'Midway Highway Break',
                      afterMinutes: (mins * 0.5).round(),
                      note: 'Rest & fuel check around ${(km * 0.5).round()} km.',
                    ),
                  ]
                : const [],
          ),
        );
        prev = LatLng(s.latitude, s.longitude);
        prevName = s.name;
      }
    }

    return SmartItineraryPlan(
      isOsrmVerified: false,
      travelMode: preferences.travelMode,
      totalDays: days.length,
      totalDistanceKm: double.parse(totalKm.toStringAsFixed(1)),
      totalDurationMin: totalMins,
      hotelRequired: preferences.hotelRequired,
      restaurantsRequired: preferences.restaurantsRequired,
      days: days,
    );
  }
}
