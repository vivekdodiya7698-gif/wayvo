import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/utils/location_formatter.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../destinations/data/destination_model.dart';
import '../../destinations/presentation/destinations_provider.dart';
import '../data/tour_model.dart';
import '../data/tour_repository.dart';
import '../data/trip_expense_service.dart';

final tourRepositoryProvider = Provider<TourRepository>(
  (ref) => TourRepository(
    ref.watch(destinationRepositoryProvider),
    ref.watch(routingServiceProvider),
  ),
);

class SelectedDestinationIdsNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email)) {
        state = [];
      }
    });
    return [];
  }

  bool toggle(String id) {
    if (state.contains(id)) {
      state = state.where((e) => e != id).toList();
      return true;
    }
    if (id.isEmpty || state.length >= 25) {
      return false;
    }
    state = [...state, id];
    return true;
  }

  bool add(String id) {
    if (state.contains(id)) return true;
    if (id.isEmpty || state.length >= 25) {
      return false;
    }
    state = [...state, id];
    return true;
  }

  void remove(String id) {
    state = state.where((e) => e != id).toList();
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= state.length) return;
    final copy = [...state];
    final item = copy.removeAt(oldIndex);
    copy.insert(newIndex, item);
    state = copy;
  }

  void clear() => state = [];
}

final selectedDestinationIdsProvider =
    NotifierProvider<SelectedDestinationIdsNotifier, List<String>>(
  SelectedDestinationIdsNotifier.new,
);

/// Holds custom searched/OSM destinations added to a trip that might not exist
/// in the initial curated destination repository.
class CustomTripDestinationsNotifier extends Notifier<Map<String, Destination>> {
  @override
  Map<String, Destination> build() {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email)) {
        state = {};
      }
    });
    return {};
  }

  void register(Destination destination) {
    if (destination.id.isEmpty) return;
    state = {...state, destination.id: destination};
  }
}

final customTripDestinationsProvider =
    NotifierProvider<CustomTripDestinationsNotifier, Map<String, Destination>>(
  CustomTripDestinationsNotifier.new,
);

class StartPointState {
  const StartPointState({
    this.name = 'Current GPS Location',
    this.latitude,
    this.longitude,
  });

  final String name;
  final double? latitude;
  final double? longitude;

  bool get hasCoordinates => latitude != null && longitude != null;
  LatLng? get latLng =>
      hasCoordinates ? LatLng(latitude!, longitude!) : null;
}

class StartPointNotifier extends Notifier<StartPointState> {
  @override
  @override
  StartPointState build() {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email)) {
        state = const StartPointState();
      }
    });
    return const StartPointState();
  }

  void setStartPoint({
    required String name,
    required double latitude,
    required double longitude,
  }) {
    state = StartPointState(
      name: LocationFormatter.formatLocationName(
        name,
        fallback: 'Current Location',
      ),
      latitude: latitude,
      longitude: longitude,
    );
  }
}

final startPointProvider =
    NotifierProvider<StartPointNotifier, StartPointState>(
  StartPointNotifier.new,
);

class TourSessionState {
  const TourSessionState({
    required this.activeTour,
    required this.pastTours,
    this.lastReachedStop,
    this.dismissedAlertStopIds = const {},
  });

  final Tour? activeTour;
  final List<Tour> pastTours;
  final TourStop? lastReachedStop;
  final Set<String> dismissedAlertStopIds;

  /// Returns the current user's trip ONLY when it has been explicitly started
  /// (`active`) or temporarily `paused`. Returns `null` for `planned`,
  /// `completed`, `cancelled`, or when no trip exists.
  Tour? get resumableTrip {
    final tour = activeTour;
    if (tour == null) return null;
    return tour.isResumable ? tour : null;
  }

  TourSessionState copyWith({
    Tour? activeTour,
    bool clearActiveTour = false,
    List<Tour>? pastTours,
    TourStop? lastReachedStop,
    bool clearLastReached = false,
    Set<String>? dismissedAlertStopIds,
  }) {
    return TourSessionState(
      activeTour: clearActiveTour ? null : (activeTour ?? this.activeTour),
      pastTours: pastTours ?? this.pastTours,
      lastReachedStop:
          clearLastReached ? null : (lastReachedStop ?? this.lastReachedStop),
      dismissedAlertStopIds:
          dismissedAlertStopIds ?? this.dismissedAlertStopIds,
    );
  }
}

