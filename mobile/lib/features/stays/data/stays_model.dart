enum TravelMode { car, bike, publicTransport }

extension TravelModeX on TravelMode {
  String get label {
    switch (this) {
      case TravelMode.car:
        return 'Car';
      case TravelMode.bike:
        return 'Bike';
      case TravelMode.publicTransport:
        return 'Public Transport';
    }
  }

  String get apiValue {
    switch (this) {
      case TravelMode.car:
        return 'car';
      case TravelMode.bike:
        return 'bike';
      case TravelMode.publicTransport:
        return 'public_transport';
    }
  }

  static TravelMode fromApi(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'bike':
        return TravelMode.bike;
      case 'public_transport':
        return TravelMode.publicTransport;
      default:
        return TravelMode.car;
    }
  }
}

enum HotelCategoryFilter {
  all,
  budget,
  standard,
  premium,
  luxury,
  resort,
  guestHouse,
}

extension HotelCategoryFilterX on HotelCategoryFilter {
  String get label {
    switch (this) {
      case HotelCategoryFilter.all:
        return 'All Categories';
      case HotelCategoryFilter.budget:
        return 'Budget Hotel';
      case HotelCategoryFilter.standard:
        return 'Standard Hotel';
      case HotelCategoryFilter.premium:
        return 'Premium Hotel';
      case HotelCategoryFilter.luxury:
        return 'Luxury Hotel';
      case HotelCategoryFilter.resort:
        return 'Resort';
      case HotelCategoryFilter.guestHouse:
        return 'Guest House';
    }
  }

  String get apiValue {
    switch (this) {
      case HotelCategoryFilter.all:
        return 'all';
      case HotelCategoryFilter.budget:
        return 'budget';
      case HotelCategoryFilter.standard:
        return 'standard';
      case HotelCategoryFilter.premium:
        return 'premium';
      case HotelCategoryFilter.luxury:
        return 'luxury';
      case HotelCategoryFilter.resort:
        return 'resort';
      case HotelCategoryFilter.guestHouse:
        return 'guest_house';
    }
  }

  static HotelCategoryFilter fromApi(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'budget':
        return HotelCategoryFilter.budget;
      case 'standard':
        return HotelCategoryFilter.standard;
      case 'premium':
        return HotelCategoryFilter.premium;
      case 'luxury':
        return HotelCategoryFilter.luxury;
      case 'resort':
        return HotelCategoryFilter.resort;
      case 'guest_house':
        return HotelCategoryFilter.guestHouse;
      default:
        return HotelCategoryFilter.all;
    }
  }
}

enum FoodFilter {
  all,
  vegetarian,
  nonVegetarian,
  pureVegetarian,
  gujarati,
  punjabi,
  southIndian,
  fastFood,
  cafe,
  budgetFriendly,
  familyRestaurant,
}

extension FoodFilterX on FoodFilter {
  String get label {
    switch (this) {
      case FoodFilter.all:
        return 'All Food';
      case FoodFilter.vegetarian:
        return 'Vegetarian';
      case FoodFilter.nonVegetarian:
        return 'Non-Vegetarian';
      case FoodFilter.pureVegetarian:
        return 'Pure Vegetarian';
      case FoodFilter.gujarati:
        return 'Gujarati';
      case FoodFilter.punjabi:
        return 'Punjabi';
      case FoodFilter.southIndian:
        return 'South Indian';
      case FoodFilter.fastFood:
        return 'Fast Food';
      case FoodFilter.cafe:
        return 'Cafe';
      case FoodFilter.budgetFriendly:
        return 'Budget-friendly';
      case FoodFilter.familyRestaurant:
        return 'Family Restaurant';
    }
  }

  String get apiValue {
    switch (this) {
      case FoodFilter.all:
        return 'all';
      case FoodFilter.vegetarian:
        return 'vegetarian';
      case FoodFilter.nonVegetarian:
        return 'non-vegetarian';
      case FoodFilter.pureVegetarian:
        return 'pure-vegetarian';
      case FoodFilter.gujarati:
        return 'gujarati';
      case FoodFilter.punjabi:
        return 'punjabi';
      case FoodFilter.southIndian:
        return 'south-indian';
      case FoodFilter.fastFood:
        return 'fast-food';
      case FoodFilter.cafe:
        return 'cafe';
      case FoodFilter.budgetFriendly:
        return 'budget-friendly';
      case FoodFilter.familyRestaurant:
        return 'family-restaurant';
    }
  }
}

