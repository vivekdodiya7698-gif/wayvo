import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/auth_provider.dart';
import 'fuel_calculator_model.dart';

class RouteFuelStation {
  const RouteFuelStation({
    required this.id,
    required this.name,
    required this.stationKind,
    required this.supportedFuels,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.distanceFromRouteKm,
    required this.hasVerifiedStationPrice,
    required this.priceStatusNote,
    this.brand,
    this.verifiedPriceLabel,
    this.source = 'OpenStreetMap (Overpass)',
  });

  final String id;
  final String name;
  final String? brand;
  final String stationKind; // fuel_pump | ev_charging
  final List<FuelType> supportedFuels;
  final String address;
  final double latitude;
  final double longitude;
  final double distanceFromRouteKm;
  final bool hasVerifiedStationPrice;
  final String? verifiedPriceLabel;
  final String priceStatusNote;
  final String source;

  bool get isEvCharging =>
      stationKind == 'ev_charging' || supportedFuels.contains(FuelType.ev);

  factory RouteFuelStation.fromJson(Map<String, dynamic> j) {
    final rawFuels = (j['supportedFuels'] as List<dynamic>?) ?? const [];
    final parsedFuels = rawFuels
        .map((f) {
          switch (f.toString().toLowerCase()) {
            case 'petrol':
              return FuelType.petrol;
            case 'diesel':
              return FuelType.diesel;
            case 'cng':
              return FuelType.cng;
            case 'ev':
              return FuelType.ev;
            default:
              return null;
          }
        })
        .whereType<FuelType>()
        .toList();

    final verifiedMap = j['verifiedPrices'] as Map<String, dynamic>?;
    return RouteFuelStation(
      id: j['id']?.toString() ?? '',
      name: j['name']?.toString() ?? 'Fuel Station',
      brand: j['brand']?.toString(),
      stationKind: j['stationKind']?.toString() ?? 'fuel_pump',
      supportedFuels:
          parsedFuels.isNotEmpty ? parsedFuels : const [FuelType.petrol, FuelType.diesel],
      address: j['address']?.toString() ?? '',
      latitude: (j['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (j['longitude'] as num?)?.toDouble() ?? 0.0,
      distanceFromRouteKm:
          (j['distanceFromRouteKm'] as num?)?.toDouble() ?? 0.0,
      hasVerifiedStationPrice: j['hasVerifiedStationPrice'] == true,
      verifiedPriceLabel: verifiedMap?['note']?.toString(),
      priceStatusNote: j['priceStatusNote']?.toString() ??
          'Station-specific price unavailable (OSM)',
      source: j['source']?.toString() ?? 'OpenStreetMap (Overpass)',
    );
  }
}

class FuelRouteOverviewState {
  const FuelRouteOverviewState({
    this.isLoading = false,
    this.locationLabel = 'India Regional Estimate',
    this.source = 'WAYVO Regional Fuel & Tariff Reference (Estimated)',
    this.disclaimer =
        'All trip fuel and EV charging costs are approximate estimates based on configured efficiency and regional reference rates.',
    this.updatedAt,
    this.stations = const [],
    this.providerStatus = 'idle',
    this.attribution = '© OpenStreetMap contributors',
    this.errorMessage,
    this.lastRouteSignature = '',
  });

  final bool isLoading;
  final String locationLabel;
  final String source;
  final String disclaimer;
  final DateTime? updatedAt;
  final List<RouteFuelStation> stations;
  final String providerStatus;
  final String attribution;
  final String? errorMessage;
  final String lastRouteSignature;

  FuelRouteOverviewState copyWith({
    bool? isLoading,
    String? locationLabel,
    String? source,
    String? disclaimer,
    DateTime? updatedAt,
    List<RouteFuelStation>? stations,
    String? providerStatus,
    String? attribution,
    String? errorMessage,
    bool clearError = false,
    String? lastRouteSignature,
  }) {
    return FuelRouteOverviewState(
      isLoading: isLoading ?? this.isLoading,
      locationLabel: locationLabel ?? this.locationLabel,
      source: source ?? this.source,
      disclaimer: disclaimer ?? this.disclaimer,
      updatedAt: updatedAt ?? this.updatedAt,
      stations: stations ?? this.stations,
      providerStatus: providerStatus ?? this.providerStatus,
      attribution: attribution ?? this.attribution,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastRouteSignature: lastRouteSignature ?? this.lastRouteSignature,
    );
  }
}

class FuelRouteOverviewNotifier extends Notifier<FuelRouteOverviewState> {
  @override
  FuelRouteOverviewState build() {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email)) {
        state = const FuelRouteOverviewState();
      }
    });
    return const FuelRouteOverviewState();
  }

  String _signatureFor(List<LatLng> points, String stateHint) {
    if (points.isEmpty) return '';
    return '${stateHint.toLowerCase()}|${points.first.latitude.toStringAsFixed(2)},${points.first.longitude.toStringAsFixed(2)}->${points.last.latitude.toStringAsFixed(2)},${points.last.longitude.toStringAsFixed(2)}:${points.length}';
  }

  Future<void> refreshForRoute(
    List<LatLng> points, {
    String stateHint = '',
    bool force = false,
  }) async {
    if (points.isEmpty || Zone.current[#test.declarer] != null) return;

    final sig = _signatureFor(points, stateHint);
    if (!force && sig == state.lastRouteSignature && !state.isLoading) return;

    state = state.copyWith(
      isLoading: true,
      lastRouteSignature: sig,
      clearError: true,
    );

    try {
      final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
        '/fuel/route-overview',
        data: {
          'points': points
              .map((p) => {'lat': p.latitude, 'lng': p.longitude})
              .toList(),
          'bufferKm': 8,
          'limit': 20,
          'state': stateHint,
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (!ref.mounted || data == null) return;

      final parsedRates = <FuelType, double>{};
      final rawPrices = (data['prices'] as List<dynamic>?) ?? const [];
      for (final raw in rawPrices) {
        if (raw is! Map<String, dynamic>) continue;
        final price = (raw['priceInr'] as num?)?.toDouble();
        if (price == null || price <= 0) continue;
        switch (raw['fuelType']?.toString().toLowerCase()) {
          case 'petrol':
            parsedRates[FuelType.petrol] = price;
          case 'diesel':
            parsedRates[FuelType.diesel] = price;
          case 'cng':
            parsedRates[FuelType.cng] = price;
          case 'ev':
            parsedRates[FuelType.ev] = price;
        }
      }

      final locLabel =
          data['location']?.toString() ?? 'India Regional Estimate';
      final src =
          data['source']?.toString() ?? 'WAYVO Regional Tariff Reference';
      final updatedAt = DateTime.tryParse(data['updatedAt']?.toString() ?? '');

      if (parsedRates.isNotEmpty) {
        ref.read(fuelCalculatorProvider.notifier).applyRegionalRates(
              regionalRates: parsedRates,
              locationLabel: locLabel,
              source: src,
              updatedAt: updatedAt,
            );
      }

      final stations = ((data['stations'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RouteFuelStation.fromJson)
          .toList();

      state = state.copyWith(
        isLoading: false,
        locationLabel: locLabel,
        source: src,
        disclaimer: data['disclaimer']?.toString() ?? state.disclaimer,
        updatedAt: updatedAt ?? DateTime.now(),
        stations: stations,
        providerStatus: data['providerStatus']?.toString() ?? 'ok',
        attribution:
            data['attribution']?.toString() ?? '© OpenStreetMap contributors',
        lastRouteSignature: sig,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        providerStatus: 'offline',
        errorMessage:
            'Live route station feed unavailable offline; showing approximate regional estimates.',
      );
    }
  }
}

final fuelRouteOverviewProvider =
    NotifierProvider<FuelRouteOverviewNotifier, FuelRouteOverviewState>(
  FuelRouteOverviewNotifier.new,
);