class TourSessionNotifier extends Notifier<TourSessionState> {
  Future<int?>? _createTripInFlight;
  Future<void>? _activeFetchInFlight;

  @override
  TourSessionState build() {
    ref.listen<AuthState>(authProvider, (prev, next) {
      final switchedOrLoggedOut = prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email);

      if (switchedOrLoggedOut) {
        _createTripInFlight = null;
        _activeFetchInFlight = null;
        state = const TourSessionState(activeTour: null, pastTours: []);
      }

      if (next.isAuthenticated &&
          next.isBackendSynced &&
          (prev == null ||
              prev.sessionEpoch != next.sessionEpoch ||
              !prev.isAuthenticated ||
              !prev.isBackendSynced)) {
        unawaited(refreshActiveTripFromBackend());
      }
    });

    final auth = ref.read(authProvider);
    if (auth.isAuthenticated && auth.isBackendSynced) {
      Future.microtask(refreshActiveTripFromBackend);
    }

    // Never seed a fake, demo, or placeholder active trip on the Home Screen.
    return const TourSessionState(activeTour: null, pastTours: []);
  }

  /// Fetches the authenticated user's active or paused trip from the backend.
  Future<void> refreshActiveTripFromBackend({bool force = false}) {
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated || !auth.isBackendSynced) {
      return Future.value();
    }
    if (!force && _activeFetchInFlight != null) {
      return _activeFetchInFlight!;
    }
    final expectedEpoch = auth.sessionEpoch;
    final future = _executeFetchActiveTrip(expectedEpoch);
    _activeFetchInFlight = future;
    future.whenComplete(() {
      if (identical(_activeFetchInFlight, future)) {
        _activeFetchInFlight = null;
      }
    });
    return future;
  }

  Future<void> _executeFetchActiveTrip(int expectedEpoch) async {
    final fetched = await ref.read(tourRepositoryProvider).fetchActiveTrip();
    if (!ref.mounted) return;
    final currentAuth = ref.read(authProvider);
    // Guard against stale responses landing after logout or account switch.
    if (!currentAuth.isAuthenticated ||
        currentAuth.sessionEpoch != expectedEpoch) {
      return;
    }

    if (fetched != null) {
      state = state.copyWith(activeTour: fetched);
      if (fetched.status == TourStatus.active && fetched.gpsTrackingEnabled) {
        unawaited(ref.read(gpsProvider.notifier).startLiveTracking());
      }
      unawaited(ref.read(tripExpensesProvider.notifier).loadForTour(fetched));
    } else if (state.activeTour?.backendTripId != null &&
        (state.activeTour!.status == TourStatus.active ||
            state.activeTour!.status == TourStatus.paused)) {
      // Backend says user no longer has an active/paused trip (completed/cancelled elsewhere).
      state = state.copyWith(clearActiveTour: true, clearLastReached: true);
    }

    final history = await ref.read(tourRepositoryProvider).fetchTripHistory();
    if (!ref.mounted) return;
    final afterAuth = ref.read(authProvider);
    if (!afterAuth.isAuthenticated ||
        afterAuth.sessionEpoch != expectedEpoch) {
      return;
    }
    if (history.isNotEmpty) {
      final activeId = state.activeTour?.backendTripId;
      final nonActiveHistory = history
          .where((t) =>
              t.backendTripId == null ||
              (t.backendTripId != activeId &&
                  t.status != TourStatus.active &&
                  t.status != TourStatus.paused))
          .toList();
      if (nonActiveHistory.isNotEmpty) {
        state = state.copyWith(pastTours: nonActiveHistory);
        for (final t in nonActiveHistory.take(10)) {
          unawaited(ref.read(tripExpensesProvider.notifier).loadForTour(t));
        }
      }
    }
  }

  Future<void> _persistTripRecordOnce(Tour tour) async {
    if (tour.backendTripId != null) {
      await ref.read(tourRepositoryProvider).syncTripStatus(tour);
      return;
    }
    if (_createTripInFlight != null) {
      await _createTripInFlight;
      return;
    }
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated || !auth.isBackendSynced) return;
    final expectedEpoch = auth.sessionEpoch;

    final future = ref.read(tourRepositoryProvider).createTripRecord(tour);
    _createTripInFlight = future;
    final dbId = await future;
    if (identical(_createTripInFlight, future)) {
      _createTripInFlight = null;
    }
    if (!ref.mounted || dbId == null) return;
    if (ref.read(authProvider).sessionEpoch != expectedEpoch) return;
    if (state.activeTour?.id == tour.id) {
      final updated = state.activeTour!.copyWith(backendTripId: dbId);
      state = state.copyWith(activeTour: updated);
      ref.read(tripExpensesProvider.notifier).migrateKeyIfNeeded(updated);
    }
  }

  Destination? _resolveDestination(String id) {
    return ref.read(destinationRepositoryProvider).getById(id) ??
        ref.read(customTripDestinationsProvider)[id];
  }

  void optimizeAndStartTour(
    List<String> destinationIds, {
    bool fetchOsrm = true,
    bool optimizeStopOrder = true,
  }) {
    final destinations = destinationIds
        .map(_resolveDestination)
        .whereType<Destination>()
        .toList();
    if (destinations.isEmpty) return;

    startTourWithDestinations(
      destinations,
      fetchOsrm: fetchOsrm,
      optimizeStopOrder: optimizeStopOrder,
    );
  }

  void setDirectTour(Tour tour, {bool fetchOsrm = true}) {
    final cleanStartName = LocationFormatter.formatLocationName(
      tour.startName,
      fallback: 'Current Location',
    );
    final cleanTitle = LocationFormatter.formatTripTitle(
      tour.title,
      startNameHint: cleanStartName,
    );
    final cleanTour = tour.copyWith(
      startName: cleanStartName,
      title: cleanTitle,
    );
    final normalized =
        cleanTour.status == TourStatus.active && cleanTour.startedAt == null
            ? cleanTour.copyWith(
                startedAt: DateTime.now(),
                gpsTrackingEnabled: true,
              )
            : cleanTour;
    state = state.copyWith(
      activeTour: normalized.copyWith(isCalculatingRoute: fetchOsrm),
      clearLastReached: true,
      dismissedAlertStopIds: {},
    );
    if (fetchOsrm) {
      unawaited(recalculateActiveRoute());
    } else if (normalized.status == TourStatus.active) {
      unawaited(_persistTripRecordOnce(normalized));
    }
  }

  void startTourWithDestinations(
    List<Destination> destinations, {
    bool fetchOsrm = true,
    bool optimizeStopOrder = true,
    bool enforceCatalogRestriction = true,
    TourStatus initialStatus = TourStatus.active,
    int travellersCount = 1,
    double? estimatedFuelCostInr,
  }) {
    final permitted = destinations;
    if (permitted.isEmpty) return;
    final repo = ref.read(tourRepositoryProvider);
    final start = ref.read(startPointProvider);

    final cleanStart = LocationFormatter.formatLocationName(
      start.name,
      fallback: 'Current Location',
    );
    final startShort = LocationFormatter.shortLocationLabel(
      cleanStart,
      fallback: 'Current Location',
    );
    final finalDestName = permitted.last.name;
    final dynamicTitle = permitted.length == 1 && startShort == 'Current Location'
        ? finalDestName
        : '$startShort to $finalDestName';
    final baseTourRaw = optimizeStopOrder
        ? repo.optimizeTour(
            permitted,
            startName: cleanStart,
            startLat: start.latitude,
            startLng: start.longitude,
            initialStatus: initialStatus,
          )
        : repo.recalculateRemaining(
            Tour(
              id: 'tour_${DateTime.now().millisecondsSinceEpoch}',
              title: dynamicTitle,
              dateLabel: 'Today · 1 Day',
              status: initialStatus,
              startedAt:
                  initialStatus == TourStatus.active ? DateTime.now() : null,
              gpsTrackingEnabled: initialStatus == TourStatus.active,
              startName: cleanStart,
              startLat: start.latitude,
              startLng: start.longitude,
              totalKm: 0,
              totalMinutes: 0,
              totalDays: 1,
              stops: [
                for (var i = 0; i < permitted.length; i++)
                  TourStop(
                    id: 'stop_${i + 1}_${permitted[i].id}',
                    destination: permitted[i],
                    seq: i + 1,
                    dayNo: 1,
                    etaLabel: 'Day 1',
                    driveKmFromPrev: 0,
                    driveMinutesFromPrev: 0,
                  ),
              ],
            ),
          );
    final baseTour = baseTourRaw.copyWith(
      travellersCount: travellersCount,
      estimatedFuelCostInr: estimatedFuelCostInr,
    );

    state = state.copyWith(
      activeTour: baseTour.copyWith(isCalculatingRoute: fetchOsrm),
      clearLastReached: true,
      dismissedAlertStopIds: {},
    );

    if (fetchOsrm) {
      unawaited(_hydrateWithOsrm(baseTour, optimizeOrder: optimizeStopOrder));
    } else if (baseTour.status == TourStatus.active) {
      unawaited(_persistTripRecordOnce(baseTour));
    }
  }

  /// Transitions a `planned` trip to `active` when the user explicitly taps Start Trip.
  void startPlannedTour() {
    final tour = state.activeTour;
    if (tour == null || tour.status != TourStatus.planned) return;
    final started = tour.copyWith(
      status: TourStatus.active,
      startedAt: tour.startedAt ?? DateTime.now(),
      gpsTrackingEnabled: true,
    );
    state = state.copyWith(activeTour: started);
    unawaited(_persistTripRecordOnce(started));
  }

  Future<void> _hydrateWithOsrm(Tour baseTour, {bool optimizeOrder = true}) async {
    final repo = ref.read(tourRepositoryProvider);
    final updated = await repo.optimizeTourWithOsrm(
      baseTour,
      optimizeOrder: optimizeOrder,
    );
    if (!ref.mounted) return;
    if (state.activeTour?.id == baseTour.id) {
      state = state.copyWith(activeTour: updated);
      unawaited(_persistTripRecordOnce(updated));
    }
  }

  Future<void> recalculateActiveRoute({LatLng? fromOrigin}) async {
    final tour = state.activeTour;
    if (tour == null) return;

    state = state.copyWith(
      activeTour: tour.copyWith(isCalculatingRoute: true, clearRouteError: true),
    );
    final repo = ref.read(tourRepositoryProvider);
    final updated = await repo.recalculateRemainingWithOsrm(
      tour,
      originOverride: fromOrigin,
    );
    if (!ref.mounted) return;
    if (state.activeTour?.id == tour.id) {
      state = state.copyWith(activeTour: updated);
      unawaited(_persistTripRecordOnce(updated));
    }
  }

  void updateStartPointOnActiveTour({
    required String name,
    required double latitude,
    required double longitude,
    bool fetchOsrm = true,
  }) {
    ref.read(startPointProvider.notifier).setStartPoint(
          name: name,
          latitude: latitude,
          longitude: longitude,
        );
    final tour = state.activeTour;
    if (tour == null) return;

    final updated = tour.copyWith(
      startName: name,
      startLat: latitude,
      startLng: longitude,
      isCalculatingRoute: fetchOsrm,
    );
    final fallback = ref.read(tourRepositoryProvider).recalculateRemaining(updated);
    state = state.copyWith(
      activeTour: fallback.copyWith(isCalculatingRoute: fetchOsrm),
    );
    if (fetchOsrm) {
      unawaited(recalculateActiveRoute());
    }
  }

  void addStopToActiveTour(Destination destination, {bool fetchOsrm = true}) {
    if (destination.id.isEmpty) return;
    ref.read(customTripDestinationsProvider.notifier).register(destination);
    final tour = state.activeTour;
    if (tour == null) return;

    if (tour.stops.any((s) => s.destination.id == destination.id && s.status == StopStatus.upcoming)) {
      return;
    }

    final newStop = TourStop(
      id: 'stop_${DateTime.now().millisecondsSinceEpoch}_${destination.id}',
      destination: destination,
      seq: tour.stops.length + 1,
      dayNo: tour.totalDays,
      etaLabel: 'Pending ETA',
      driveKmFromPrev: 0,
      driveMinutesFromPrev: 0,
    );

    final withAdded = ref.read(tourRepositoryProvider).recalculateRemaining(
          tour.copyWith(stops: [...tour.stops, newStop]),
        );
    state = state.copyWith(
      activeTour: withAdded.copyWith(isCalculatingRoute: fetchOsrm),
    );

    if (fetchOsrm) {
      unawaited(recalculateActiveRoute());
    }
  }

  void removeStopFromActiveTour(String stopId, {bool fetchOsrm = true}) {
    final tour = state.activeTour;
    if (tour == null) return;

    final remainingStops = tour.stops.where((s) => s.id != stopId).toList();
    if (remainingStops.isEmpty) return;

    final renumbered = [
      for (var i = 0; i < remainingStops.length; i++)
        remainingStops[i].copyWith(seq: i + 1),
    ];

    final fallback = ref.read(tourRepositoryProvider).recalculateRemaining(
          tour.copyWith(stops: renumbered),
        );
    state = state.copyWith(
      activeTour: fallback.copyWith(isCalculatingRoute: fetchOsrm),
    );

    if (fetchOsrm) {
      unawaited(recalculateActiveRoute());
    }
  }

  void reorderStopsOnActiveTour(int oldIndex, int newIndex, {bool fetchOsrm = true}) {
    final tour = state.activeTour;
    if (tour == null) return;

    final list = [...tour.stops];
    if (oldIndex < 0 || oldIndex >= list.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= list.length) return;

    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    final renumbered = [
      for (var i = 0; i < list.length; i++) list[i].copyWith(seq: i + 1),
    ];

    final fallback = ref.read(tourRepositoryProvider).recalculateRemaining(
          tour.copyWith(stops: renumbered),
        );
    state = state.copyWith(
      activeTour: fallback.copyWith(isCalculatingRoute: fetchOsrm),
    );

    if (fetchOsrm) {
      unawaited(recalculateActiveRoute());
    }
  }

  void changeFinalDestination(Destination destination, {bool fetchOsrm = true}) {
    if (destination.id.isEmpty) return;
    ref.read(customTripDestinationsProvider.notifier).register(destination);
    final tour = state.activeTour;
    if (tour == null) return;

    final list = [...tour.stops];
    final lastUpcomingIdx = list.lastIndexWhere((s) => s.status == StopStatus.upcoming);
    final newFinal = TourStop(
      id: 'stop_final_${DateTime.now().millisecondsSinceEpoch}_${destination.id}',
      destination: destination,
      seq: list.length,
      dayNo: tour.totalDays,
      etaLabel: 'Pending ETA',
      driveKmFromPrev: 0,
      driveMinutesFromPrev: 0,
    );

    if (lastUpcomingIdx >= 0) {
      list[lastUpcomingIdx] = newFinal.copyWith(seq: lastUpcomingIdx + 1);
    } else {
      list.add(newFinal.copyWith(seq: list.length + 1));
    }

    final fallback = ref.read(tourRepositoryProvider).recalculateRemaining(
          tour.copyWith(stops: list),
        );
    state = state.copyWith(
      activeTour: fallback.copyWith(isCalculatingRoute: fetchOsrm),
    );

    if (fetchOsrm) {
      unawaited(recalculateActiveRoute());
    }
  }

  void selectAlternativeRoute(int index) {
    final tour = state.activeTour;
    if (tour == null) return;
    final updated = ref
        .read(tourRepositoryProvider)
        .applySelectedAlternativeRoute(tour, index);
    state = state.copyWith(activeTour: updated);
  }

  /// Marks the next upcoming stop as visited (completed).
  /// Keeps tour status `active` until the user reviews Trip Summary and taps End Tour.
  TourStop? checkInCurrentStop() {
    final tour = state.activeTour;
    final current = tour?.currentStop;
    if (tour == null || current == null) return null;

    final updatedStops = tour.stops
        .map((s) => s.id == current.id ? s.copyWith(status: StopStatus.completed) : s)
        .toList();

    final updatedTour = tour.copyWith(
      stops: updatedStops,
      status: TourStatus.active,
    );
    final reached = current.copyWith(status: StopStatus.completed);

    state = state.copyWith(
      activeTour: updatedTour,
      lastReachedStop: reached,
    );
    unawaited(ref.read(tourRepositoryProvider).syncTripStatus(updatedTour));
    return reached;
  }

  void undoLastCheckIn() {
    final tour = state.activeTour;
    final reached = state.lastReachedStop;
    if (tour == null || reached == null) return;

    final updatedStops = tour.stops
        .map((s) => s.id == reached.id ? s.copyWith(status: StopStatus.upcoming) : s)
        .toList();

    state = state.copyWith(
      activeTour: tour.copyWith(
        stops: updatedStops,
        status: TourStatus.active,
      ),
      clearLastReached: true,
    );
  }

  Future<void> skipStop(
    String stopId, {
    LatLng? currentGps,
    bool fetchOsrm = true,
  }) async {
    final tour = state.activeTour;
    if (tour == null) return;
    final repo = ref.read(tourRepositoryProvider);

    final updatedStops = tour.stops
        .map((s) => s.id == stopId ? s.copyWith(status: StopStatus.skipped) : s)
        .toList();

    final recalculated = repo.recalculateRemaining(
      tour.copyWith(stops: updatedStops),
    );

    final hasRemaining =
        recalculated.stops.any((s) => s.status == StopStatus.upcoming);
    final nextTour = recalculated.copyWith(
      status: hasRemaining ? TourStatus.active : TourStatus.completed,
      isCalculatingRoute: fetchOsrm && hasRemaining,
    );
    state = state.copyWith(activeTour: nextTour);

    if (fetchOsrm && hasRemaining) {
      await recalculateActiveRoute(fromOrigin: currentGps);
    } else {
      unawaited(repo.syncTripStatus(nextTour));
    }
  }

  void replaceStopWithAlternative(
    String stopId,
    Destination replacement, {
    bool fetchOsrm = true,
  }) {
    ref.read(customTripDestinationsProvider.notifier).register(replacement);
    final tour = state.activeTour;
    if (tour == null) return;
    final repo = ref.read(tourRepositoryProvider);

    final updatedStops = <TourStop>[];
    for (final stop in tour.stops) {
      if (stop.id == stopId) {
        updatedStops.add(stop.copyWith(status: StopStatus.replaced));
        updatedStops.add(
          TourStop(
            id: 'stop_alt_${replacement.id}_${DateTime.now().millisecondsSinceEpoch}',
            destination: replacement,
            seq: stop.seq + 1,
            dayNo: stop.dayNo,
            etaLabel: stop.etaLabel,
            driveKmFromPrev: stop.driveKmFromPrev,
            driveMinutesFromPrev: stop.driveMinutesFromPrev,
            status: StopStatus.upcoming,
          ),
        );
      } else {
        updatedStops.add(stop);
      }
    }

    final recalculated = repo.recalculateRemaining(
      tour.copyWith(stops: updatedStops),
    );
    state = state.copyWith(
      activeTour: recalculated.copyWith(isCalculatingRoute: fetchOsrm),
    );

    if (fetchOsrm) {
      unawaited(recalculateActiveRoute());
    }
  }

  void keepRiskyStop(String stopId) {
    state = state.copyWith(
      dismissedAlertStopIds: {...state.dismissedAlertStopIds, stopId},
    );
  }

  void pauseActiveTour() {
    final tour = state.activeTour;
    if (tour == null || tour.status != TourStatus.active) return;
    final paused = tour.copyWith(
      status: TourStatus.paused,
      gpsTrackingEnabled: false,
    );
    state = state.copyWith(activeTour: paused);
    unawaited(ref.read(tourRepositoryProvider).syncTripStatus(paused));
  }

  void resumeActiveTour() {
    final tour = state.activeTour;
    if (tour == null) return;
    if (tour.status == TourStatus.paused) {
      final resumed = tour.copyWith(
        status: TourStatus.active,
        startedAt: tour.startedAt ?? DateTime.now(),
        gpsTrackingEnabled: true,
      );
      state = state.copyWith(activeTour: resumed);
      unawaited(ref.read(tourRepositoryProvider).syncTripStatus(resumed));
    } else if (tour.status == TourStatus.active && !tour.gpsTrackingEnabled) {
      state = state.copyWith(
        activeTour: tour.copyWith(gpsTrackingEnabled: true),
      );
    }
  }

  Tour? endActiveTour({double? actualDistanceKm}) {
    final tour = state.activeTour;
    if (tour == null) return null;
    final finished = tour.copyWith(
      status: TourStatus.completed,
      completedAt: DateTime.now(),
      actualDistanceKm: actualDistanceKm,
      gpsTrackingEnabled: false,
    );
    state = state.copyWith(
      clearActiveTour: true,
      clearLastReached: true,
      pastTours: [finished, ...state.pastTours],
    );
    unawaited(ref.read(gpsProvider.notifier).stopLiveTracking());
    unawaited(
      ref
          .read(tourRepositoryProvider)
          .syncTripStatus(finished, actualDistanceKm: actualDistanceKm),
    );
    return finished;
  }

  Tour? cancelActiveTour() {
    final tour = state.activeTour;
    if (tour == null) return null;
    final cancelled = tour.copyWith(
      status: TourStatus.cancelled,
      gpsTrackingEnabled: false,
    );
    state = state.copyWith(
      clearActiveTour: true,
      clearLastReached: true,
      pastTours: [cancelled, ...state.pastTours],
    );
    unawaited(ref.read(gpsProvider.notifier).stopLiveTracking());
    unawaited(ref.read(tourRepositoryProvider).syncTripStatus(cancelled));
    return cancelled;
  }
}

final tourSessionProvider =
    NotifierProvider<TourSessionNotifier, TourSessionState>(
  TourSessionNotifier.new,
);
