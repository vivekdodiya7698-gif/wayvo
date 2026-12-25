import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/features/destinations/data/gujarat_sample_data.dart';
import 'package:smart_tour_guide/features/destinations/presentation/destination_details_screen.dart';

void main() {
  test('Gir National Park uses both uploaded Gir photos exclusively as cover and gallery', () {
    final gir = GujaratSampleData.destinations.firstWhere((d) => d.id == '5');
    expect(gir.imageUrl, 'assets/destinations/gir_1_lion.jpg');
    expect(
      gir.photoUrls,
      [
        'assets/destinations/gir_1_lion.jpg',
        'assets/destinations/gir_2_safari.jpg',
      ],
    );
    expect(gir.photos.first.isPrimary, isTrue);
    expect(gir.photos.first.caption, contains('Asiatic Lion'));
    expect(gir.photos[1].caption, contains('Safari Jeep'));

    // Ensure Gir photos do not leak into any other destination
    for (final other in GujaratSampleData.destinations.where((d) => d.id != '5')) {
      expect(other.photoUrls.any((u) => u.contains('gir_')), isFalse);
    }
  });

  test('Dwarkadhish Temple uses only verified Dwarka photos with no Taj Mahal URL', () {
    final dwarka = GujaratSampleData.destinations.firstWhere((d) => d.id == '4');
    expect(dwarka.imageUrl, 'assets/destinations/dwarka_1_temple.jpg');
    expect(
      dwarka.photoUrls,
      [
        'assets/destinations/dwarka_1_temple.jpg',
        'assets/destinations/dwarka_2_sudarshan_setu_aerial.jpg',
        'assets/destinations/dwarka_3_deity.jpg',
        'assets/destinations/dwarka_4_sudarshan_setu_road.jpg',
      ],
    );
    expect(dwarka.imageUrl.contains('1524492412937'), isFalse);
    expect(dwarka.photoUrls.any((u) => u.contains('1524492412937')), isFalse);
    expect(dwarka.photos.first.isPrimary, isTrue);
    expect(dwarka.photos.every((p) => p.photoUrl.startsWith('assets/destinations/dwarka_')), isTrue);

    // Ensure Dwarkadhish Temple photos do not leak into any other destination
    for (final other in GujaratSampleData.destinations.where((d) => d.id != '4')) {
      expect(other.photoUrls.any((u) => u.contains('/dwarka_')), isFalse);
    }
  });

  testWidgets('DestinationDetailsScreen renders Gir and Dwarka galleries cleanly', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const DestinationDetailsScreen(destinationId: '5'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gir National Park'), findsWidgets);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        child: MaterialApp(
          theme: AppTheme.light,
          home: const DestinationDetailsScreen(destinationId: '4'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dwarkadhish Temple'), findsWidgets);
  });
}
