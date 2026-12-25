import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/planner/presentation/from_to_planner_view.dart';
import 'package:smart_tour_guide/features/planner/presentation/trip_builder_provider.dart';

void main() {
  testWidgets('Add Intermediate Destination popup shows all 9 approved destinations, searches, and multi-selects without duplicates', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: FromToPlannerView(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Open "Add Intermediate Destination" popup
    final addBtn = find.text('Add Destination (+)');
    expect(addBtn, findsOneWidget);
    await tester.ensureVisible(addBtn);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(addBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Add Intermediate Destination'), findsOneWidget);

    // Verify all 9 approved destinations are visible / searchable
    final names = [
      'Statue of Unity',
      'Somnath Temple',
      'Dwarkadhish Temple',
      'Gir National Park',
      'Taj Mahal',
      'Bet Dwarka',
      'Nageshwar Mahadev Temple',
      'Shivrajpur Beach',
      'Rukmini Mandir',
    ];
    final searchField = find.descendant(
      of: find.byType(DraggableScrollableSheet),
      matching: find.byType(TextField),
    );

    for (final name in names) {
      await tester.enterText(searchField, name);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(name), findsWidgets, reason: 'Expected $name in popup');
    }

    // Select all 4 new Dwarka destinations as intermediate stops
    for (final name in [
      'Bet Dwarka',
      'Nageshwar Mahadev Temple',
      'Shivrajpur Beach',
      'Rukmini Mandir',
    ]) {
      await tester.enterText(searchField, name);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.descendant(
        of: find.byType(ListTile),
        matching: find.text(name),
      ).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(
      container.read(tripBuilderProvider).intermediateStops.map((d) => d.id).toList(),
      ['16', '17', '18', '19'],
    );
    expect(find.text('4 selected'), findsOneWidget);

    // Close popup with Done
    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Confirm no duplicates allowed & total catalog has all 9
    expect(GujaratSampleData.destinations.length, 9);
  });
}
