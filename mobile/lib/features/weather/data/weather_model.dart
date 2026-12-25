import 'package:material_ui/material_ui.dart';

enum AlertSeverity { informational, warning, severe }

AlertSeverity alertSeverityFromString(String? raw) {
  switch ((raw ?? '').toLowerCase()) {
    case 'severe':
      return AlertSeverity.severe;
    case 'warning':
      return AlertSeverity.warning;
    default:
      return AlertSeverity.informational;
  }
}

class WeatherAlertThresholds {
  const WeatherAlertThresholds({
    this.rainProbabilityWarning = 60,
    this.rainProbabilityInfo = 35,
    this.heavyRainMmSevere = 7.5,
    this.rainMmWarning = 2.5,
    this.windWarningKmh = 40.0,
    this.windSevereKmh = 60.0,
    this.extremeHeatWarningC = 40.0,
    this.extremeHeatSevereC = 44.0,
    this.lowVisibilityWarningMeters = 1000,
    this.lowVisibilitySevereMeters = 300,
    this.snowWarningMm = 0.2,
    this.snowSevereMm = 2.0,
  });

  final int rainProbabilityWarning;
  final int rainProbabilityInfo;
  final double heavyRainMmSevere;
  final double rainMmWarning;
  final double windWarningKmh;
  final double windSevereKmh;
  final double extremeHeatWarningC;
  final double extremeHeatSevereC;
  final int lowVisibilityWarningMeters;
  final int lowVisibilitySevereMeters;
  final double snowWarningMm;
  final double snowSevereMm;

  Map<String, dynamic> toJson() => {
        'rainProbabilityWarning': rainProbabilityWarning,
        'rainProbabilityInfo': rainProbabilityInfo,
        'heavyRainMmSevere': heavyRainMmSevere,
        'rainMmWarning': rainMmWarning,
        'windWarningKmh': windWarningKmh,
        'windSevereKmh': windSevereKmh,
        'extremeHeatWarningC': extremeHeatWarningC,
        'extremeHeatSevereC': extremeHeatSevereC,
        'lowVisibilityWarningMeters': lowVisibilityWarningMeters,
        'lowVisibilitySevereMeters': lowVisibilitySevereMeters,
        'snowWarningMm': snowWarningMm,
        'snowSevereMm': snowSevereMm,
      };
}

class SmartWeatherAlert {
  const SmartWeatherAlert({
    required this.id,
    required this.type,
    required this.severity,
    required this.title,
    required this.message,
    required this.recommendation,
    required this.placeName,
  });

  final String id;
  final String type;
  final AlertSeverity severity;
  final String title;
  final String message;
  final String recommendation;
  final String placeName;

  String get severityLabel {
    switch (severity) {
      case AlertSeverity.severe:
        return 'Severe';
      case AlertSeverity.warning:
        return 'Warning';
      case AlertSeverity.informational:
        return 'Info';
    }
  }

  factory SmartWeatherAlert.fromJson(Map<String, dynamic> json) {
    return SmartWeatherAlert(
      id: json['id']?.toString() ??
          '${json['type'] ?? 'alert'}:${json['placeName'] ?? ''}',
      type: json['type']?.toString() ?? 'weather',
      severity: alertSeverityFromString(json['severity']?.toString()),
      title: json['title']?.toString() ?? 'Weather Alert',
      message: json['message']?.toString() ?? '',
      recommendation: json['recommendation']?.toString() ??
          'Stay alert and review conditions before proceeding.',
      placeName: json['placeName']?.toString() ?? 'Route location',
    );
  }
}

class HourlyForecast {
  const HourlyForecast({
    required this.hourLabel,
    required this.tempC,
    required this.rainChance,
    required this.condition,
    this.feelsLikeC,
    this.windSpeedKmh = 0,
    this.humidity = 0,
    this.visibilityMeters = 10000,
    this.rainMm = 0,
    this.snowMm = 0,
    this.icon = '01d',
  });

