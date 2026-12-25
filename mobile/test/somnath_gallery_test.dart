import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/services/location_image_service.dart';
import 'package:smart_tour_guide/core/widgets/destination_photo.dart';

void main() {
  group('WAYVO Somnath Temple Auto-Sliding Image Gallery', () {
    testWidgets(
      'starts on image 1, auto-slides every 5s in an infinite 1->2->3->1 loop, pauses on interaction, and preserves non-Somnath galleries',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      DestinationPhotoGallery(
                        locationName: 'Somnath Temple',
                        city: 'Somnath',
                        state: 'Gujarat',
                        destinationId: '3',
                        height: 230,
                      ),
                      DestinationPhotoGallery(
                        locationName: 'Statue of Unity',
                        city: 'Ekta Nagar',
                        state: 'Gujarat',
                        destinationId: '1',
                        height: 230,
                      ),
                      DestinationPhotoGallery(
                        locationName: 'Taj Mahal',
                        city: 'Agra',
                        state: 'Uttar Pradesh',
                        destinationId: '15',
                        initialImages: [
                          LocationImage(
                            photoUrl: 'https://example.com/taj1.jpg',
                            caption: 'Taj 1',
                            isPrimary: true,
                          ),
                          LocationImage(
                            photoUrl: 'https://example.com/taj2.jpg',
                            caption: 'Taj 2',
                          ),
                        ],
                        height: 230,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Initial state: Somnath starts at 1 / 3 while Statue of Unity stays 1 / 2
        expect(find.text('1 / 3'), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);

        // At 5 seconds -> Somnath advances to 2 / 3 while Statue of Unity stays 1 / 2
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('2 / 3'), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);

        // At +5 seconds -> Somnath advances to 3 / 3
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('3 / 3'), findsOneWidget);

        // At +5 seconds -> Somnath loops smoothly back to 1 / 3
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('1 / 3'), findsOneWidget);

        // Manual swipe left (> 50% of 800px width) advances from 1 / 3 to 2 / 3
        await tester.drag(
          find.byType(DestinationPhotoGallery).first,
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 / 3'), findsOneWidget);

        // Holding pointer down while dragging pauses auto-slide beyond 5 seconds
        final center = tester.getCenter(find.byType(DestinationPhotoGallery).first);
        final gesture = await tester.startGesture(center);
        await gesture.moveBy(const Offset(-30, 0));
        await tester.pump(const Duration(seconds: 6));
        expect(find.text('2 / 3'), findsOneWidget);

        // Releasing pointer resumes 5-second auto-slide -> advances to 3 / 3
        await gesture.moveBy(const Offset(30, 0));
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('3 / 3'), findsOneWidget);
      },
    );
  });
}
