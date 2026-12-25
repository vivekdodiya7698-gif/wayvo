import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/maps/location_service.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/core/maps/routing_service.dart';
import 'package:smart_tour_guide/features/destinations/data/destination_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/plan_tour_screen.dart';
import 'package:smart_tour_guide/features/stays/data/stays_model.dart';
import 'package:smart_tour_guide/features/stays/data/stays_service.dart';
import 'package:smart_tour_guide/features/stays/presentation/stays_provider.dart';
import 'package:smart_tour_guide/features/weather/data/weather_model.dart';

Dio _buildFakeStaysDio() {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (options.path == '/hotels') {
          return handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': [
                  {
                    'id': 1,
                    'name': 'Narmada Eco Stay',
                    'category': 'resort',
                    'address': 'Ekta Nagar, Kevadia',
                    'latitude': 21.84,
                    'longitude': 73.71,
                    'indicativePricePerNightInr': 3200,
                    'priceIsIndicative': true,
                    'liveAvailabilitySupported': false,
                    'bookingUrl': 'https://www.openstreetmap.org',
                    'providerRating': null,
                    'amenities': ['Wi-Fi', 'Parking'],
                    'distanceKm': 2.1,
                    'isFavourite': false,
                  },
                ],
              },
            ),
          );
        }
        if (options.path == '/restaurants') {
          return handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': [
                  {
                    'id': 6,
                    'name': 'Kathiyawadi Courtyard',
                    'address': 'SG Highway, Ahmedabad',
                    'latitude': 23.07,
                    'longitude': 72.52,
                    'foodType': 'pure_veg',
                    'cuisineTags': ['Gujarati', 'Pure Vegetarian'],
                    'avgPricePerPersonInr': 320,
                    'openingHours': '11:00 AM - 10:30 PM',
                    'providerRating': null,
                    'distanceKm': 1.4,
                    'isVegetarian': true,
                    'isBudgetFriendly': true,
                    'isFamilyFriendly': true,
                    'isFavourite': false,
                  },
                ],
              },
            ),
          );
        }
        return handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: {'success': true, 'data': {}},
          ),
        );
      },
    ),
  );
  return dio;
}

class _TestGps extends GpsNotifier {
  @override
  GpsSnapshot build() => GpsSnapshot(
        status: LocationStatus.ready,
        position: const LatLng(23.0225, 72.5714),
        accuracyMeters: 10,
        locationName: 'Ahmedabad',
        timestamp: DateTime(2026, 12, 20),
      );
  @override
  Future<GpsSnapshot> refreshCurrentLocation({bool requestPermission = true}) async =>
      state;
  @override
  Future<void> startLiveTracking() async {}
  @override
  Future<void> stopLiveTracking() async {}
}

class _TestRouting implements RoutingService {
  @override
  Future<RouteCalculationResult> calculateRoute(
    List<LatLng> waypoints, {
    bool alternatives = true,
    bool steps = true,
  }) async {
    return RouteCalculationResult(
      primary: RouteOption(
        index: 0,
        distanceMeters: 195000,
        durationSeconds: 12000,
        polylinePoints: waypoints,
        legs: const [RouteLeg(distanceMeters: 195000, durationSeconds: 12000)],
      ),
    );
  }

  @override
  Future<OptimizedOrderResult> optimizeTripWaypoints(
    List<LatLng> waypoints, {
    bool fixFirst = true,
    bool fixLast = false,
  }) async {
    final res = await calculateRoute(waypoints);
    return OptimizedOrderResult(
      orderedIndices: [for (var i = 0; i < waypoints.length; i++) i],
      route: res.primary,
      source: 'test',
    );
  }
}

Destination _stop(String id, String name, double lat, double lng) => Destination(
      id: id,
      name: name,
      city: name,
      stateName: 'Gujarat',
      district: name,
      address: name,
      category: 'Heritage',
      rating: 4.5,
      description: name,
      imageUrl: '',
      latitude: lat,
      longitude: lng,
      isIndoor: false,
      openingHours: '09:00 AM - 06:00 PM',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 90,
      weather: const DestinationWeather(
        tempC: 28,
        rainChance: 10,
        humidity: 50,
        windKmh: 12,
        cloudCover: 20,
        condition: 'Clear',
        updatedAtLabel: 'Test',
      ),
    );

