import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';

class AppBanner {
  const AppBanner({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.imageUrl,
    this.actionTarget = '/explore',
  });

  final int id;
  final String title;
  final String subtitle;
  final String? imageUrl;
  final String actionTarget;

  factory AppBanner.fromJson(Map<String, dynamic> j) => AppBanner(
        id: (j['id'] as num?)?.toInt() ?? 0,
        title: j['title']?.toString() ?? '',
        subtitle: j['subtitle']?.toString() ?? '',
        imageUrl: j['image_url']?.toString(),
        actionTarget: j['action_target']?.toString() ?? '/explore',
      );
}

class CmsContentItem {
  const CmsContentItem({
    required this.key,
    required this.type,
    required this.title,
    required this.body,
  });

  final String key;
  final String type;
  final String title;
  final String body;

  factory CmsContentItem.fromJson(Map<String, dynamic> j) => CmsContentItem(
        key: j['content_key']?.toString() ?? '',
        type: j['content_type']?.toString() ?? 'page',
        title: j['title']?.toString() ?? '',
        body: j['body']?.toString() ?? '',
      );
}

class AppConfigState {
  const AppConfigState({
    this.isDarkMode = false,
    this.featureFlags = const {
      'trip_planning': true,
      'multiple_destinations': true,
      'gps_tracking': true,
      'location_sharing': true,
      'weather': true,
      'nearby_attractions': true,
      'hotel_suggestions': true,
      'restaurant_suggestions': true,
      'fuel_calculator': true,
      'trip_history': true,
      'pdf_export': true,
      'ai_assistant': true,
      'offline_itinerary': true,
    },
    this.banners = const [],
    this.contentPages = const [],
    this.settings = const {},
    this.synced = false,
  });

  final bool isDarkMode;
  final Map<String, bool> featureFlags;
  final List<AppBanner> banners;
  final List<CmsContentItem> contentPages;
  final Map<String, String> settings;
  final bool synced;

  bool isEnabled(String flagKey) => featureFlags[flagKey] ?? true;

  bool get maintenanceMode => settings['maintenance_mode'] == 'true';

  AppConfigState copyWith({
    bool? isDarkMode,
    Map<String, bool>? featureFlags,
    List<AppBanner>? banners,
    List<CmsContentItem>? contentPages,
    Map<String, String>? settings,
    bool? synced,
  }) {
    return AppConfigState(
      isDarkMode: isDarkMode ?? this.isDarkMode,
      featureFlags: featureFlags ?? this.featureFlags,
      banners: banners ?? this.banners,
      contentPages: contentPages ?? this.contentPages,
      settings: settings ?? this.settings,
      synced: synced ?? this.synced,
    );
  }
}

class AppConfigNotifier extends Notifier<AppConfigState> {
  @override
  AppConfigState build() {
    if (Zone.current[#test.declarer] == null) {
      Future.microtask(syncFromBackend);
    }
    return const AppConfigState();
  }

  void toggleDarkMode([bool? value]) {
    state = state.copyWith(isDarkMode: value ?? !state.isDarkMode);
  }

  Future<void> syncFromBackend() async {
    try {
      final res = await ApiClient.instance.dio
          .get<Map<String, dynamic>>('/app/bootstrap');
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (data == null) return;

      final rawFlags = (data['featureFlags'] as Map<String, dynamic>?) ?? {};
      final mergedFlags = <String, bool>{...state.featureFlags};
      for (final e in rawFlags.entries) {
        mergedFlags[e.key] = e.value == true;
      }

      final banners = ((data['banners'] as List<dynamic>?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(AppBanner.fromJson)
          .toList();

      final content = ((data['content'] as List<dynamic>?) ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CmsContentItem.fromJson)
          .toList();

      final rawSettings = (data['settings'] as Map<String, dynamic>?) ?? {};
      final settings = rawSettings.map((k, v) => MapEntry(k, v.toString()));

      state = state.copyWith(
        featureFlags: mergedFlags,
        banners: banners,
        contentPages: content,
        settings: settings,
        synced: true,
      );
    } catch (_) {
      // Safe fallback to default enabled flags if backend is unreachable
    }
  }
}

final appConfigProvider =
    NotifierProvider<AppConfigNotifier, AppConfigState>(AppConfigNotifier.new);
