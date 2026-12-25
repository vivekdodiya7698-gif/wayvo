import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/features/destinations/data/destination_model.dart';
import 'package:smart_tour_guide/features/destinations/presentation/destination_details_screen.dart';
import 'package:smart_tour_guide/features/destinations/presentation/destinations_provider.dart';

void main() {
  group('DestinationSpecialInfo & Schedule model', () {
    test('never invents opening hours when schedule and openingHours are missing', () {
      final dest = Destination.fromApiJson({
        'id': 999,
        'name': 'Remote Hill Viewpoint',
        'latitude': 22.5,
        'longitude': 73.2,
      });
      expect(dest.openingHours, 'Timing information not available');
      expect(dest.schedule, isNull);
    });

    test('parses bilingual EN/GU specialInfo & schedule closed day check cleanly', () {
      final dest = Destination.fromApiJson({
        'id': 3,
        'name': 'Statue of Unity',
        'cityName': 'Kevadia',
        'stateName': 'Gujarat',
        'categoryName': 'Monuments',
        'latitude': 21.838,
        'longitude': 73.7191,
        'specialInfo': {
          'en': {
            'languageCode': 'en',
            'aboutPlace': 'Tallest statue in the world.',
            'whySpecial': 'Iconic 182m Sardar Patel monument.',
            'factSource': 'verified_curated',
          },
          'gu': {
            'languageCode': 'gu',
            'aboutPlace': 'વિશ્વની સૌથી ઊંચી પ્રતિમા.',
            'whySpecial': '૧૮૨ મીટર ઊંચું ભવ્ય સ્મારક.',
            'factSource': 'verified_curated',
          },
        },
        'schedule': {
          'timezone': 'Asia/Kolkata',
          'weeklyClosedDay': 'Monday',
          'lunchBreakInfo': null,
          'lastEntryTime': '5:00 PM',
          'entryFeeVerified': 'Adult INR 150',
          'verificationSource': 'SOU Official Portal',
          'isVerified': true,
          'lastVerifiedAt': '2026-12-20',
          'currentStatus': {
            'status': 'open_now',
            'label': 'Open Now',
            'todayTimings': 'Monument: 8:00 AM – 6:00 PM',
          },
          'slots': [
            {
              'dayOfWeek': 1,
              'dayName': 'Monday',
              'isClosed': true,
            },
            {
              'dayOfWeek': 2,
              'dayName': 'Tuesday',
              'slotLabel': 'Monument',
              'openTime': '08:00',
              'closeTime': '18:00',
              'isClosed': false,
            },
          ],
        },
      });

      expect(dest.specialInfo['en']?.whySpecial, contains('182m'));
      expect(dest.specialInfo['gu']?.aboutPlace, contains('પ્રતિમા'));
      expect(dest.openingHours, 'Monument: 8:00 AM – 6:00 PM');

      // Check Monday Dec 21, 2026 -> closed warning
      final monCheck = dest.schedule!.evaluateForDate(DateTime(2026, 12, 21));
      expect(monCheck.isClosedForDate, isTrue);
      expect(monCheck.warningMessage, contains('Monday'));

      // Check Tuesday Dec 22, 2026 -> open
      final tueCheck = dest.schedule!.evaluateForDate(DateTime(2026, 12, 22));
      expect(tueCheck.isClosedForDate, isFalse);
      expect(tueCheck.todayTimings, contains('08:00'));
    });
  });

  group('DestinationDetailsScreen bilingual UI & expandable sections', () {
    testWidgets('displays Visiting Schedule, Discover section & switches EN/GU live', (
      tester,
    ) async {
      final sampleDest = Destination.fromApiJson({
        'id': 1,
        'name': 'Dwarkadhish Temple',
        'cityName': 'Dwarka',
        'stateName': 'Gujarat',
        'categoryName': 'Temples',
        'latitude': 22.2376,
        'longitude': 68.9674,
        'specialInfo': {
          'en': {
            'languageCode': 'en',
            'aboutPlace': 'Sacred Krishna temple by the Gomti creek.',
            'whySpecial': 'Part of sacred Char Dham pilgrimage.',
            'factSource': 'verified_curated',
          },
          'gu': {
            'languageCode': 'gu',
            'aboutPlace': 'ગોમતી નદીના કિનારે આવેલું પવિત્ર કૃષ્ણ મંદિર.',
            'whySpecial': 'પવિત્ર ચાર ધામ તીર્થધામમાંનું એક.',
            'factSource': 'verified_curated',
          },
        },
        'schedule': {
          'timezone': 'Asia/Kolkata',
          'lunchBreakInfo': '1:00 PM - 5:00 PM',
          'lastEntryTime': '9:00 PM',
          'verificationSource': 'Temple Trust',
          'isVerified': true,
          'lastVerifiedAt': '2026-12-20',
          'currentStatus': {
            'status': 'open_now',
            'label': 'Open Now',
            'todayTimings': 'Morning: 6:30 AM - 1:00 PM',
          },
          'slots': const [],
        },
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            destinationDetailProvider('1').overrideWith((_) async => sampleDest),
          ],
          child: const MaterialApp(
            home: DestinationDetailsScreen(destinationId: '1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Open Now'), findsOneWidget);
      expect(find.text('Discover This Place'), findsOneWidget);
      expect(find.text('Verified Info'), findsOneWidget);
      expect(find.text('Part of sacred Char Dham pilgrimage.'), findsWidgets);

      // Expand section 3 (History & Background) which has no history string in test fixture
      await tester.ensureVisible(find.text('3. History & Background'));
      await tester.tap(find.text('3. History & Background'));
      await tester.pumpAndSettle();
      expect(find.text('Information coming soon.'), findsWidgets);

      // Switch to Gujarati (ગુજરાતી)
      await tester.ensureVisible(find.text('ગુજરાતી'));
      await tester.tap(find.text('ગુજરાતી'));
      await tester.pumpAndSettle();

      expect(find.text('આ સ્થળ શોધો'), findsOneWidget);
      expect(find.text('પવિત્ર ચાર ધામ તીર્થધામમાંનું એક.'), findsWidgets);
    });
  });
}