  final String hourLabel;
  final int tempC;
  final int rainChance;
  final String condition;
  final double? feelsLikeC;
  final double windSpeedKmh;
  final int humidity;
  final int visibilityMeters;
  final double rainMm;
  final double snowMm;
  final String icon;

  String get timeLabel => hourLabel;
  double get temperatureC => tempC.toDouble();
  int get rainProbability => rainChance;

  factory HourlyForecast.fromJson(Map<String, dynamic> json) {
    final rawTime = json['time']?.toString() ?? '';
    final shortLabel = rawTime.length >= 16
        ? '${rawTime.substring(5, 10)} ${rawTime.substring(11, 16)}'
        : (rawTime.isNotEmpty ? rawTime : '--');
    return HourlyForecast(
      hourLabel: shortLabel,
      tempC: (json['temperatureC'] as num?)?.round() ?? 0,
      rainChance: (json['rainProbability'] as num?)?.toInt() ?? 0,
      condition: json['condition']?.toString() ?? 'Clear',
      feelsLikeC: (json['feelsLikeC'] as num?)?.toDouble(),
      windSpeedKmh: (json['windSpeedKmh'] as num?)?.toDouble() ?? 0,
      humidity: (json['humidity'] as num?)?.toInt() ?? 0,
      visibilityMeters: (json['visibilityMeters'] as num?)?.toInt() ?? 10000,
      rainMm: (json['rainMm'] as num?)?.toDouble() ?? 0,
      snowMm: (json['snowMm'] as num?)?.toDouble() ?? 0,
      icon: json['icon']?.toString() ?? '01d',
    );
  }
}

typedef WeatherForecast = HourlyForecast;

class GovernmentWeatherAlert {
  const GovernmentWeatherAlert({
    required this.senderName,
    required this.event,
    required this.description,
    this.start,
    this.end,
  });

  final String senderName;
  final String event;
  final String description;
  final String? start;
  final String? end;

  factory GovernmentWeatherAlert.fromJson(Map<String, dynamic> json) {
    return GovernmentWeatherAlert(
      senderName: json['senderName']?.toString() ?? 'Meteorological Authority',
      event: json['event']?.toString() ?? 'Official Weather Alert',
      description: json['description']?.toString() ?? '',
      start: json['start']?.toString(),
      end: json['end']?.toString(),
    );
  }
}

class DailyWeatherForecast {
  const DailyWeatherForecast({
    required this.date,
    required this.tempMinC,
    required this.tempMaxC,
    required this.rainProbabilityMax,
    required this.windSpeedMaxKmh,
    required this.condition,
    required this.icon,
  });

  final String date;
  final double tempMinC;
  final double tempMaxC;
  final int rainProbabilityMax;
  final double windSpeedMaxKmh;
  final String condition;
  final String icon;

  factory DailyWeatherForecast.fromJson(Map<String, dynamic> json) {
    return DailyWeatherForecast(
      date: json['date']?.toString() ?? '',
      tempMinC: (json['tempMinC'] as num?)?.toDouble() ?? 0,
      tempMaxC: (json['tempMaxC'] as num?)?.toDouble() ?? 0,
      rainProbabilityMax: (json['rainProbabilityMax'] as num?)?.toInt() ?? 0,
      windSpeedMaxKmh: (json['windSpeedMaxKmh'] as num?)?.toDouble() ?? 0,
      condition: json['condition']?.toString() ?? 'Clear',
      icon: json['icon']?.toString() ?? '01d',
    );
  }
}

