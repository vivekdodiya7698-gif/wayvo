import '../../../core/services/location_image_service.dart';
import '../../weather/data/weather_model.dart';

class IndianState {
  const IndianState({
    required this.id,
    required this.name,
    required this.code,
    required this.type,
    required this.region,
    this.destinationCount = 0,
  });

  final int id;
  final String name;
  final String code;
  final String type;
  final String region;
  final int destinationCount;

  factory IndianState.fromJson(Map<String, dynamic> json) {
    return IndianState(
      id: (json['id'] as num).toInt(),
      name: json['name']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      type: json['type']?.toString() ?? 'state',
      region: json['region']?.toString() ?? '',
      destinationCount: (json['destination_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class DestinationSpecialInfo {
  const DestinationSpecialInfo({
    this.languageCode = 'en',
    this.aboutPlace,
    this.whySpecial,
    this.historyBackground,
    this.historicalImportance,
    this.culturalReligiousImportance,
    this.famousAttractions,
    this.interestingFacts,
    this.architectureUniqueFeatures,
    this.bestTimeToVisit,
    this.travelTips,
    this.factSource = 'verified_curated',
    this.lastVerifiedAt,
  });

  final String languageCode;
  final String? aboutPlace;
  final String? whySpecial;
  final String? historyBackground;
  final String? historicalImportance;
  final String? culturalReligiousImportance;
  final String? famousAttractions;
  final String? interestingFacts;
  final String? architectureUniqueFeatures;
  final String? bestTimeToVisit;
  final String? travelTips;
  final String factSource;
  final String? lastVerifiedAt;

  bool get isVerifiedCurated => factSource == 'verified_curated';

  factory DestinationSpecialInfo.fromJson(Map<String, dynamic> j) {
    return DestinationSpecialInfo(
      languageCode: j['languageCode']?.toString() ?? 'en',
      aboutPlace: j['aboutPlace']?.toString(),
      whySpecial: j['whySpecial']?.toString(),
      historyBackground: j['historyBackground']?.toString(),
      historicalImportance: j['historicalImportance']?.toString(),
      culturalReligiousImportance: j['culturalReligiousImportance']?.toString(),
      famousAttractions: j['famousAttractions']?.toString(),
      interestingFacts: j['interestingFacts']?.toString(),
      architectureUniqueFeatures: j['architectureUniqueFeatures']?.toString(),
      bestTimeToVisit: j['bestTimeToVisit']?.toString(),
      travelTips: j['travelTips']?.toString(),
      factSource: j['factSource']?.toString() ?? 'verified_curated',
      lastVerifiedAt: j['lastVerifiedAt']?.toString(),
    );
  }
}

class DestinationScheduleSlot {
  const DestinationScheduleSlot({
    this.dayOfWeek,
    this.dayName,
    this.specialDate,
    this.slotLabel,
    this.openTime,
    this.closeTime,
    this.isClosed = false,
    this.notes,
  });

  final int? dayOfWeek;
  final String? dayName;
  final String? specialDate;
  final String? slotLabel;
  final String? openTime;
  final String? closeTime;
  final bool isClosed;
  final String? notes;

  factory DestinationScheduleSlot.fromJson(Map<String, dynamic> j) {
    return DestinationScheduleSlot(
      dayOfWeek: (j['dayOfWeek'] as num?)?.toInt(),
      dayName: j['dayName']?.toString(),
      specialDate: j['specialDate']?.toString(),
      slotLabel: j['slotLabel']?.toString(),
      openTime: j['openTime']?.toString(),
      closeTime: j['closeTime']?.toString(),
      isClosed: j['isClosed'] == true,
      notes: j['notes']?.toString(),
    );
  }
}

class ScheduleDateStatus {
  const ScheduleDateStatus({
    required this.status,
    required this.label,
    required this.todayTimings,
    this.isClosedForDate = false,
    this.warningMessage,
  });

  final String status; // open_now | opening_soon | closed_now | open_scheduled | unavailable
  final String label;
  final String todayTimings;
  final bool isClosedForDate;
  final String? warningMessage;
}

class DestinationScheduleInfo {
  const DestinationScheduleInfo({
    this.timezone = 'Asia/Kolkata',
    this.weeklyClosedDay,
    this.lunchBreakInfo,
    this.lastEntryTime,
    this.entryFeeVerified,
    this.requiredBookingInfo,
    this.festivalSpecialTimings,
    this.isTemporarilyClosed = false,
    this.temporaryClosureReason,
    this.verificationSource,
    this.isVerified = false,
    this.lastVerifiedAt,
    this.currentStatus = 'unavailable',
    this.currentStatusLabel = 'Timing information not available',
    this.todayTimings = 'Timing information not available',
    this.slots = const [],
  });

  final String timezone;
  final String? weeklyClosedDay;
  final String? lunchBreakInfo;
  final String? lastEntryTime;
  final String? entryFeeVerified;
  final String? requiredBookingInfo;
  final String? festivalSpecialTimings;
  final bool isTemporarilyClosed;
  final String? temporaryClosureReason;
  final String? verificationSource;
  final bool isVerified;
  final String? lastVerifiedAt;
  final String currentStatus;
  final String currentStatusLabel;
  final String todayTimings;
  final List<DestinationScheduleSlot> slots;

  ScheduleDateStatus evaluateForDate(DateTime date) {
    if (isTemporarilyClosed) {
      return ScheduleDateStatus(
        status: 'closed_now',
        label: 'Temporarily Closed',
        todayTimings: temporaryClosureReason ?? 'Temporarily Closed',
        isClosedForDate: true,
        warningMessage:
            'Warning: Temporarily closed${temporaryClosureReason != null ? ' ($temporaryClosureReason)' : ''}.',
      );
    }

    const weekdays = [
      'Sunday',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
    ];
    final dayIdx = date.weekday % 7; // Sunday=0..Saturday=6
    final dayName = weekdays[dayIdx];
    final dateIso =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

    final special = slots.where((s) => s.specialDate == dateIso).toList();
    final daySlots = special.isNotEmpty
        ? special
        : slots
            .where((s) => s.specialDate == null && s.dayOfWeek == dayIdx)
            .toList();

    final closedDays = (weeklyClosedDay ?? '')
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet();

    if (closedDays.contains(dayName.toLowerCase()) ||
        (daySlots.isNotEmpty && daySlots.every((s) => s.isClosed))) {
      return ScheduleDateStatus(
        status: 'closed_now',
        label: 'Closed on $dayName',
        todayTimings: 'Closed ($dayName)',
        isClosedForDate: true,
        warningMessage:
            'Warning: Selected travel date ($dateIso, $dayName) falls on the closed schedule.',
      );
    }

    final openSlots = daySlots
        .where((s) => !s.isClosed && s.openTime != null && s.closeTime != null)
        .toList();
    if (openSlots.isEmpty) {
      return const ScheduleDateStatus(
        status: 'unavailable',
        label: 'Timing information not available',
        todayTimings: 'Timing information not available',
      );
    }

    final formatted = openSlots
        .map((s) => s.slotLabel != null && s.slotLabel!.isNotEmpty
            ? '${s.slotLabel}: ${s.openTime} – ${s.closeTime}'
            : '${s.openTime} – ${s.closeTime}')
        .join(' | ');

    return ScheduleDateStatus(
      status: 'open_scheduled',
      label: 'Scheduled Open ($dayName)',
      todayTimings: formatted,
    );
  }

  factory DestinationScheduleInfo.fromJson(Map<String, dynamic> j) {
    final cs = j['currentStatus'] as Map<String, dynamic>?;
    final rawSlots = (j['slots'] as List<dynamic>?) ?? const [];
    return DestinationScheduleInfo(
      timezone: j['timezone']?.toString() ?? 'Asia/Kolkata',
      weeklyClosedDay: j['weeklyClosedDay']?.toString(),
      lunchBreakInfo: j['lunchBreakInfo']?.toString(),
      lastEntryTime: j['lastEntryTime']?.toString(),
      entryFeeVerified: j['entryFeeVerified']?.toString(),
      requiredBookingInfo: j['requiredBookingInfo']?.toString(),
      festivalSpecialTimings: j['festivalSpecialTimings']?.toString(),
      isTemporarilyClosed: j['isTemporarilyClosed'] == true,
      temporaryClosureReason: j['temporaryClosureReason']?.toString(),
      verificationSource: j['verificationSource']?.toString(),
      isVerified: j['isVerified'] == true,
      lastVerifiedAt: j['lastVerifiedAt']?.toString(),
      currentStatus: cs?['status']?.toString() ?? 'unavailable',
      currentStatusLabel:
          cs?['label']?.toString() ?? 'Timing information not available',
      todayTimings:
          cs?['todayTimings']?.toString() ?? 'Timing information not available',
      slots: rawSlots
          .whereType<Map<String, dynamic>>()
          .map(DestinationScheduleSlot.fromJson)
          .toList(),
    );
  }
}

class DestinationHistoryInfo {
  const DestinationHistoryInfo({
    required this.historicalBackground,
    this.constructionPeriod,
    this.importantEvents,
    this.architecture,
    this.culturalSignificance,
    this.famousFacts,
    this.touristTips,
  });

  final String historicalBackground;
  final String? constructionPeriod;
  final String? importantEvents;
  final String? architecture;
  final String? culturalSignificance;
  final String? famousFacts;
  final String? touristTips;

  factory DestinationHistoryInfo.fromJson(Map<String, dynamic> json) {
    return DestinationHistoryInfo(
      historicalBackground: json['historical_background']?.toString() ?? '',
      constructionPeriod: json['construction_period']?.toString(),
      importantEvents: json['important_events']?.toString(),
      architecture: json['architecture']?.toString(),
      culturalSignificance: json['cultural_significance']?.toString(),
      famousFacts: json['famous_facts']?.toString(),
      touristTips: json['tourist_tips']?.toString(),
    );
  }
}

/// Represents an All-India destination returned by `/api/destinations` or fallback sample data.
class Destination {
  const Destination({
    required this.id,
    required this.name,
    required this.city,
    required this.category,
    required this.description,
    required this.imageUrl,
    required this.latitude,
    required this.longitude,
    required this.isIndoor,
    required this.openingHours,
    required this.isClosedToday,
    required this.adultPriceInr,
    required this.childPriceInr,
    required this.visitMinutes,
    required this.weather,
    this.stateName = 'Gujarat',
    this.district = '',
    this.address = '',
    this.rating,
    this.isPopular = false,
    this.isFeatured = false,
    this.nearbyDestinationIds = const [],
    this.distanceHintKm,
    this.photoUrls = const [],
    this.photos = const [],
    this.history,
    this.specialInfo = const {},
    this.schedule,
  });

  final String id;
  final String name;
  final String city;
  final String stateName;
  final String district;
  final String address;
  final String category;
  final String description;
  final String imageUrl;
  final double latitude;
  final double longitude;
  final bool isIndoor;
  final String openingHours;
  final bool isClosedToday;
  final int adultPriceInr;
  final int childPriceInr;
  final int visitMinutes;
  final double? rating;
  final DestinationWeather weather;
  final bool isPopular;
  final bool isFeatured;
  final List<String> nearbyDestinationIds;
  final double? distanceHintKm;
  final List<String> photoUrls;
  final List<LocationImage> photos;
  final DestinationHistoryInfo? history;
  final Map<String, DestinationSpecialInfo> specialInfo;
  final DestinationScheduleInfo? schedule;

  String get ticketLabel =>
      adultPriceInr == 0 ? 'Free entry' : '₹$adultPriceInr Adult · ₹$childPriceInr Child';

  String get locationLabel => '$city, $stateName';

  Destination copyWith({
    String? id,
    String? name,
    String? city,
    String? stateName,
    String? district,
    String? address,
    String? category,
    String? description,
    String? imageUrl,
    double? latitude,
    double? longitude,
    bool? isIndoor,
    String? openingHours,
    bool? isClosedToday,
    int? adultPriceInr,
    int? childPriceInr,
    int? visitMinutes,
    double? rating,
    DestinationWeather? weather,
    bool? isPopular,
    bool? isFeatured,
  }) {
    return Destination(
      id: id ?? this.id,
      name: name ?? this.name,
      city: city ?? this.city,
      stateName: stateName ?? this.stateName,
      district: district ?? this.district,
      address: address ?? this.address,
      category: category ?? this.category,
      description: description ?? this.description,
      imageUrl: imageUrl ?? this.imageUrl,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isIndoor: isIndoor ?? this.isIndoor,
      openingHours: openingHours ?? this.openingHours,
      isClosedToday: isClosedToday ?? this.isClosedToday,
      adultPriceInr: adultPriceInr ?? this.adultPriceInr,
      childPriceInr: childPriceInr ?? this.childPriceInr,
      visitMinutes: visitMinutes ?? this.visitMinutes,
      rating: rating ?? this.rating,
      weather: weather ?? this.weather,
      isPopular: isPopular ?? this.isPopular,
      isFeatured: isFeatured ?? this.isFeatured,
      nearbyDestinationIds: nearbyDestinationIds,
      distanceHintKm: distanceHintKm,
      photoUrls: photoUrls,
      photos: photos,
      history: history,
      specialInfo: specialInfo,
      schedule: schedule,
    );
  }

  factory Destination.fromApiJson(Map<String, dynamic> json) {
    final photosRaw = (json['photos'] as List<dynamic>?) ?? const [];
    final photoItems = photosRaw
        .map((p) => LocationImage.fromJson(p as Map<String, dynamic>))
        .where((item) => item.photoUrl.isNotEmpty)
        .toList();
    final photoList = photoItems.map((p) => p.photoUrl).toList();
    final primaryRaw = json['primaryPhotoUrl']?.toString().trim() ?? '';
    // Never fall back to a generic monument (e.g. Taj Mahal) when no image exists.
    final primaryUrl = primaryRaw.isNotEmpty
        ? primaryRaw
        : (photoList.isNotEmpty ? photoList.first : '');

    final historyJson = json['history'] as Map<String, dynamic>?;
    final specialRaw = json['specialInfo'] as Map<String, dynamic>?;
    final parsedSpecial = <String, DestinationSpecialInfo>{};
    if (specialRaw != null) {
      for (final entry in specialRaw.entries) {
        if (entry.value is Map<String, dynamic>) {
          parsedSpecial[entry.key] = DestinationSpecialInfo.fromJson(
            entry.value as Map<String, dynamic>,
          );
        }
      }
    }
    final schedJson = json['schedule'] as Map<String, dynamic>?;
    final parsedSched =
        schedJson != null ? DestinationScheduleInfo.fromJson(schedJson) : null;
    final rawHours = json['openingHours']?.toString().trim() ?? '';
    final resolvedHours = parsedSched != null &&
            parsedSched.todayTimings != 'Timing information not available'
        ? parsedSched.todayTimings
        : (rawHours.isNotEmpty ? rawHours : 'Timing information not available');
    final isClosedNow = parsedSched?.currentStatus == 'closed_now' ||
        parsedSched?.isTemporarilyClosed == true;

    final lat = (json['latitude'] as num?)?.toDouble() ?? 0.0;
    // Deterministic baseline snapshot only when live weather hasn't been fetched yet.
    final baseTemp = (24 + ((lat.abs() * 3).round() % 14)).clamp(16, 42);

    final rawNearby = (json['nearby'] as List<dynamic>?) ?? const [];
    final parsedNearbyIds = rawNearby
        .whereType<Map<String, dynamic>>()
        .map((n) => n['id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toList();

    return Destination(
      id: json['id'].toString(),
      name: json['name']?.toString() ?? '',
      city: json['cityName']?.toString() ?? '',
      stateName: json['stateName']?.toString() ?? 'India',
      district: json['district']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      category: json['categoryName']?.toString() ?? 'Famous Tourist Destinations',
      description: json['summary']?.toString() ?? '',
      imageUrl: primaryUrl,
      photoUrls: photoList.isNotEmpty
          ? photoList
          : (primaryUrl.isNotEmpty ? [primaryUrl] : const []),
      photos: photoItems.isNotEmpty
          ? photoItems
          : (primaryUrl.isNotEmpty
              ? [
                  LocationImage(
                    photoUrl: primaryUrl,
                    caption: json['name']?.toString(),
                    isPrimary: true,
                    sortOrder: 1,
                  ),
                ]
              : const []),
      latitude: lat,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      isIndoor: json['isIndoor'] == true,
      openingHours: resolvedHours,
      isClosedToday: isClosedNow,
      adultPriceInr: (json['ticketPriceAdult'] as num?)?.round() ?? 0,
      childPriceInr: (json['ticketPriceChild'] as num?)?.round() ?? 0,
      visitMinutes: (json['visitMinutes'] as num?)?.toInt() ?? 90,
      rating: (json['rating'] as num?)?.toDouble(),
      isPopular: json['isPopular'] == true,
      isFeatured: json['isFeatured'] == true,
      nearbyDestinationIds: parsedNearbyIds,
      distanceHintKm: (json['distanceKm'] as num?)?.toDouble(),
      history:
          historyJson != null ? DestinationHistoryInfo.fromJson(historyJson) : null,
      specialInfo: parsedSpecial,
      schedule: parsedSched,
      weather: DestinationWeather(
        tempC: baseTemp,
        rainChance: 15,
        humidity: 52,
        windKmh: 14,
        cloudCover: 20,
        condition: 'Clear',
        updatedAtLabel: 'Sample snapshot',
        hourly: [
          HourlyForecast(
            hourLabel: 'Now',
            tempC: baseTemp,
            rainChance: 15,
            condition: 'Clear',
          ),
        ],
      ),
    );
  }
}
