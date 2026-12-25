import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/weather/data/weather_model.dart';

/// Handles deduplicated local notifications for severe weather alerts,
/// approaching destinations, destination check-ins, and route changes.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Set<String> _sentKeys = <String>{};
  bool _initialized = false;
  int _nextId = 100;

  static const String _weatherChannelId = 'wayvo_weather_alerts';
  static const String _navChannelId = 'wayvo_navigation_events';

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );
      await _plugin.initialize(settings: settings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
    } catch (_) {
      // Safe no-op inside unit/widget tests or unsupported hosts.
    }
  }

  void clearSessionHistory() => _sentKeys.clear();

  bool hasSentKey(String key) => _sentKeys.contains(key);

  Future<bool> notifyWeatherAlert(
    SmartWeatherAlert alert, {
    bool notificationsEnabled = true,
  }) async {
    if (!notificationsEnabled) return false;
    final key = 'weather:${alert.id}:${alert.severity.name}';
    if (_sentKeys.contains(key)) return false;
    _sentKeys.add(key);

    await _show(
      channelId: _weatherChannelId,
      channelName: 'Weather Alerts',
      title: '${alert.severityLabel} Weather Alert • ${alert.placeName}',
      body: '${alert.title}: ${alert.message}',
      highPriority: alert.severity != AlertSeverity.informational,
    );
    return true;
  }

  Future<bool> notifyApproachingDestination({
    required String stopId,
    required String placeName,
    required double distanceMeters,
    bool notificationsEnabled = true,
  }) async {
    if (!notificationsEnabled) return false;
    final key = 'approaching:$stopId';
    if (_sentKeys.contains(key)) return false;
    _sentKeys.add(key);

    final distLabel = distanceMeters >= 1000
        ? '${(distanceMeters / 1000).toStringAsFixed(1)} km'
        : '${distanceMeters.round()} m';
    await _show(
      channelId: _navChannelId,
      channelName: 'Trip & Navigation Updates',
      title: 'Approaching $placeName',
      body: 'You are about $distLabel away from your next stop.',
      highPriority: true,
    );
    return true;
  }

  Future<bool> notifyDestinationVisited({
    required String stopId,
    required String placeName,
    bool notificationsEnabled = true,
  }) async {
    if (!notificationsEnabled) return false;
    final key = 'visited:$stopId';
    if (_sentKeys.contains(key)) return false;
    _sentKeys.add(key);

    await _show(
      channelId: _navChannelId,
      channelName: 'Trip & Navigation Updates',
      title: 'Arrived at $placeName',
      body: 'Marked as visited! Advancing to your next destination.',
      highPriority: true,
    );
    return true;
  }

  Future<bool> notifyRouteChanged({
    required String reason,
    required double remainingKm,
    bool notificationsEnabled = true,
  }) async {
    if (!notificationsEnabled) return false;
    // Allow new route-change notifications per minute bucket + reason
    final minuteBucket = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    final key = 'reroute:$reason:$minuteBucket';
    if (_sentKeys.contains(key)) return false;
    _sentKeys.add(key);

    await _show(
      channelId: _navChannelId,
      channelName: 'Trip & Navigation Updates',
      title: 'Route Updated',
      body: '$reason • Remaining ${remainingKm.toStringAsFixed(1)} km.',
      highPriority: false,
    );
    return true;
  }

  Future<void> _show({
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required bool highPriority,
  }) async {
    await initialize();
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          importance: highPriority ? Importance.high : Importance.defaultImportance,
          priority: highPriority ? Priority.high : Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
        ),
      );
      await _plugin.show(
        id: _nextId++,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (_) {
      // Safe no-op in headless/test runs.
    }
  }
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService.instance,
);