class DestinationWeather {
  const DestinationWeather({
    required this.tempC,
    required this.rainChance,
    required this.humidity,
    required this.windKmh,
    required this.cloudCover,
    required this.condition,
    required this.updatedAtLabel,
    this.rainMm = 0,
    this.snowMm = 0,
    this.isThunderstorm = false,
    this.hourly = const [],
    this.dailyForecast = const [],
    this.alerts = const [],
    this.govAlerts = const [],
    this.fetchedAt,
    this.available = true,
    this.isLive = false,
    this.isCached = false,
    this.isTestMode = false,
    this.staleCacheFallback = false,
    this.dailyLimitReached = false,
    this.reasonCode,
    this.source = 'local',
    this.testSessionId,
    this.testActivatedBy,
    this.testExpiresAt,
    double? feelsLikeC,
    this.visibilityMeters = 10000,
    this.description = '',
    this.icon = '01d',
    this.temperatureStatus,
    this.alertBanner,
    this.errorMessage,
    this.exactTempC,
  }) : rawFeelsLikeC = feelsLikeC;

  DestinationWeather copyWith({
    int? tempC,
    int? rainChance,
    int? humidity,
    double? windKmh,
    int? cloudCover,
    String? condition,
    String? updatedAtLabel,
    bool? available,
  }) {
    return DestinationWeather(
      tempC: tempC ?? this.tempC,
      rainChance: rainChance ?? this.rainChance,
      humidity: humidity ?? this.humidity,
      windKmh: windKmh ?? this.windKmh,
      cloudCover: cloudCover ?? this.cloudCover,
      condition: condition ?? this.condition,
      updatedAtLabel: updatedAtLabel ?? this.updatedAtLabel,
      rainMm: rainMm,
      snowMm: snowMm,
      isThunderstorm: isThunderstorm,
      hourly: hourly,
      dailyForecast: dailyForecast,
      alerts: alerts,
      govAlerts: govAlerts,
      fetchedAt: fetchedAt,
      available: available ?? this.available,
      isLive: isLive,
      isCached: isCached,
      isTestMode: isTestMode,
      staleCacheFallback: staleCacheFallback,
      dailyLimitReached: dailyLimitReached,
      reasonCode: reasonCode,
      source: source,
      testSessionId: testSessionId,
      testActivatedBy: testActivatedBy,
      testExpiresAt: testExpiresAt,
      feelsLikeC: rawFeelsLikeC,
      visibilityMeters: visibilityMeters,
      description: description,
      icon: icon,
      temperatureStatus: temperatureStatus,
      alertBanner: alertBanner,
      errorMessage: errorMessage,
      exactTempC: exactTempC,
    );
  }

  factory DestinationWeather.unavailable({
    String? reason,
    bool dailyLimitReached = false,
    String? reasonCode,
  }) {
    return DestinationWeather(
      tempC: 0,
      rainChance: 0,
      humidity: 0,
      windKmh: 0,
      cloudCover: 0,
      condition: 'Unavailable',
      updatedAtLabel: 'Unavailable',
      temperatureStatus: 'Unavailable',
      description: reason ?? 'Weather data currently unavailable.',
      available: false,
      isLive: false,
      dailyLimitReached: dailyLimitReached,
      reasonCode: reasonCode,
      source: 'unavailable',
      visibilityMeters: 10000,
      errorMessage: reason ?? 'Live weather unavailable',
    );
  }

