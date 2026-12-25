import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../destinations/data/destination_model.dart';
import '../data/stays_model.dart';
import '../data/stays_service.dart';

class StaysState {
  const StaysState({
    this.preferences = const TripPreferences(),
    this.itinerary,
    this.isPlanningItinerary = false,
    this.hotels = const [],
    this.isLoadingHotels = false,
    this.restaurants = const [],
    this.isLoadingRestaurants = false,
    this.hotelCategoryFilter = HotelCategoryFilter.all,
    this.selectedAmenities = const [],
    this.hotelRadiusKm = 45.0,
    this.foodFilter = FoodFilter.all,
    this.focusedMapPoint,
  });

  final TripPreferences preferences;
  final SmartItineraryPlan? itinerary;
  final bool isPlanningItinerary;
  final List<HotelRecommendation> hotels;
  final bool isLoadingHotels;
  final List<RestaurantRecommendation> restaurants;
  final bool isLoadingRestaurants;
  final HotelCategoryFilter hotelCategoryFilter;
  final List<String> selectedAmenities;
  final double hotelRadiusKm;
  final FoodFilter foodFilter;
  final LatLng? focusedMapPoint;

  List<HotelRecommendation> get visibleHotels =>
      preferences.hotelRequired ? hotels : const [];

  List<RestaurantRecommendation> get visibleRestaurants =>
      preferences.restaurantsRequired ? restaurants : const [];

  List<HotelRecommendation> get favouriteHotels =>
      hotels.where((h) => h.isFavourite).toList();

  List<RestaurantRecommendation> get favouriteRestaurants =>
      restaurants.where((r) => r.isFavourite).toList();

  StaysState copyWith({
    TripPreferences? preferences,
    SmartItineraryPlan? itinerary,
    bool clearItinerary = false,
    bool? isPlanningItinerary,
    List<HotelRecommendation>? hotels,
    bool? isLoadingHotels,
    List<RestaurantRecommendation>? restaurants,
    bool? isLoadingRestaurants,
    HotelCategoryFilter? hotelCategoryFilter,
    List<String>? selectedAmenities,
    double? hotelRadiusKm,
    FoodFilter? foodFilter,
    LatLng? focusedMapPoint,
  }) {
    return StaysState(
      preferences: preferences ?? this.preferences,
      itinerary: clearItinerary ? null : (itinerary ?? this.itinerary),
      isPlanningItinerary: isPlanningItinerary ?? this.isPlanningItinerary,
      hotels: hotels ?? this.hotels,
      isLoadingHotels: isLoadingHotels ?? this.isLoadingHotels,
      restaurants: restaurants ?? this.restaurants,
      isLoadingRestaurants: isLoadingRestaurants ?? this.isLoadingRestaurants,
      hotelCategoryFilter: hotelCategoryFilter ?? this.hotelCategoryFilter,
      selectedAmenities: selectedAmenities ?? this.selectedAmenities,
      hotelRadiusKm: hotelRadiusKm ?? this.hotelRadiusKm,
      foodFilter: foodFilter ?? this.foodFilter,
      focusedMapPoint: focusedMapPoint ?? this.focusedMapPoint,
    );
  }
}

final staysServiceProvider = Provider<StaysService>((ref) => StaysService());

class StaysController extends Notifier<StaysState> {
  List<LatLng> _lastWaypoints = const [];
  String _lastStartName = 'Start';
  double? _lastStartLat;
  double? _lastStartLng;
  List<Destination> _lastStops = const [];

