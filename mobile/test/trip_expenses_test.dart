import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/features/auth/presentation/auth_provider.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/planner/data/tour_model.dart';
import 'package:smart_tour_guide/features/planner/data/trip_expense_model.dart';
import 'package:smart_tour_guide/features/planner/data/trip_expense_service.dart';
import 'package:smart_tour_guide/features/planner/presentation/trip_expense_widgets.dart';

Tour _sampleTour(String id, {double estimatedFuel = 1800}) {
  final dest = GujaratSampleData.destinations.first;
  return Tour(
    id: id,
    title: 'Sample Trip $id',
    dateLabel: 'Today · 1 Day',
    status: TourStatus.active,
    totalKm: 220,
    totalMinutes: 240,
    totalDays: 1,
    travellersCount: 2,
    estimatedFuelCostInr: estimatedFuel,
    stops: [
      TourStop(
        id: 'stop_$id',
        destination: dest,
        seq: 1,
        dayNo: 1,
        etaLabel: 'Day 1 · 10:00 AM',
        driveKmFromPrev: 220,
        driveMinutesFromPrev: 240,
      ),
    ],
  );
}

void main() {
  group('WAYVO Trip Expenses Tracker', () {
    test('provides all 12 required expense categories', () {
      final keys = ExpenseCategoryItem.defaults.map((c) => c.key).toList();
      expect(keys, hasLength(12));
      expect(
        keys,
        containsAll([
          'petrol',
          'diesel',
          'cng',
          'ev_charging',
          'food_drinks',
          'hotel',
          'toll',
          'parking',
          'vehicle_maintenance',
          'shopping',
          'tickets',
          'other',
        ]),
      );
    });

    test('computes per-trip summaries, edit/delete totals, estimated-vs-actual, and multi-traveler splits', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final trip1 = _sampleTour('t1', estimatedFuel: 2000);
      final trip2 = _sampleTour('t2', estimatedFuel: 1000);
      final notifier = container.read(tripExpensesProvider.notifier);

      final fuelExp = await notifier.addExpense(
        trip1,
        TripExpense(
          id: '',
          tripKey: 't1',
          category: 'petrol',
          title: 'HP Pump Refill',
          amount: 2500,
          spentAt: DateTime(2026, 12, 21, 10, 0),
          paymentMethod: 'UPI',
          paidBy: 'Aarav',
          isShared: true,
          splitType: SplitType.equal,
          splits: const [
            ExpenseSplitShare(participant: 'Aarav', amountOwed: 1250),
            ExpenseSplitShare(participant: 'Diya', amountOwed: 1250),
          ],
          locationName: 'Vadodara Highway',
        ),
      );
      await notifier.addExpense(
        trip1,
        TripExpense(
          id: '',
          tripKey: 't1',
          category: 'food_drinks',
          title: 'Lunch Thali',
          amount: 1500,
          spentAt: DateTime(2026, 12, 21, 13, 30),
          paymentMethod: 'Cash',
          paidBy: 'Diya',
          isShared: true,
          splitType: SplitType.custom,
          splits: const [
            ExpenseSplitShare(participant: 'Aarav', amountOwed: 750),
            ExpenseSplitShare(participant: 'Diya', amountOwed: 750),
          ],
        ),
      );
      await notifier.addExpense(
        trip1,
        TripExpense(
          id: '',
          tripKey: 't1',
          category: 'hotel',
          title: 'Night Stay',
          amount: 3000,
          spentAt: DateTime(2026, 12, 21, 20, 0),
        ),
      );
      await notifier.addExpense(
        trip1,
        TripExpense(
          id: '',
          tripKey: 't1',
          category: 'toll',
          title: 'Expressway Toll',
          amount: 500,
          spentAt: DateTime(2026, 12, 21, 9, 15),
          paymentMethod: 'FASTag',
        ),
      );
      final ticketExp = await notifier.addExpense(
        trip1,
        TripExpense(
          id: '',
          tripKey: 't1',
          category: 'tickets',
          title: 'Museum Entry',
          amount: 1000,
          spentAt: DateTime(2026, 12, 21, 15, 0),
        ),
      );

      // Trip 2 must remain independent
      expect(container.read(tripExpensesProvider).expensesFor(trip2), isEmpty);

      final list1 = container.read(tripExpensesProvider).expensesFor(trip1);
      final s1 = TripExpenseSummary.compute(list1);
      expect(s1.totalExpenses, 8500);
      expect(s1.fuelAndChargingTotal, 2500);
      expect(s1.foodTotal, 1500);
      expect(s1.hotelTotal, 3000);
      expect(s1.tollAndParkingTotal, 500);
      expect(s1.otherTotal, 1000);
      expect(s1.hasSharedExpenses, isTrue);
      expect(s1.transfers, hasLength(1));
      expect(s1.transfers.first.from, 'Diya');
      expect(s1.transfers.first.to, 'Aarav');
      expect(s1.transfers.first.amount, 500);

      // Estimated vs Actual keeps estimated fuel separate from actual spending
      final cmp = EstimatedVsActualComparison(
        estimatedFuelCostInr: trip1.estimatedFuelCostInr!,
        actualFuelExpensesInr: s1.fuelAndChargingTotal,
        actualOtherExpensesInr: s1.totalExpenses - s1.fuelAndChargingTotal,
        actualTotalSpendingInr: s1.totalExpenses,
      );
      expect(cmp.estimatedFuelCostInr, 2000);
      expect(cmp.actualFuelExpensesInr, 2500);
      expect(cmp.actualOtherExpensesInr, 6000);
      expect(cmp.fuelDifferenceInr, 500);

      // Edit fuel expense -> totals recalculate automatically
      await notifier.updateExpense(trip1, fuelExp.copyWith(amount: 2200));
      final sEdited = TripExpenseSummary.compute(
        container.read(tripExpensesProvider).expensesFor(trip1),
      );
      expect(sEdited.fuelAndChargingTotal, 2200);
      expect(sEdited.totalExpenses, 8200);

      // Delete ticket expense -> totals recalculate automatically
      await notifier.deleteExpense(trip1, ticketExp.id);
      final sDeleted = TripExpenseSummary.compute(
        container.read(tripExpensesProvider).expensesFor(trip1),
      );
      expect(sDeleted.otherTotal, 0);
      expect(sDeleted.totalExpenses, 7200);

      // Account switch / logout clears expenses for strict user isolation
      container.read(authProvider.notifier).login(
            email: 'second.user@example.com',
            name: 'Second User',
          );
      expect(container.read(tripExpensesProvider).expensesFor(trip1), isEmpty);
    });

    testWidgets('TripExpenseTrackerCard renders summary, estimated vs actual, breakdown & filters', (tester) async {
      final tour = _sampleTour('widget_trip', estimatedFuel: 1500);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(tripExpensesProvider.notifier).addExpense(
            tour,
            TripExpense(
              id: 'w1',
              tripKey: tour.id,
              category: 'ev_charging',
              title: 'Fast Charger Top-up',
              amount: 900,
              spentAt: DateTime(2026, 12, 21, 11, 0),
              paymentMethod: 'UPI',
              locationName: 'Bharuch',
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: TripExpenseTrackerCard(tour: tour),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trip Expense Summary'), findsOneWidget);
      expect(find.text('Total Expenses: ₹900'), findsOneWidget);
      expect(find.text('Estimated vs Actual Cost'), findsOneWidget);
      expect(find.text('Fast Charger Top-up'), findsOneWidget);
      expect(find.text('Category Breakdown'), findsOneWidget);
      expect(find.text('Add Expense'), findsOneWidget);
    });
  });
}