  factory DestinationWeather.fromJson(Map<String, dynamic> json) {
    final available = json['available'] as bool? ?? true;
    final limitReached = json['dailyLimitReached'] as bool? ?? false;
    final rCode = json['reasonCode']?.toString();
    if (!available) {
      return DestinationWeather.unavailable(
        reason: json['error']?.toString() ??
            (limitReached
                ? 'Weather data temporarily unavailable. Daily API limit reached.'
                : 'Weather data is unavailable offline or unconfigured.'),
        dailyLimitReached: limitReached,
        reasonCode: rCode,
      );
    }

    final parsedAlerts = ((json['alerts'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SmartWeatherAlert.fromJson)
        .toList();
    final parsedGovAlerts = ((json['govAlerts'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(GovernmentWeatherAlert.fromJson)
        .toList();

    final severeOrWarn = parsedAlerts
        .where((a) => a.severity != AlertSeverity.informational)
        .toList();
    final cond = json['condition']?.toString() ?? 'Clear';
    final fetchedStr = json['fetchedAt']?.toString();
    final fetched = fetchedStr != null ? DateTime.tryParse(fetchedStr) : null;
    final isTest = json['isTestMode'] as bool? ?? false;
    final expiresStr = json['testExpiresAt']?.toString();

    return DestinationWeather(
      available: true,
      isLive: isTest ? false : (json['isLive'] as bool? ?? true),
      isCached: isTest ? false : (json['isCached'] as bool? ?? false),
      isTestMode: isTest,
      staleCacheFallback: json['staleCacheFallback'] as bool? ?? false,
      dailyLimitReached: limitReached,
      reasonCode: rCode,
      source: isTest
          ? 'test_weather_simulation'
          : (json['source']?.toString() ?? 'openweathermap_onecall_3.0'),
      testSessionId: json['testSessionId']?.toString(),
      testActivatedBy: json['testActivatedBy']?.toString(),
      testExpiresAt: expiresStr != null ? DateTime.tryParse(expiresStr) : null,
      tempC: (json['temperatureC'] as num?)?.round() ?? 0,
      exactTempC: (json['temperatureC'] as num?)?.toDouble() ?? 0,
      feelsLikeC: (json['feelsLikeC'] as num?)?.toDouble(),
      temperatureStatus: json['temperatureStatus']?.toString(),
      condition: cond,
      description: json['description']?.toString() ?? cond,
      icon: json['icon']?.toString() ?? '01d',
      humidity: (json['humidity'] as num?)?.toInt() ?? 0,
      windKmh: (json['windSpeedKmh'] as num?)?.toDouble() ?? 0,
      cloudCover: (json['cloudCoverage'] as num?)?.toInt() ?? 0,
      rainChance: (json['rainProbability'] as num?)?.toInt() ?? 0,
      rainMm: (json['rainMm'] as num?)?.toDouble() ?? 0,
      snowMm: (json['snowMm'] as num?)?.toDouble() ?? 0,
      isThunderstorm: cond.toLowerCase().contains('thunder'),
      visibilityMeters: (json['visibilityMeters'] as num?)?.toInt() ?? 10000,
      updatedAtLabel: json['cacheNote']?.toString() ??
          (fetched != null
              ? 'Updated ${fetched.hour.toString().padLeft(2, '0')}:${fetched.minute.toString().padLeft(2, '0')}'
              : 'Live'),
      alertBanner: severeOrWarn.isNotEmpty
          ? '${severeOrWarn.first.title}: ${severeOrWarn.first.message}'
          : null,
      alerts: parsedAlerts,
      govAlerts: parsedGovAlerts,
      hourly: ((json['forecast'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HourlyForecast.fromJson)
          .toList(),
      dailyForecast: ((json['dailyForecast'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DailyWeatherForecast.fromJson)
          .toList(),
      fetchedAt: fetched ?? DateTime.now(),
    );
  }

  final int tempC;
  final int rainChance;
  final int humidity;
  final num windKmh;
  final int cloudCover;
  final String condition;
  final String updatedAtLabel;
  final double rainMm;
  final double snowMm;
  final bool isThunderstorm;
  final List<HourlyForecast> hourly;
  final List<DailyWeatherForecast> dailyForecast;
  final List<SmartWeatherAlert> alerts;
  final List<GovernmentWeatherAlert> govAlerts;
  final DateTime? fetchedAt;
  final bool available;
  final bool isLive;
  final bool isCached;
  final bool isTestMode;
  final bool staleCacheFallback;
  final bool dailyLimitReached;
  final String? reasonCode;
  final String source;
  final String? testSessionId;
  final String? testActivatedBy;
  final DateTime? testExpiresAt;
  final double? rawFeelsLikeC;
  final double? exactTempC;
  final int visibilityMeters;
  final String description;
  final String icon;
  final String? temperatureStatus;
  final String? alertBanner;
  final String? errorMessage;

  // Normalized convenience getters
  double get temperatureC => exactTempC ?? tempC.toDouble();
  double get feelsLikeC => rawFeelsLikeC ?? tempC.toDouble();
  int get rainProbability => rainChance;
  double get windSpeedKmh => windKmh.toDouble();
  List<HourlyForecast> get forecast => hourly;

  String get temperatureStatusLabel {
    if (!available) return 'Unavailable';
    if (temperatureStatus != null && temperatureStatus!.isNotEmpty) {
      return temperatureStatus!;
    }
    if (tempC >= 38) return 'Extreme Heat';
    if (tempC >= 32) return 'Hot';
    if (tempC >= 20) return 'Pleasant';
    if (tempC >= 12) return 'Cool';
    return 'Cold';
  }

  bool get isSevere =>
      available &&
      (isThunderstorm ||
          rainMm >= 7.5 ||
          windKmh >= 60 ||
          tempC >= 44 ||
          visibilityMeters <= 300 ||
          alerts.any((a) => a.severity == AlertSeverity.severe));

  bool get isRisky =>
      available &&
      (isSevere ||
          rainChance >= 60 ||
          windKmh >= 40 ||
          tempC >= 40 ||
          visibilityMeters <= 1000 ||
          alerts.any((a) => a.severity != AlertSeverity.informational));

  bool get hasSevereAlert => isSevere;
  bool get hasWarningOrSevereAlert => isRisky;

  List<SmartWeatherAlert> evaluateAlerts({
    required String placeName,
    WeatherAlertThresholds thresholds = const WeatherAlertThresholds(),
  }) {
    if (!available) return const [];
    if (alerts.isNotEmpty && source != 'local') return alerts;

    final computed = <SmartWeatherAlert>[];
    final lowerCond = condition.toLowerCase();
    final lowerDesc = description.toLowerCase();

    if (isThunderstorm ||
        lowerCond.contains('thunder') ||
        lowerDesc.contains('thunder')) {
      computed.add(
        SmartWeatherAlert(
          id: 'thunder:$placeName',
          type: 'thunderstorm',
          severity: AlertSeverity.severe,
          title: 'Thunderstorm Warning',
          message: 'Thunderstorm activity expected near $placeName.',
          recommendation:
              'Seek indoor shelter and avoid open roads or exposed viewpoints.',
          placeName: placeName,
        ),
      );
    }

    if (rainMm >= thresholds.heavyRainMmSevere ||
        lowerDesc.contains('heavy') ||
        lowerCond.contains('heavy')) {
      computed.add(
        SmartWeatherAlert(
          id: 'rain:severe:$placeName',
          type: 'heavy_rain',
          severity: AlertSeverity.severe,
          title: 'Heavy Rain Alert',
          message:
              'Heavy rainfall expected near $placeName. Drive carefully and consider delaying your journey.',
          recommendation:
              'Slow down, keep headlights on, and avoid flooded underpasses.',
          placeName: placeName,
        ),
      );
    } else if (rainChance >= thresholds.rainProbabilityWarning ||
        rainMm >= thresholds.rainMmWarning) {
      computed.add(
        SmartWeatherAlert(
          id: 'rain:warning:$placeName',
          type: 'heavy_rain',
          severity: AlertSeverity.warning,
          title: 'Rain Warning',
          message:
              'High rain probability ($rainChance%) expected near $placeName.',
          recommendation: 'Allow extra travel time and keep indoor alternatives ready.',
          placeName: placeName,
        ),
      );
    } else if (rainChance >= thresholds.rainProbabilityInfo) {
      computed.add(
        SmartWeatherAlert(
          id: 'rain:info:$placeName',
          type: 'rain_chance',
          severity: AlertSeverity.informational,
          title: 'Rain Possibility',
          message: '$rainChance% chance of showers near $placeName.',
          recommendation: 'Keep an umbrella ready.',
          placeName: placeName,
        ),
      );
    }

    if (windSpeedKmh >= thresholds.windSevereKmh) {
      computed.add(
        SmartWeatherAlert(
          id: 'wind:severe:$placeName',
          type: 'strong_wind',
          severity: AlertSeverity.severe,
          title: 'Strong Wind Alert',
          message:
              'Severe winds (${windSpeedKmh.round()} km/h) reported near $placeName.',
          recommendation: 'Avoid exposed bridges and delay travel if gusts worsen.',
          placeName: placeName,
        ),
      );
    } else if (windSpeedKmh >= thresholds.windWarningKmh) {
      computed.add(
        SmartWeatherAlert(
          id: 'wind:warning:$placeName',
          type: 'strong_wind',
          severity: AlertSeverity.warning,
          title: 'Strong Wind Alert',
          message:
              'Strong winds (${windSpeedKmh.round()} km/h) forecast near $placeName.',
          recommendation: 'Watch for crosswinds on highways.',
          placeName: placeName,
        ),
      );
    }

    if (temperatureC >= thresholds.extremeHeatSevereC) {
      computed.add(
        SmartWeatherAlert(
          id: 'heat:severe:$placeName',
          type: 'extreme_heat',
          severity: AlertSeverity.severe,
          title: 'Heat Warning',
          message:
              'Extreme heat (${temperatureC.toStringAsFixed(1)}°C) near $placeName.',
          recommendation: 'Stay hydrated and avoid peak afternoon outdoor stops.',
          placeName: placeName,
        ),
      );
    } else if (temperatureC >= thresholds.extremeHeatWarningC) {
      computed.add(
        SmartWeatherAlert(
          id: 'heat:warning:$placeName',
          type: 'extreme_heat',
          severity: AlertSeverity.warning,
          title: 'Heat Warning',
          message:
              'High temperature (${temperatureC.toStringAsFixed(1)}°C) near $placeName.',
          recommendation: 'Carry water and prefer shaded or indoor stops.',
          placeName: placeName,
        ),
      );
    }

    if (visibilityMeters <= thresholds.lowVisibilitySevereMeters ||
        lowerCond.contains('fog')) {
      computed.add(
        SmartWeatherAlert(
          id: 'vis:fog:$placeName',
          type: 'low_visibility',
          severity: visibilityMeters <= thresholds.lowVisibilitySevereMeters
              ? AlertSeverity.severe
              : AlertSeverity.warning,
          title: 'Low Visibility Warning',
          message:
              'Dense fog or reduced visibility (${(visibilityMeters / 1000).toStringAsFixed(1)} km) near $placeName.',
          recommendation: 'Use fog lights and maintain extra safe distance.',
          placeName: placeName,
        ),
      );
    } else if (visibilityMeters <= thresholds.lowVisibilityWarningMeters) {
      computed.add(
        SmartWeatherAlert(
          id: 'vis:warn:$placeName',
          type: 'low_visibility',
          severity: AlertSeverity.warning,
          title: 'Low Visibility Warning',
          message:
              'Visibility reduced to ${(visibilityMeters / 1000).toStringAsFixed(1)} km near $placeName.',
          recommendation: 'Reduce speed and keep low-beam headlights on.',
          placeName: placeName,
        ),
      );
    }

    if (snowMm >= thresholds.snowWarningMm ||
        lowerCond.contains('snow') ||
        (temperatureC <= 0 && (rainChance >= 50 || rainMm > 0))) {
      computed.add(
        SmartWeatherAlert(
          id: 'snow:$placeName',
          type: 'snow_ice',
          severity: snowMm >= thresholds.snowSevereMm
              ? AlertSeverity.severe
              : AlertSeverity.warning,
          title: 'Road Condition Warning',
          message:
              'Snow or icy road conditions (${temperatureC.toStringAsFixed(1)}°C) near $placeName.',
          recommendation: 'Check road advisories and drive cautiously for black ice.',
          placeName: placeName,
        ),
      );
    }

    return computed;
  }

  IconData get iconData {
    final c = condition.toLowerCase();
    if (!available) return Icons.cloud_off_rounded;
    if (c.contains('thunder') || isThunderstorm) return Icons.thunderstorm_rounded;
    if (c.contains('rain') || c.contains('drizzle')) return Icons.umbrella_rounded;
    if (c.contains('snow')) return Icons.ac_unit_rounded;
    if (c.contains('fog') || c.contains('mist') || c.contains('haze')) {
      return Icons.foggy;
    }
    if (c.contains('cloud')) return Icons.wb_cloudy_rounded;
    return Icons.wb_sunny_rounded;
  }

  String get sourceLabel {
    if (isTestMode) {
      return 'TEST WEATHER MODE';
    }
    if (!available) {
      return dailyLimitReached ? 'Daily Limit Reached' : 'Weather Unavailable';
    }
    if (staleCacheFallback) {
      return dailyLimitReached
          ? 'Cached (Daily Limit Reached)'
          : 'Cached Snapshot (Offline Fallback)';
    }
    if (isCached) return 'Cached (OpenWeather One Call)';
    switch (source) {
      case 'openweathermap_onecall_3.0':
      case 'openweathermap':
        return 'OpenWeather One Call (Live)';
      case 'openweathermap_2.5':
        return 'OpenWeatherMap 2.5 (Live)';
      case 'unavailable':
        return 'Weather Unavailable';
      default:
        return 'Cached Snapshot';
    }
  }
}

class RouteStopWeather {
  const RouteStopWeather({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.weather,
    this.etaIso,
    this.forecastMatchedForEta = false,
    this.forecastTimestamp,
    this.alerts = const [],
  });

  final String name;
  final double latitude;
  final double longitude;
  final DestinationWeather weather;
  final String? etaIso;
  final bool forecastMatchedForEta;
  final String? forecastTimestamp;
  final List<SmartWeatherAlert> alerts;

  factory RouteStopWeather.fromJson(Map<String, dynamic> json) {
    final weatherJson = json['weather'] as Map<String, dynamic>? ?? const {};
    final weather = DestinationWeather.fromJson(weatherJson);
    final rawAlerts = (json['alerts'] as List<dynamic>?) ?? const [];
    final alerts = rawAlerts
        .whereType<Map<String, dynamic>>()
        .map(SmartWeatherAlert.fromJson)
        .toList();
    return RouteStopWeather(
      name: json['name']?.toString() ?? 'Route Stop',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      weather: weather,
      etaIso: json['etaIso']?.toString(),
      forecastMatchedForEta: json['forecastMatchedForEta'] as bool? ?? false,
      forecastTimestamp: json['forecastTimestamp']?.toString(),
      alerts: alerts,
    );
  }
}

class RouteWeatherReport {
  const RouteWeatherReport({
    required this.available,
    required this.updatedAt,
    required this.stops,
    required this.alerts,
    required this.severeAlertsCount,
  });

  factory RouteWeatherReport.empty() => RouteWeatherReport(
        available: false,
        updatedAt: DateTime.now(),
        stops: const [],
        alerts: const [],
        severeAlertsCount: 0,
      );

  factory RouteWeatherReport.fromJson(Map<String, dynamic> json) {
    final stops = ((json['stops'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(RouteStopWeather.fromJson)
        .toList();
    final alerts = ((json['alerts'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SmartWeatherAlert.fromJson)
        .toList();
    return RouteWeatherReport(
      available: json['available'] as bool? ?? false,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      stops: stops,
      alerts: alerts,
      severeAlertsCount: (json['severeAlertsCount'] as num?)?.toInt() ?? 0,
    );
  }

  final bool available;
  final DateTime updatedAt;
  final List<RouteStopWeather> stops;
  final List<SmartWeatherAlert> alerts;
  final int severeAlertsCount;
}