class TripPreferences {
  const TripPreferences({
    this.travelMode = TravelMode.car,
    this.startDate,
    this.returnDate,
    this.isMultiDay = true,
    this.travellersCount = 2,
    this.roomsCount = 1,
    this.hotelRequired = false,
    this.restaurantsRequired = false,
    this.hotelBudgetPerNightInr = 4500,
    this.foodBudgetPerPersonInr = 450,
    this.preferredHotelCategory = HotelCategoryFilter.all,
    this.preferredFoodType = FoodFilter.all,
  });

  final TravelMode travelMode;
  final DateTime? startDate;
  final DateTime? returnDate;
  final bool isMultiDay;
  final int travellersCount;
  final int roomsCount;
  final bool hotelRequired;
  final bool restaurantsRequired;
  final double? hotelBudgetPerNightInr;
  final double? foodBudgetPerPersonInr;
  final HotelCategoryFilter preferredHotelCategory;
  final FoodFilter preferredFoodType;

  TripPreferences copyWith({
    TravelMode? travelMode,
    DateTime? startDate,
    DateTime? returnDate,
    bool? isMultiDay,
    int? travellersCount,
    int? roomsCount,
    bool? hotelRequired,
    bool? restaurantsRequired,
    double? hotelBudgetPerNightInr,
    double? foodBudgetPerPersonInr,
    HotelCategoryFilter? preferredHotelCategory,
    FoodFilter? preferredFoodType,
  }) {
    return TripPreferences(
      travelMode: travelMode ?? this.travelMode,
      startDate: startDate ?? this.startDate,
      returnDate: returnDate ?? this.returnDate,
      isMultiDay: isMultiDay ?? this.isMultiDay,
      travellersCount: travellersCount ?? this.travellersCount,
      roomsCount: roomsCount ?? this.roomsCount,
      hotelRequired: hotelRequired ?? this.hotelRequired,
      restaurantsRequired: restaurantsRequired ?? this.restaurantsRequired,
      hotelBudgetPerNightInr:
          hotelBudgetPerNightInr ?? this.hotelBudgetPerNightInr,
      foodBudgetPerPersonInr:
          foodBudgetPerPersonInr ?? this.foodBudgetPerPersonInr,
      preferredHotelCategory:
          preferredHotelCategory ?? this.preferredHotelCategory,
      preferredFoodType: preferredFoodType ?? this.preferredFoodType,
    );
  }

  Map<String, dynamic> toJson() => {
        'travelMode': travelMode.apiValue,
        if (startDate != null)
          'startDate': startDate!.toIso8601String().substring(0, 10),
        if (returnDate != null)
          'returnDate': returnDate!.toIso8601String().substring(0, 10),
        'isMultiDay': isMultiDay,
        'travellersCount': travellersCount,
        'roomsCount': roomsCount,
        'hotelRequired': hotelRequired,
        'restaurantsRequired': restaurantsRequired,
        'hotelBudgetPerNightInr': hotelBudgetPerNightInr,
        'foodBudgetPerPersonInr': foodBudgetPerPersonInr,
        'preferredHotelCategory': preferredHotelCategory.apiValue,
        'preferredFoodType': preferredFoodType.apiValue,
      };
}

class HotelRecommendation {
  const HotelRecommendation({
    required this.id,
    required this.name,
    required this.category,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.destinationId,
    this.destinationName,
    this.description = '',
    this.indicativePricePerNightInr,
    this.priceIsIndicative = true,
    this.liveAvailabilitySupported = false,
    this.availabilityNote =
        'Indicative rate only. Verify live room availability before booking.',
    this.bookingUrl,
    this.providerRating,
    this.primaryImageUrl,
    this.amenities = const [],
    this.distanceKm,
    this.isFavourite = false,
    this.source = 'curated',
  });

  final String id;
  final int? destinationId;
  final String? destinationName;
  final String name;
  final HotelCategoryFilter category;
  final String address;
  final String description;
  final double latitude;
  final double longitude;
  final double? indicativePricePerNightInr;
  final bool priceIsIndicative;
  final bool liveAvailabilitySupported;
  final String availabilityNote;
  final String? bookingUrl;
  final double? providerRating;
  final String? primaryImageUrl;
  final List<String> amenities;
  final double? distanceKm;
  final bool isFavourite;
  final String source;

  bool get isCurated => int.tryParse(id) != null;

  HotelRecommendation copyWith({bool? isFavourite}) => HotelRecommendation(
        id: id,
        destinationId: destinationId,
        destinationName: destinationName,
        name: name,
        category: category,
        address: address,
        description: description,
        latitude: latitude,
        longitude: longitude,
        indicativePricePerNightInr: indicativePricePerNightInr,
        priceIsIndicative: priceIsIndicative,
        liveAvailabilitySupported: liveAvailabilitySupported,
        availabilityNote: availabilityNote,
        bookingUrl: bookingUrl,
        providerRating: providerRating,
        primaryImageUrl: primaryImageUrl,
        amenities: amenities,
        distanceKm: distanceKm,
        isFavourite: isFavourite ?? this.isFavourite,
        source: source,
      );

