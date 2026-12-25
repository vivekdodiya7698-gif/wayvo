import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../presentation/tour_provider.dart';

enum FuelType {
  petrol('Petrol', 'Litre', 'L', 16.0, 104.0),
  diesel('Diesel', 'Litre', 'L', 20.0, 92.0),
  cng('CNG', 'Kg', 'kg', 24.0, 78.0),
  ev('EV Charging', 'kWh', 'kWh', 7.0, 10.0);

  const FuelType(
    this.label,
    this.unitFull,
    this.unit,
    this.defaultMileage,
    this.defaultRateInr,
  );

  final String label;
  final String unitFull;
  final String unit;
  final double defaultMileage;
  final double defaultRateInr;

  String get priceUnitLabel => '₹/$unitFull';
  String get efficiencyUnitLabel => 'km/$unit';
}

class FuelTypeComparisonEntry {
  const FuelTypeComparisonEntry({
    required this.fuelType,
    required this.pricePerUnitInr,
    required this.efficiency,
    required this.estimatedConsumption,
    required this.totalCostInr,
    required this.isSelected,
  });

  final FuelType fuelType;
  final double pricePerUnitInr;
  final double efficiency;
  final double estimatedConsumption;
  final double totalCostInr;
  final bool isSelected;
}

class FuelCalculatorState {
  const FuelCalculatorState({
    this.fuelType = FuelType.petrol,
    double? mileage,
    double? fuelRateInr,
    this.customEfficiencies,
    this.customRatesInr,
    this.passengerCount = 2,
    this.rateLocationLabel = 'Regional Benchmark Reference',
    this.rateSource = 'WAYVO Regional Tariff Reference (Estimated)',
    this.ratesUpdatedAt,
    this.isRegionalRatesSynced = false,
  })  : _mileageOverride = mileage,
        _rateOverride = fuelRateInr;

  final FuelType fuelType;
  final double? _mileageOverride;
  final double? _rateOverride;
  final Map<FuelType, double>? customEfficiencies;
  final Map<FuelType, double>? customRatesInr;
  final int passengerCount;
  final String rateLocationLabel;
  final String rateSource;
  final DateTime? ratesUpdatedAt;
  final bool isRegionalRatesSynced;

  Map<FuelType, double> get efficiencies =>
      {for (final t in FuelType.values) t: efficiencyFor(t)};

  Map<FuelType, double> get ratesInr =>
      {for (final t in FuelType.values) t: rateFor(t)};

  double efficiencyFor(FuelType type) {
    final mapVal = customEfficiencies?[type];
    if (mapVal != null) return mapVal;
    if (type == fuelType && _mileageOverride != null) return _mileageOverride;
    return type.defaultMileage;
  }

  double rateFor(FuelType type) {
    final mapVal = customRatesInr?[type];
    if (mapVal != null) return mapVal;
    if (type == fuelType && _rateOverride != null) return _rateOverride;
    return type.defaultRateInr;
  }

  /// Selected vehicle's configured mileage/efficiency.
  double get mileage => efficiencyFor(fuelType);

  /// Selected vehicle's configured fuel/energy rate.
  double get fuelRateInr => rateFor(fuelType);

  double consumptionFor(FuelType type, double totalRoadDistanceKm) {
    final eff = efficiencyFor(type);
    if (eff <= 0 || totalRoadDistanceKm <= 0) return 0.0;
    return totalRoadDistanceKm / eff;
  }

  double costFor(FuelType type, double totalRoadDistanceKm) {
    return consumptionFor(type, totalRoadDistanceKm) * rateFor(type);
  }

  /// Fuel Required = Total Road Distance / Vehicle Mileage (selected vehicle)
  double fuelRequired(double totalRoadDistanceKm) =>
      consumptionFor(fuelType, totalRoadDistanceKm);

  /// Fuel Expense = Fuel Required × Fuel Rate (selected vehicle)
  double fuelExpenseInr(double totalRoadDistanceKm) =>
      costFor(fuelType, totalRoadDistanceKm);

  double costPerKm(double totalRoadDistanceKm) {
    if (totalRoadDistanceKm <= 0) return 0.0;
    return fuelExpenseInr(totalRoadDistanceKm) / totalRoadDistanceKm;
  }

  double costPerPassenger(double totalRoadDistanceKm) {
    final passengers = passengerCount < 1 ? 1 : passengerCount;
    return fuelExpenseInr(totalRoadDistanceKm) / passengers;
  }

  List<FuelTypeComparisonEntry> compareAll(double totalRoadDistanceKm) {
    return [
      for (final t in FuelType.values)
        FuelTypeComparisonEntry(
          fuelType: t,
          pricePerUnitInr: rateFor(t),
          efficiency: efficiencyFor(t),
          estimatedConsumption: consumptionFor(t, totalRoadDistanceKm),
          totalCostInr: costFor(t, totalRoadDistanceKm),
          isSelected: t == fuelType,
        ),
    ];
  }

