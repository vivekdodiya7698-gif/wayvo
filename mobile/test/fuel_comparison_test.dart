import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/features/planner/data/fuel_calculator_model.dart';
import 'package:smart_tour_guide/features/planner/presentation/fuel_comparison_section.dart';

void main() {
  test('FuelCalculatorState compares all 4 fuel types simultaneously with independent efficiencies', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(fuelCalculatorProvider.notifier);
    // Configure distinct efficiencies & regional rates
    notifier.setEfficiencyFor(FuelType.petrol, 16.0);
    notifier.setEfficiencyFor(FuelType.diesel, 22.0);
    notifier.setEfficiencyFor(FuelType.cng, 25.0);
    notifier.setEfficiencyFor(FuelType.ev, 8.0);
    notifier.applyRegionalRates(
      regionalRates: const {
        FuelType.petrol: 95.0,
        FuelType.diesel: 90.0,
        FuelType.cng: 75.0,
        FuelType.ev: 12.0,
      },
      locationLabel: 'Gujarat Corridor',
      source: 'Regional Benchmark Reference',
      updatedAt: DateTime(2026, 12, 21, 11, 30),
    );
    notifier.setFuelType(FuelType.cng);

    final calc = container.read(fuelCalculatorProvider);
    final comparisons = calc.compareAll(400.0);
    expect(comparisons.length, 4);

    final petrol = comparisons.firstWhere((e) => e.fuelType == FuelType.petrol);
    final diesel = comparisons.firstWhere((e) => e.fuelType == FuelType.diesel);
    final cng = comparisons.firstWhere((e) => e.fuelType == FuelType.cng);
    final ev = comparisons.firstWhere((e) => e.fuelType == FuelType.ev);

    // Consumption = 400 / eff, Cost = consumption * price
    expect(petrol.estimatedConsumption, closeTo(25.0, 0.01));
    expect(petrol.totalCostInr, closeTo(2375.0, 0.1));
    expect(diesel.estimatedConsumption, closeTo(400 / 22.0, 0.01));
    expect(cng.estimatedConsumption, closeTo(16.0, 0.01));
    expect(cng.totalCostInr, closeTo(1200.0, 0.1));
    expect(cng.isSelected, isTrue);
    expect(petrol.isSelected, isFalse);
    expect(ev.estimatedConsumption, closeTo(50.0, 0.01));
    expect(ev.totalCostInr, closeTo(600.0, 0.1));
  });

  testWidgets('FuelComparisonSection displays all 4 fuel rows, selected highlight, mileage edit & route stations', (
    tester,
  ) async {
    final cfg = FuelCalculatorState(
      fuelType: FuelType.diesel,
      rateLocationLabel: 'Gujarat (Ekta Nagar / Somnath)',
      rateSource: 'WAYVO Regional Tariff Reference',
      ratesUpdatedAt: DateTime(2026, 12, 21, 11, 30),
    );
    final summary = ActiveTourFuelSummary(
      config: cfg,
      distanceKm: 320.0,
      fuelRequired: cfg.fuelRequired(320.0),
      fuelExpenseInr: cfg.fuelExpenseInr(320.0),
      costPerKm: cfg.costPerKm(320.0),
      costPerPassenger: cfg.costPerPassenger(320.0),
      isOsrmDistance: true,
      comparisons: cfg.compareAll(320.0),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: FuelComparisonSection(
                summary: summary,
                routePoints: const [
                  LatLng(23.0225, 72.5714),
                  LatLng(21.8380, 73.7191),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Estimated Trip Cost Comparison'), findsOneWidget);
    expect(find.text('Selected: Diesel'), findsOneWidget);
    expect(find.text('Selected Vehicle'), findsOneWidget);
    expect(find.text('Petrol'), findsOneWidget);
    expect(find.text('Diesel'), findsOneWidget);
    expect(find.text('CNG'), findsOneWidget);
    expect(find.text('EV Charging'), findsWidgets);
    expect(find.text('Fuel & EV Stations Along Route'), findsOneWidget);
    expect(find.textContaining('Approximate estimates'), findsOneWidget);
  });
}