void main() {
  test('Smart planner builds multi-day itinerary & keeps hotels/restaurants optional', () async {
    final fakeSvc = StaysService(dio: _buildFakeStaysDio());
    final container = ProviderContainer(
      overrides: [staysServiceProvider.overrideWithValue(fakeSvc)],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(staysProvider.notifier);

    // Defaults: optional hotels and restaurants are OFF
    expect(container.read(staysProvider).preferences.hotelRequired, isFalse);
    expect(container.read(staysProvider).preferences.restaurantsRequired, isFalse);
    expect(container.read(staysProvider).visibleHotels, isEmpty);
    expect(container.read(staysProvider).visibleRestaurants, isEmpty);

    await ctrl.syncRouteContext(
      startName: 'Ahmedabad',
      startLat: 23.0225,
      startLng: 72.5714,
      orderedStops: [
        _stop('1', 'Statue of Unity', 21.838, 73.7191),
        _stop('2', 'Vadodara', 22.3072, 73.1812),
        _stop('3', 'Surat', 21.1702, 72.8311),
        _stop('4', 'Mumbai', 18.922, 72.8347),
      ],
    );

    final itinerary = container.read(staysProvider).itinerary!;
    expect(itinerary.totalDays, 4);
    expect(itinerary.days[0].title, 'Day 1: Ahmedabad → Statue of Unity');
    expect(itinerary.days[1].title, 'Day 2: Statue of Unity → Vadodara');
    expect(itinerary.days[2].title, 'Day 3: Vadodara → Surat');
    expect(itinerary.days[3].title, 'Day 4: Surat → Mumbai');

    // Toggle Hotels ON -> loads hotels with indicative price invariant
    ctrl.toggleHotelRequired(true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final hotels = container.read(staysProvider).visibleHotels;
    expect(hotels.length, 1);
    expect(hotels.first.priceIsIndicative, isTrue);
    expect(hotels.first.liveAvailabilitySupported, isFalse);
    expect(hotels.first.providerRating, isNull);

    // Toggle Restaurants ON + save favourites
    ctrl.toggleRestaurantsRequired(true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final rests = container.read(staysProvider).visibleRestaurants;
    expect(rests.length, 1);
    expect(rests.first.cuisineTags, contains('Gujarati'));

    await ctrl.toggleHotelFavourite(hotels.first);
    await ctrl.toggleRestaurantFavourite(rests.first);
    expect(container.read(staysProvider).favouriteHotels.length, 1);
    expect(container.read(staysProvider).favouriteRestaurants.length, 1);

    // Verify all 6 hotel categories and all 10 food filters exist
    expect(HotelCategoryFilter.values.length, 7); // All + 6 categories
    expect(FoodFilter.values.length, 11); // All + 10 filters

    // Turning OFF clears visible hotel recommendations immediately
    ctrl.toggleHotelRequired(false);
    expect(container.read(staysProvider).visibleHotels, isEmpty);
  });

  testWidgets('PlanTourScreen renders Smart Trip Preferences and optional hotel/restaurant toggles', (tester) async {
    final fakeSvc = StaysService(dio: _buildFakeStaysDio());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gpsProvider.overrideWith(_TestGps.new),
          routingServiceProvider.overrideWithValue(_TestRouting()),
          staysServiceProvider.overrideWithValue(fakeSvc),
        ],
        child: const MaterialApp(home: PlanTourScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final verticalScroll = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Find Hotels & Rooms (Optional)'),
      220,
      scrollable: verticalScroll,
    );
    await tester.ensureVisible(find.text('Find Hotels & Rooms (Optional)'));
    await tester.pumpAndSettle();
    expect(find.text('Smart Trip Schedule & Preferences'), findsOneWidget);
    expect(find.text('Find Hotels & Rooms (Optional)'), findsOneWidget);
    expect(find.text('Find Restaurants (Optional)'), findsOneWidget);

    // Enable optional Hotels toggle -> Find Hotels & Rooms section appears
    await tester.tap(find.text('Find Hotels & Rooms (Optional)'));
    await tester.pumpAndSettle();
    final hotelsHeader = find.textContaining(
      RegExp(r'^Find Hotels & Rooms \(\d+\)$'),
    );
    await tester.scrollUntilVisible(
      hotelsHeader,
      220,
      scrollable: verticalScroll,
    );
    expect(hotelsHeader, findsOneWidget);
  });
}