  FuelCalculatorState copyWith({
    FuelType? fuelType,
    double? mileage,
    double? fuelRateInr,
    Map<FuelType, double>? efficiencies,
    Map<FuelType, double>? ratesInr,
    int? passengerCount,
    String? rateLocationLabel,
    String? rateSource,
    DateTime? ratesUpdatedAt,
    bool? isRegionalRatesSynced,
  }) {
    return FuelCalculatorState(
      fuelType: fuelType ?? this.fuelType,
      mileage: mileage ?? _mileageOverride,
      fuelRateInr: fuelRateInr ?? _rateOverride,
      customEfficiencies: efficiencies ?? this.efficiencies,
      customRatesInr: ratesInr ?? this.ratesInr,
      passengerCount: passengerCount ?? this.passengerCount,
      rateLocationLabel: rateLocationLabel ?? this.rateLocationLabel,
      rateSource: rateSource ?? this.rateSource,
      ratesUpdatedAt: ratesUpdatedAt ?? this.ratesUpdatedAt,
      isRegionalRatesSynced:
          isRegionalRatesSynced ?? this.isRegionalRatesSynced,
    );
  }
}

class FuelCalculatorNotifier extends Notifier<FuelCalculatorState> {
  final Set<FuelType> _userEditedRates = <FuelType>{};

  @override
  FuelCalculatorState build() => const FuelCalculatorState();

  void setFuelType(FuelType type) {
    state = state.copyWith(fuelType: type);
  }

  void setEfficiencyFor(FuelType type, double value) {
    if (value <= 0) return;
    final next = Map<FuelType, double>.from(state.efficiencies)..[type] = value;
    state = state.copyWith(efficiencies: next);
  }

  void setMileage(double value) => setEfficiencyFor(state.fuelType, value);

  void setRateFor(FuelType type, double value) {
    if (value < 0) return;
    _userEditedRates.add(type);
    final next = Map<FuelType, double>.from(state.ratesInr)..[type] = value;
    state = state.copyWith(ratesInr: next);
  }

  void setFuelRate(double value) => setRateFor(state.fuelType, value);

  void setPassengerCount(int count) {
    if (count >= 1) {
      state = state.copyWith(passengerCount: count);
    }
  }

  void applyRegionalRates({
    required Map<FuelType, double> regionalRates,
    required String locationLabel,
    required String source,
    DateTime? updatedAt,
  }) {
    final nextRates = Map<FuelType, double>.from(state.ratesInr);
    for (final entry in regionalRates.entries) {
      if (!_userEditedRates.contains(entry.key) && entry.value > 0) {
        nextRates[entry.key] = entry.value;
      }
    }
    state = state.copyWith(
      ratesInr: nextRates,
      rateLocationLabel: locationLabel,
      rateSource: source,
      ratesUpdatedAt: updatedAt ?? DateTime.now(),
      isRegionalRatesSynced: true,
    );
  }
}

final fuelCalculatorProvider =
    NotifierProvider<FuelCalculatorNotifier, FuelCalculatorState>(
  FuelCalculatorNotifier.new,
);

/// Reactive summary linked to the active tour's OSRM road distance.
final activeTourFuelSummaryProvider = Provider<ActiveTourFuelSummary>((ref) {
  final calc = ref.watch(fuelCalculatorProvider);
  final activeTour = ref.watch(tourSessionProvider).activeTour;
  final distanceKm = activeTour?.totalKm ?? 0.0;

  return ActiveTourFuelSummary(
    config: calc,
    distanceKm: distanceKm,
    fuelRequired: calc.fuelRequired(distanceKm),
    fuelExpenseInr: calc.fuelExpenseInr(distanceKm),
    costPerKm: calc.costPerKm(distanceKm),
    costPerPassenger: calc.costPerPassenger(distanceKm),
    isOsrmDistance: activeTour?.isOsrmRoute ?? false,
    comparisons: calc.compareAll(distanceKm),
  );
});

class ActiveTourFuelSummary {
  const ActiveTourFuelSummary({
    required this.config,
    required this.distanceKm,
    required this.fuelRequired,
    required this.fuelExpenseInr,
    required this.costPerKm,
    required this.costPerPassenger,
    required this.isOsrmDistance,
    required this.comparisons,
  });

  final FuelCalculatorState config;
  final double distanceKm;
  final double fuelRequired;
  final double fuelExpenseInr;
  final double costPerKm;
  final double costPerPassenger;
  final bool isOsrmDistance;
  final List<FuelTypeComparisonEntry> comparisons;
}
