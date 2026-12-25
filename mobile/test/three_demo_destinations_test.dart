import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_tour_guide/core/maps/map_providers.dart';
import 'package:smart_tour_guide/features/destinations/data/destination_model.dart';
import 'package:smart_tour_guide/features/destinations/presentation/destinations_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/trip_builder_provider.dart';
import 'package:smart_tour_guide/features/weather/data/weather_model.dart';

void main() {
  test('Exactly 5 approved destinations exist and unrelated search returns empty', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final all = container.read(destinationsProvider);
    expect(all.length, 5);
    expect(
      all.map((d) => d.name).toSet(),
      {
        'Statue of Unity',
        'Somnath Temple',
        'Dwarkadhish Temple',
        'Gir National Park',
        'Taj Mahal',
      },
    );

    final geocoder = container.read(geocodingServiceProvider);
    final badResults = await geocoder.searchPlaceOnSubmit('Manali');
    expect(badResults, isEmpty);

    final tajResults = await geocoder.autocompleteFromDatabase('Taj');
    expect(tajResults.length, 1);
    expect(tajResults.first.name, 'Taj Mahal');
  });

  test('SelectedDestinationIdsNotifier & TripBuilder allow 1..5 approved destinations and block unauthorized places', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final selector = container.read(selectedDestinationIdsProvider.notifier);
    // Reject unauthorized destination ID
    expect(selector.add('999'), isFalse);
    expect(container.read(selectedDestinationIdsProvider), isEmpty);

    // Allow selecting approved destinations up to 5
    expect(selector.add('15'), isTrue);
    expect(container.read(selectedDestinationIdsProvider), ['15']);
    expect(selector.add('1'), isTrue);
    expect(selector.add('3'), isTrue);
    expect(selector.add('4'), isTrue);
    expect(selector.add('5'), isTrue);
    expect(container.read(selectedDestinationIdsProvider), ['15', '1', '3', '4', '5']);

    // Can build tour with 1 destination
    container
        .read(tourSessionProvider.notifier)
        .optimizeAndStartTour(['15'], fetchOsrm: false);
    expect(container.read(tourSessionProvider).activeTour?.stops.length, 1);

    // TripBuilder rejects unauthorized custom destination
    final builder = container.read(tripBuilderProvider.notifier);
    builder.clearAll();
    const fakePlace = Destination(
      id: '999',
      name: 'Fake City',
      city: 'Fake',
      stateName: 'Nowhere',
      category: 'Test',
      description: 'Test',
      imageUrl: '',
      latitude: 20.0,
      longitude: 70.0,
      isIndoor: false,
      openingHours: '',
      isClosedToday: false,
      adultPriceInr: 0,
      childPriceInr: 0,
      visitMinutes: 60,
      weather: DestinationWeather(
        tempC: 25,
        rainChance: 0,
        humidity: 40,
        windKmh: 10,
        cloudCover: 0,
        condition: 'Clear',
        updatedAtLabel: 'Now',
      ),
    );
    expect(await builder.setToLocation(fakePlace, fetchOsrm: false), isFalse);
    expect(await builder.addIntermediateStop(fakePlace, fetchOsrm: false), isFalse);
  });
}
