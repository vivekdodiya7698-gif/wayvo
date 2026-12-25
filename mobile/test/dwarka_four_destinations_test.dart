import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/destinations/presentation/destination_details_screen.dart';

void main() {
  test('All 9 approved destinations exist including the 4 new Dwarka region sites', () {
    expect(GujaratSampleData.allowedDestinationIds, {'1', '3', '4', '5', '15', '16', '17', '18', '19'});
    expect(GujaratSampleData.destinations.length, 9);

    final betDwarka = GujaratSampleData.destinations.firstWhere((d) => d.id == '16');
    final nageshwar = GujaratSampleData.destinations.firstWhere((d) => d.id == '17');
    final shivrajpur = GujaratSampleData.destinations.firstWhere((d) => d.id == '18');
    final rukmini = GujaratSampleData.destinations.firstWhere((d) => d.id == '19');

    // Exact Group 1: Bet Dwarka (Images 1, 2, 3)
    expect(betDwarka.imageUrl, 'assets/destinations/bet_dwarka_1_entrance.jpg');
    expect(betDwarka.photoUrls, [
      'assets/destinations/bet_dwarka_1_entrance.jpg',
      'assets/destinations/bet_dwarka_2_facade.jpg',
      'assets/destinations/bet_dwarka_3_route_map.jpg',
    ]);

    // Exact Group 2: Nageshwar Mahadev Temple (Images 4, 5, 6)
    expect(nageshwar.imageUrl, 'assets/destinations/nageshwar_1_statue.jpg');
    expect(nageshwar.photoUrls, [
      'assets/destinations/nageshwar_1_statue.jpg',
      'assets/destinations/nageshwar_2_jyotirlinga.jpg',
      'assets/destinations/nageshwar_3_temple.jpg',
    ]);

    // Exact Group 3: Shivrajpur Beach (Images 7, 8)
    expect(shivrajpur.imageUrl, 'assets/destinations/shivrajpur_1_aerial.jpg');
    expect(shivrajpur.photoUrls, [
      'assets/destinations/shivrajpur_1_aerial.jpg',
      'assets/destinations/shivrajpur_2_activities.jpg',
    ]);
    expect(shivrajpur.category, 'Beaches');
    expect(shivrajpur.adultPriceInr, 30);

    // Exact Group 4: Rukmini Mandir (Images 9, 10, 11)
    expect(rukmini.imageUrl, 'assets/destinations/rukmini_1_exterior.jpg');
    expect(rukmini.photoUrls, [
      'assets/destinations/rukmini_1_exterior.jpg',
      'assets/destinations/rukmini_2_view.jpg',
      'assets/destinations/rukmini_3_deity.jpg',
    ]);

    // Zero cross-destination leakage and zero Taj Mahal fallback URL
    for (final d in [betDwarka, nageshwar, shivrajpur, rukmini]) {
      expect(d.photoUrls.any((u) => u.contains('1524492412937')), isFalse);
      expect(d.imageUrl.contains('1524492412937'), isFalse);
    }
    for (final other in GujaratSampleData.destinations.where((d) => d.id != '16')) {
      expect(other.photoUrls.any((u) => u.contains('bet_dwarka_')), isFalse);
    }
    for (final other in GujaratSampleData.destinations.where((d) => d.id != '17')) {
      expect(other.photoUrls.any((u) => u.contains('nageshwar_')), isFalse);
    }
    for (final other in GujaratSampleData.destinations.where((d) => d.id != '18')) {
      expect(other.photoUrls.any((u) => u.contains('shivrajpur_')), isFalse);
    }
    for (final other in GujaratSampleData.destinations.where((d) => d.id != '19')) {
      expect(other.photoUrls.any((u) => u.contains('rukmini_')), isFalse);
    }
    // Rukmini Mandir must never use Dwarkadhish Temple images
    expect(rukmini.photoUrls.any((u) => u.contains('/dwarka_')), isFalse);
  });

  testWidgets('DestinationDetailsScreen renders all 4 new Dwarka destinations and nearby links', (tester) async {
    for (final entry in {
      '16': 'Bet Dwarka',
      '17': 'Nageshwar Mahadev Temple',
      '18': 'Shivrajpur Beach',
      '19': 'Rukmini Mandir',
    }.entries) {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(
            theme: AppTheme.light,
            home: DestinationDetailsScreen(destinationId: entry.key),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsWidgets);
      expect(find.text('Nearby Attractions'), findsOneWidget);
    }
  });
}
