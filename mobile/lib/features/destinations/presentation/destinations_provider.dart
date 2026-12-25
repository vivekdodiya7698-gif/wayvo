import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_provider.dart';
import '../data/destination_model.dart';
import '../data/destination_repository.dart';

final destinationRepositoryProvider = Provider<DestinationRepository>(
  (ref) => SampleDestinationRepository(),
);

final statesListProvider = FutureProvider<List<IndianState>>((ref) async {
  return ref.watch(destinationRepositoryProvider).fetchStates();
});

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) => state = value;
}

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

class StateFilterNotifier extends Notifier<String> {
  @override
  String build() => 'All States';

  void setStateFilter(String stateName) => state = stateName;
}

final stateFilterProvider = NotifierProvider<StateFilterNotifier, String>(
  StateFilterNotifier.new,
);

class CategoryFilterNotifier extends Notifier<String> {
  @override
  String build() => 'All';

  void setCategory(String category) => state = category;
}

final categoryFilterProvider = NotifierProvider<CategoryFilterNotifier, String>(
  CategoryFilterNotifier.new,
);

class SavedDestinationsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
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

  void toggle(String id) {
    if (state.contains(id)) {
      state = {...state}..remove(id);
    } else {
      state = {...state, id};
    }
  }
}

final savedDestinationIdsProvider =
    NotifierProvider<SavedDestinationsNotifier, Set<String>>(
  SavedDestinationsNotifier.new,
);

final destinationsFeedProvider = FutureProvider<List<Destination>>((ref) async {
  final repo = ref.watch(destinationRepositoryProvider);
  final query = ref.watch(searchQueryProvider);
  final stateName = ref.watch(stateFilterProvider);
  final category = ref.watch(categoryFilterProvider);
  return repo.fetchDestinations(
    query: query,
    state: stateName,
    category: category,
  );
});

final destinationsProvider = Provider<List<Destination>>((ref) {
  final feed = ref.watch(destinationsFeedProvider);
  return feed.maybeWhen(
    data: (items) => items,
    orElse: () => ref.watch(destinationRepositoryProvider).getAll(),
  );
});

final popularDestinationsProvider = Provider<List<Destination>>((ref) {
  return ref.watch(destinationsProvider).where((d) => d.isPopular).toList();
});

final filteredDestinationsProvider = Provider<List<Destination>>((ref) {
  final all = ref.watch(destinationsProvider);
  final query = ref.watch(searchQueryProvider).trim().toLowerCase();
  final category = ref.watch(categoryFilterProvider);
  final stateName = ref.watch(stateFilterProvider);

  return all.where((d) {
    final matchesState = stateName == 'All States' ||
        d.stateName.toLowerCase() == stateName.toLowerCase();
    final matchesCategory = category == 'All' ||
        d.category.toLowerCase().contains(category.toLowerCase());
    final matchesQuery = query.isEmpty ||
        d.name.toLowerCase().contains(query) ||
        d.city.toLowerCase().contains(query) ||
        d.stateName.toLowerCase().contains(query) ||
        d.district.toLowerCase().contains(query) ||
        d.category.toLowerCase().contains(query);
    return matchesState && matchesCategory && matchesQuery;
  }).toList();
});

final destinationDetailProvider = FutureProvider.family<Destination?, String>((
  ref,
  id,
) async {
  return ref.watch(destinationRepositoryProvider).fetchDestinationDetail(id);
});