  factory HotelRecommendation.fromJson(Map<String, dynamic> json) {
    return HotelRecommendation(
      id: json['id']?.toString() ?? '',
      destinationId: (json['destinationId'] as num?)?.toInt(),
      destinationName: json['destinationName']?.toString(),
      name: json['name']?.toString() ?? 'Hotel',
      category: HotelCategoryFilterX.fromApi(json['category']?.toString()),
      address: json['address']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      indicativePricePerNightInr:
          (json['indicativePricePerNightInr'] as num?)?.toDouble(),
      priceIsIndicative: json['priceIsIndicative'] as bool? ?? true,
      liveAvailabilitySupported:
          json['liveAvailabilitySupported'] as bool? ?? false,
      availabilityNote: json['availabilityNote']?.toString() ??
          'Indicative rate only. Verify live room availability before booking.',
      bookingUrl: json['bookingUrl']?.toString(),
      providerRating: (json['providerRating'] as num?)?.toDouble(),
      primaryImageUrl: json['primaryImageUrl']?.toString(),
      amenities: ((json['amenities'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      isFavourite: json['isFavourite'] as bool? ?? false,
      source: json['source']?.toString() ?? 'curated',
    );
  }
}

class RestaurantRecommendation {
  const RestaurantRecommendation({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.destinationId,
    this.categoryName,
    this.foodType = 'multi',
    this.cuisineTags = const [],
    this.avgPricePerPersonInr,
    this.openingHours,
    this.providerRating,
    this.primaryImageUrl,
    this.distanceKm,
    this.isVegetarian = false,
    this.isBudgetFriendly = false,
    this.isFamilyFriendly = false,
    this.isFavourite = false,
    this.source = 'curated',
  });

  final String id;
  final int? destinationId;
  final String? categoryName;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final String foodType;
  final List<String> cuisineTags;
  final double? avgPricePerPersonInr;
  final String? openingHours;
  final double? providerRating;
  final String? primaryImageUrl;
  final double? distanceKm;
  final bool isVegetarian;
  final bool isBudgetFriendly;
  final bool isFamilyFriendly;
  final bool isFavourite;
  final String source;

  bool get isCurated => int.tryParse(id) != null;

  RestaurantRecommendation copyWith({bool? isFavourite}) =>
      RestaurantRecommendation(
        id: id,
        destinationId: destinationId,
        categoryName: categoryName,
        name: name,
        address: address,
        latitude: latitude,
        longitude: longitude,
        foodType: foodType,
        cuisineTags: cuisineTags,
        avgPricePerPersonInr: avgPricePerPersonInr,
        openingHours: openingHours,
        providerRating: providerRating,
        primaryImageUrl: primaryImageUrl,
        distanceKm: distanceKm,
        isVegetarian: isVegetarian,
        isBudgetFriendly: isBudgetFriendly,
        isFamilyFriendly: isFamilyFriendly,
        isFavourite: isFavourite ?? this.isFavourite,
        source: source,
      );

  factory RestaurantRecommendation.fromJson(Map<String, dynamic> json) {
    return RestaurantRecommendation(
      id: json['id']?.toString() ?? '',
      destinationId: (json['destinationId'] as num?)?.toInt(),
      categoryName: json['categoryName']?.toString(),
      name: json['name']?.toString() ?? 'Restaurant',
      address: json['address']?.toString() ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      foodType: json['foodType']?.toString() ?? 'multi',
      cuisineTags: ((json['cuisineTags'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      avgPricePerPersonInr:
          (json['avgPricePerPersonInr'] as num?)?.toDouble(),
      openingHours: json['openingHours']?.toString(),
      providerRating: (json['providerRating'] as num?)?.toDouble(),
      primaryImageUrl: json['primaryImageUrl']?.toString(),
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      isVegetarian: json['isVegetarian'] as bool? ?? false,
      isBudgetFriendly: json['isBudgetFriendly'] as bool? ?? false,
      isFamilyFriendly: json['isFamilyFriendly'] as bool? ?? false,
      isFavourite: json['isFavourite'] as bool? ?? false,
      source: json['source']?.toString() ?? 'curated',
    );
  }
}

class SuggestedBreak {
  const SuggestedBreak({
    required this.title,
    required this.afterMinutes,
    required this.note,
  });

  final String title;
  final int afterMinutes;
  final String note;

  factory SuggestedBreak.fromJson(Map<String, dynamic> json) => SuggestedBreak(
        title: json['title']?.toString() ?? 'Route Break',
        afterMinutes: (json['afterMinutes'] as num?)?.toInt() ?? 60,
        note: json['note']?.toString() ?? '',
      );
}

class RecommendedAttraction {
  const RecommendedAttraction({
    required this.id,
    required this.name,
    required this.district,
    required this.latitude,
    required this.longitude,
    required this.distanceKm,
  });

  final String id;
  final String name;
  final String district;
  final double latitude;
  final double longitude;
  final double distanceKm;

  factory RecommendedAttraction.fromJson(Map<String, dynamic> json) =>
      RecommendedAttraction(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        district: json['district']?.toString() ?? '',
        latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
        distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
      );
}

class DayItineraryPlan {
  const DayItineraryPlan({
    required this.dayNo,
    required this.title,
    required this.fromName,
    required this.toName,
    required this.distanceKm,
    required this.estimatedDurationMin,
    this.stopNames = const [],
    this.overnightStopName,
    this.overnightLat,
    this.overnightLng,
    this.recommendedBreaks = const [],
    this.recommendedPlaces = const [],
    this.suggestedHotels = const [],
    this.suggestedRestaurants = const [],
  });

  final int dayNo;
  final String title;
  final String fromName;
  final String toName;
  final double distanceKm;
  final int estimatedDurationMin;
  final List<String> stopNames;
  final String? overnightStopName;
  final double? overnightLat;
  final double? overnightLng;
  final List<SuggestedBreak> recommendedBreaks;
  final List<RecommendedAttraction> recommendedPlaces;
  final List<HotelRecommendation> suggestedHotels;
  final List<RestaurantRecommendation> suggestedRestaurants;

  String get formattedDuration {
    final hrs = estimatedDurationMin ~/ 60;
    final mins = estimatedDurationMin % 60;
    if (hrs == 0) return '${mins}m';
    if (mins == 0) return '${hrs}h';
    return '${hrs}h ${mins}m';
  }

  factory DayItineraryPlan.fromJson(Map<String, dynamic> json) {
    final overnight = json['overnightStop'] as Map<String, dynamic>?;
    return DayItineraryPlan(
      dayNo: (json['dayNo'] as num?)?.toInt() ?? 1,
      title: json['title']?.toString() ?? 'Day 1',
      fromName: json['fromName']?.toString() ?? '',
      toName: json['toName']?.toString() ?? '',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
      estimatedDurationMin:
          (json['estimatedDurationMin'] as num?)?.toInt() ?? 0,
      stopNames: ((json['stopNames'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      overnightStopName: overnight?['name']?.toString(),
      overnightLat: (overnight?['latitude'] as num?)?.toDouble(),
      overnightLng: (overnight?['longitude'] as num?)?.toDouble(),
      recommendedBreaks: ((json['recommendedBreaks'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SuggestedBreak.fromJson)
          .toList(),
      recommendedPlaces: ((json['recommendedPlaces'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RecommendedAttraction.fromJson)
          .toList(),
      suggestedHotels: ((json['suggestedHotels'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HotelRecommendation.fromJson)
          .toList(),
      suggestedRestaurants:
          ((json['suggestedRestaurants'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(RestaurantRecommendation.fromJson)
              .toList(),
    );
  }
}

class SmartItineraryPlan {
  const SmartItineraryPlan({
    required this.isOsrmVerified,
    required this.travelMode,
    required this.totalDays,
    required this.totalDistanceKm,
    required this.totalDurationMin,
    required this.hotelRequired,
    required this.restaurantsRequired,
    required this.days,
  });

  final bool isOsrmVerified;
  final TravelMode travelMode;
  final int totalDays;
  final double totalDistanceKm;
  final int totalDurationMin;
  final bool hotelRequired;
  final bool restaurantsRequired;
  final List<DayItineraryPlan> days;

  factory SmartItineraryPlan.fromJson(Map<String, dynamic> json) {
    return SmartItineraryPlan(
      isOsrmVerified: json['isOsrmVerified'] as bool? ?? false,
      travelMode: TravelModeX.fromApi(json['travelMode']?.toString()),
      totalDays: (json['totalDays'] as num?)?.toInt() ?? 1,
      totalDistanceKm: (json['totalDistanceKm'] as num?)?.toDouble() ?? 0,
      totalDurationMin: (json['totalDurationMin'] as num?)?.toInt() ?? 0,
      hotelRequired: json['hotelRequired'] as bool? ?? false,
      restaurantsRequired: json['restaurantsRequired'] as bool? ?? false,
      days: ((json['days'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DayItineraryPlan.fromJson)
          .toList(),
    );
  }
}
