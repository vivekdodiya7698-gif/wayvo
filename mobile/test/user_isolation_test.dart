import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_tour_guide/features/auth/presentation/auth_provider.dart';
import 'package:smart_tour_guide/features/destinations/presentation/destinations_provider.dart';
import 'package:smart_tour_guide/features/planner/presentation/tour_provider.dart';
import 'package:smart_tour_guide/features/stays/data/stays_model.dart';
import 'package:smart_tour_guide/features/stays/presentation/stays_provider.dart';

void main() {
  group('Flutter client account-switching & logout data isolation', () {
    test(
      'wipes User A trips, saved places, planned stops & stay preferences upon logout or switch to User B',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        // 1. User A logs in and accumulates private state
        container.read(authProvider.notifier).login(
              email: 'usera@example.com',
              name: 'User A',
            );
        container.read(savedDestinationIdsProvider.notifier).toggle('3');
        container.read(selectedDestinationIdsProvider.notifier).add('1');
        container.read(selectedDestinationIdsProvider.notifier).add('3');
        container.read(tourSessionProvider.notifier).optimizeAndStartTour(
              ['1', '3'],
              fetchOsrm: false,
            );
        container.read(staysProvider.notifier).updatePreferences(
              const TripPreferences(
                travelMode: TravelMode.bike,
                hotelRequired: true,
                hotelBudgetPerNightInr: 7500,
              ),
            );

        expect(container.read(savedDestinationIdsProvider), contains('3'));
        expect(container.read(selectedDestinationIdsProvider), hasLength(2));
        expect(container.read(tourSessionProvider).activeTour, isNotNull);
        expect(container.read(staysProvider).preferences.hotelRequired, isTrue);

        // 2. User A switches directly to User B -> User A's private cached data must be cleared immediately
        container.read(authProvider.notifier).login(
              email: 'userb@example.com',
              name: 'User B',
            );

        expect(container.read(authProvider).user.email, 'userb@example.com');
        expect(container.read(savedDestinationIdsProvider), isEmpty);
        expect(container.read(selectedDestinationIdsProvider), isEmpty);
        expect(container.read(tourSessionProvider).activeTour, isNull);
        expect(container.read(tourSessionProvider).pastTours, isEmpty);
        expect(container.read(staysProvider).preferences.hotelRequired, isFalse);

        // 3. Logout wipes User B identity & resets everything cleanly
        container.read(savedDestinationIdsProvider.notifier).toggle('15');
        await container.read(authProvider.notifier).logout();

        expect(container.read(authProvider).isAuthenticated, isFalse);
        expect(container.read(authProvider).user.email, isEmpty);
        expect(container.read(savedDestinationIdsProvider), isEmpty);
      },
    );
  });
}