  @override
  StaysState build() {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email)) {
        _lastWaypoints = const [];
        _lastStops = const [];
        state = const StaysState();
      }
    });
    return const StaysState();
  }

  void updatePreferences(TripPreferences next) {
    state = state.copyWith(
      preferences: next,
      hotelCategoryFilter: next.preferredHotelCategory,
      foodFilter: next.preferredFoodType,
    );
    unawaited(ref.read(staysServiceProvider).savePreferences(next));
    unawaited(_syncOptionalLists());
  }

  void toggleHotelRequired(bool required) {
    final next = state.preferences.copyWith(hotelRequired: required);
    updatePreferences(next);
    if (!required) {
      state = state.copyWith(hotels: const []);
    }
    if (_lastStops.isNotEmpty) {
      unawaited(refreshSmartItinerary());
    }
  }

  void toggleRestaurantsRequired(bool required) {
    final next = state.preferences.copyWith(restaurantsRequired: required);
    updatePreferences(next);
    if (!required) {
      state = state.copyWith(restaurants: const []);
    }
    if (_lastStops.isNotEmpty) {
      unawaited(refreshSmartItinerary());
    }
  }

  void setTravelMode(TravelMode mode) {
    updatePreferences(state.preferences.copyWith(travelMode: mode));
    if (_lastStops.isNotEmpty) {
      unawaited(refreshSmartItinerary());
    }
  }

  void setMultiDay(bool multiDay) {
    updatePreferences(state.preferences.copyWith(isMultiDay: multiDay));
    if (_lastStops.isNotEmpty) {
      unawaited(refreshSmartItinerary());
    }
  }

  void setDates({DateTime? startDate, DateTime? returnDate}) {
    final next = state.preferences.copyWith(
      startDate: startDate,
      returnDate: returnDate,
    );
    updatePreferences(next);
    if (_lastStops.isNotEmpty) {
      unawaited(refreshSmartItinerary());
    }
  }

  void setTravellersCount(int count) {
    updatePreferences(
      state.preferences.copyWith(travellersCount: count.clamp(1, 20)),
    );
  }

  void setRoomsCount(int count) {
    updatePreferences(state.preferences.copyWith(roomsCount: count.clamp(1, 10)));
  }

  void setHotelBudget(double? budgetInr) {
    updatePreferences(
      state.preferences.copyWith(hotelBudgetPerNightInr: budgetInr),
    );
  }

  void setFoodBudget(double? budgetInr) {
    updatePreferences(
      state.preferences.copyWith(foodBudgetPerPersonInr: budgetInr),
    );
  }

  void setHotelCategoryFilter(HotelCategoryFilter filter) {
    state = state.copyWith(
      hotelCategoryFilter: filter,
      preferences: state.preferences.copyWith(preferredHotelCategory: filter),
    );
    if (state.preferences.hotelRequired) {
      unawaited(refreshHotels());
    }
  }

  void toggleHotelAmenity(String amenity) {
    final current = [...state.selectedAmenities];
    if (current.contains(amenity)) {
      current.remove(amenity);
    } else {
      current.add(amenity);
    }
    state = state.copyWith(selectedAmenities: current);
    if (state.preferences.hotelRequired) {
      unawaited(refreshHotels());
    }
  }

  void setHotelRadiusKm(double km) {
    state = state.copyWith(hotelRadiusKm: km);
    if (state.preferences.hotelRequired) {
      unawaited(refreshHotels());
    }
  }

  void setFoodFilter(FoodFilter filter) {
    state = state.copyWith(
      foodFilter: filter,
      preferences: state.preferences.copyWith(preferredFoodType: filter),
    );
    if (state.preferences.restaurantsRequired) {
      unawaited(refreshRestaurants());
    }
  }

  void focusOnMapPoint(LatLng point) {
    state = state.copyWith(focusedMapPoint: point);
  }

  Future<void> syncRouteContext({
    required String startName,
    required double? startLat,
    required double? startLng,
    required List<Destination> orderedStops,
  }) async {
    _lastStartName = startName;
    _lastStartLat = startLat;
    _lastStartLng = startLng;
    _lastStops = orderedStops;
    _lastWaypoints = [
      if (startLat != null && startLng != null) LatLng(startLat, startLng),
      for (final s in orderedStops) LatLng(s.latitude, s.longitude),
    ];

    await Future.wait([
      refreshSmartItinerary(),
      _syncOptionalLists(),
    ]);
  }

  Future<void> _syncOptionalLists() async {
    final tasks = <Future<void>>[];
    if (state.preferences.hotelRequired) {
      tasks.add(refreshHotels());
    }
    if (state.preferences.restaurantsRequired) {
      tasks.add(refreshRestaurants());
    }
    await Future.wait(tasks);
  }

  Future<void> refreshSmartItinerary() async {
    if (_lastStartLat == null || _lastStartLng == null || _lastStops.isEmpty) {
      state = state.copyWith(clearItinerary: true);
      return;
    }
    state = state.copyWith(isPlanningItinerary: true);
    final plan = await ref.read(staysServiceProvider).generateSmartItinerary(
          startName: _lastStartName,
          startLat: _lastStartLat!,
          startLng: _lastStartLng!,
          stops: _lastStops,
          preferences: state.preferences,
        );
    if (!ref.mounted) return;
    state = state.copyWith(itinerary: plan, isPlanningItinerary: false);
  }

  Future<void> refreshHotels() async {
    if (!state.preferences.hotelRequired || _lastWaypoints.isEmpty) return;
    state = state.copyWith(isLoadingHotels: true);
    final target = _lastWaypoints.last;
    final list = await ref.read(staysServiceProvider).fetchHotels(
          lat: target.latitude,
          lon: target.longitude,
          routeWaypoints: _lastWaypoints,
          radiusKm: state.hotelRadiusKm,
          category: state.hotelCategoryFilter,
          maxBudgetInr: state.preferences.hotelBudgetPerNightInr,
          amenities: state.selectedAmenities,
        );
    if (!ref.mounted) return;
    state = state.copyWith(hotels: list, isLoadingHotels: false);
  }

  Future<void> refreshRestaurants() async {
    if (!state.preferences.restaurantsRequired || _lastWaypoints.isEmpty) return;
    state = state.copyWith(isLoadingRestaurants: true);
    final target = _lastWaypoints.last;
    final list = await ref.read(staysServiceProvider).fetchRestaurants(
          lat: target.latitude,
          lon: target.longitude,
          routeWaypoints: _lastWaypoints,
          radiusKm: 30,
          filter: state.foodFilter,
          maxBudgetInr: state.preferences.foodBudgetPerPersonInr,
        );
    if (!ref.mounted) return;
    state = state.copyWith(restaurants: list, isLoadingRestaurants: false);
  }

  Future<void> toggleHotelFavourite(HotelRecommendation hotel) async {
    final nextFav = !hotel.isFavourite;
    state = state.copyWith(
      hotels: [
        for (final h in state.hotels)
          if (h.id == hotel.id) h.copyWith(isFavourite: nextFav) else h,
      ],
    );
    if (hotel.isCurated) {
      await ref.read(staysServiceProvider).setHotelFavourite(hotel.id, nextFav);
    }
  }

  Future<void> toggleRestaurantFavourite(RestaurantRecommendation rest) async {
    final nextFav = !rest.isFavourite;
    state = state.copyWith(
      restaurants: [
        for (final r in state.restaurants)
          if (r.id == rest.id) r.copyWith(isFavourite: nextFav) else r,
      ],
    );
    if (rest.isCurated) {
      await ref
          .read(staysServiceProvider)
          .setRestaurantFavourite(rest.id, nextFav);
    }
  }
}

final staysProvider = NotifierProvider<StaysController, StaysState>(
  StaysController.new,
);
