import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:url_launcher/url_launcher.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/auth_provider.dart';
import '../presentation/tour_provider.dart';

class LiveShareState {
  const LiveShareState({
    this.isSharing = false,
    this.isConnecting = false,
    this.shareToken,
    this.trackingUrl,
    this.expiresAt,
    this.lastUpdatedAt,
    this.lastBroadcastLatLng,
    this.errorMessage,
  });

  final bool isSharing;
  final bool isConnecting;
  final String? shareToken;
  final String? trackingUrl;
  final DateTime? expiresAt;
  final DateTime? lastUpdatedAt;
  final LatLng? lastBroadcastLatLng;
  final String? errorMessage;

  LiveShareState copyWith({
    bool? isSharing,
    bool? isConnecting,
    String? shareToken,
    String? trackingUrl,
    DateTime? expiresAt,
    DateTime? lastUpdatedAt,
    LatLng? lastBroadcastLatLng,
    String? errorMessage,
    bool clearSession = false,
    bool clearError = false,
  }) {
    if (clearSession) {
      return LiveShareState(
        isSharing: false,
        isConnecting: false,
        errorMessage: clearError ? null : errorMessage,
      );
    }
    return LiveShareState(
      isSharing: isSharing ?? this.isSharing,
      isConnecting: isConnecting ?? this.isConnecting,
      shareToken: shareToken ?? this.shareToken,
      trackingUrl: trackingUrl ?? this.trackingUrl,
      expiresAt: expiresAt ?? this.expiresAt,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      lastBroadcastLatLng: lastBroadcastLatLng ?? this.lastBroadcastLatLng,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class LiveSharingNotifier extends Notifier<LiveShareState> {
  io.Socket? _socket;

  @override
  LiveShareState build() {
    ref.onDispose(() {
      _socket?.dispose();
      _socket = null;
    });

    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email)) {
        _socket?.dispose();
        _socket = null;
        state = const LiveShareState();
      }
    });

    // Automatically broadcast GPS location updates when sharing is active.
    ref.listen(gpsProvider, (prev, next) {
      if (state.isSharing &&
          state.shareToken != null &&
          next.hasCoordinates &&
          next.position != prev?.position) {
        broadcastLocation(
          latitude: next.position!.latitude,
          longitude: next.position!.longitude,
          speedKmh: next.speedKmh,
          accuracyM: next.accuracyMeters,
        );
      }
    });

    return const LiveShareState();
  }

  String get _socketBaseUrl {
    final api = ApiClient.instance.dio.options.baseUrl;
    return api.replaceFirst(RegExp(r'/api/?$'), '');
  }

  Future<bool> startSharing({int expiresInHours = 4}) async {
    state = state.copyWith(isConnecting: true, clearError: true);

    final gps = await ref.read(gpsProvider.notifier).refreshCurrentLocation();
    final tour = ref.read(tourSessionProvider).activeTour;
    final user = ref.read(authProvider).user;

    final pos = gps.position ?? tour?.startLatLng;
    if (pos == null) {
      state = state.copyWith(
        isConnecting: false,
        errorMessage: gps.message ?? 'Current GPS location is unavailable for sharing.',
      );
      return false;
    }
    final lat = pos.latitude;
    final lng = pos.longitude;

    try {
      final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
        '/tracking/start',
        data: {
          'tripId': tour?.id,
          'tripTitle': tour?.title ?? 'WAYVO Live Trip',
          'sharerName': user.name,
          'expiresInHours': expiresInHours,
          'latitude': lat,
          'longitude': lng,
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw Exception('Invalid tracking response');
      }

      final token = data['shareToken']?.toString() ?? '';
      final url = data['trackingUrl']?.toString() ?? '$_socketBaseUrl/track/$token';
      final expiresAt = DateTime.tryParse(data['expiresAt']?.toString() ?? '') ??
          DateTime.now().add(Duration(hours: expiresInHours));

      await _connectSocket(token);
      await ref.read(gpsProvider.notifier).startLiveTracking();

      state = LiveShareState(
        isSharing: true,
        isConnecting: false,
        shareToken: token,
        trackingUrl: url,
        expiresAt: expiresAt,
        lastUpdatedAt: DateTime.now(),
        lastBroadcastLatLng: LatLng(lat, lng),
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isConnecting: false,
        errorMessage: 'Start backend server to share live GPS over Socket.IO ($e)',
      );
      return false;
    }
  }

  Future<void> _connectSocket(String token) async {
    _socket?.dispose();
    final jwtToken = await ApiClient.instance.readToken();
    final socket = io.io(
      _socketBaseUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setAuth({if (jwtToken != null && jwtToken.isNotEmpty) 'token': jwtToken})
          .disableAutoConnect()
          .build(),
    );
    socket.onConnect((_) {
      socket.emit('tracking:join', token);
    });
    socket.connect();
    _socket = socket;
  }

  Future<void> broadcastLocation({
    required double latitude,
    required double longitude,
    double? speedKmh,
    double? accuracyM,
  }) async {
    final token = state.shareToken;
    if (!state.isSharing || token == null) return;

    if (_socket?.connected == true) {
      _socket!.emit('tracking:update', {
        'shareToken': token,
        'latitude': latitude,
        'longitude': longitude,
        'speedKmh': speedKmh,
        'accuracyM': accuracyM,
      });
    } else {
      try {
        await ApiClient.instance.dio.post<void>(
          '/tracking/$token/location',
          data: {
            'latitude': latitude,
            'longitude': longitude,
            'speedKmh': speedKmh,
            'accuracyM': accuracyM,
          },
        );
      } catch (_) {}
    }

    state = state.copyWith(
      lastUpdatedAt: DateTime.now(),
      lastBroadcastLatLng: LatLng(latitude, longitude),
    );
  }

  Future<void> stopSharing() async {
    final token = state.shareToken;
    if (token != null) {
      if (_socket?.connected == true) {
        _socket!.emit('tracking:stop', token);
      }
      try {
        await ApiClient.instance.dio.post<void>('/tracking/$token/stop');
      } catch (_) {}
    }
    _socket?.dispose();
    _socket = null;
    await ref.read(gpsProvider.notifier).stopLiveTracking();
    state = state.copyWith(clearSession: true, clearError: true);
  }

  String buildShareMessage() {
    final url = state.trackingUrl ?? '';
    final tourTitle = ref.read(tourSessionProvider).activeTour?.title ?? 'my trip';
    return 'Track $tourTitle live on WAYVO (OpenStreetMap): $url';
  }

  Future<bool> shareViaWhatsApp() async {
    if (state.trackingUrl == null) return false;
    final text = Uri.encodeComponent(buildShareMessage());
    final waUri = Uri.parse('https://wa.me/?text=$text');
    if (await canLaunchUrl(waUri)) {
      return launchUrl(waUri, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  Future<void> shareViaSystem() async {
    if (state.trackingUrl == null) return;
    await SharePlus.instance.share(
      ShareParams(
        text: buildShareMessage(),
        subject: 'WAYVO Live Trip Tracking',
      ),
    );
  }
}

final liveSharingProvider =
    NotifierProvider<LiveSharingNotifier, LiveShareState>(
  LiveSharingNotifier.new,
);
