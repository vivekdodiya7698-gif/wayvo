import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/state/data_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/temperature_utils.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/weather_badge.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../planner/presentation/tour_provider.dart';
import '../data/gujarat_sample_data.dart';
import 'destinations_provider.dart';

/// Phase 2: All India Destination Explorer supporting all 28 States & 8 UTs,
/// 14 categories, search, temperature colour-coding, and Add-to-Trip / Save.
class ExploreIndiaScreen extends ConsumerWidget {
  const ExploreIndiaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uiMode = ref.watch(uiStateProvider);
    final destinations = ref.watch(filteredDestinationsProvider);
    final activeState = ref.watch(stateFilterProvider);
    final activeCategory = ref.watch(categoryFilterProvider);
    final savedIds = ref.watch(savedDestinationIdsProvider);
    final selectedTripIds = ref.watch(selectedDestinationIdsProvider);
    final useFahrenheit = ref.watch(authProvider).user.useFahrenheit;

    final statesAsync = ref.watch(statesListProvider);
    final stateNames = statesAsync.maybeWhen(
      data: (list) => ['All States', ...list.map((s) => s.name)],
      orElse: () => GujaratSampleData.allIndianStates,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore India'),
        actions: [
          IconButton(
            tooltip: 'Open India Map (OSM)',
            onPressed: () => context.push('/india-map'),
            icon: const Icon(Icons.map_outlined),
          ),
          if (activeState != 'All States' || activeCategory != 'All')
            TextButton(
              onPressed: () {
                ref.read(stateFilterProvider.notifier).setStateFilter('All States');
                ref.read(categoryFilterProvider.notifier).setCategory('All');
                ref.read(searchQueryProvider.notifier).setQuery('');
              },
              child: const Text('Reset'),
            ),
        ],
      ),
      body: SafeArea(
        child: StateAwareBody(
          mode: uiMode,
          emptyTitle: 'No destinations found',
          emptyMessage: 'Try clearing filters to view destinations across India.',
          onRetry: () {
            ref.invalidate(destinationsFeedProvider);
            ref.read(uiStateProvider.notifier).retry();
          },
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.screenPadding,
                  4,
                  AppTheme.screenPadding,
                  10,
                ),
                child: Column(
                  children: [
                    TextField(
                      onChanged: (v) =>
                          ref.read(searchQueryProvider.notifier).setQuery(v),
                      decoration: const InputDecoration(
                        hintText: 'Search state, city, district, or destination...',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: stateNames.contains(activeState)
                                ? activeState
                                : 'All States',
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'State (${stateNames.length - 1})',
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                            items: stateNames
                                .map(
                                  (name) => DropdownMenuItem(
                                    value: name,
                                    child: Text(
                                      name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                ref
                                    .read(stateFilterProvider.notifier)
                                    .setStateFilter(val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: GujaratSampleData.allCategories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final cat = GujaratSampleData.allCategories[index];
                          return ChoiceChip(
                            label: Text(cat),
                            selected: activeCategory == cat,
                            onSelected: (_) => ref
                                .read(categoryFilterProvider.notifier)
                                .setCategory(cat),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: destinations.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.travel_explore_outlined,
                                size: 48,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No places match this filter yet',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Try "All States" or clear your search query.',
                                style: Theme.of(context).textTheme.bodyMedium,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppTheme.screenPadding,
                          4,
                          AppTheme.screenPadding,
                          20,
                        ),
                        itemCount: destinations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final dest = destinations[index];
                          final isSaved = savedIds.contains(dest.id);
                          final isInTrip = selectedTripIds.contains(dest.id);
                          final tempStatus =
                              TemperatureUtils.getTemperatureStatus(
                            dest.weather.tempC.toDouble(),
                          );

                          return AppCard(
                            onTap: () => context.push('/destination/${dest.id}'),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Stack(
                                  children: [
                                    DynamicDestinationPhoto(
                                      locationName: dest.name,
                                      city: dest.city,
                                      state: dest.stateName,
                                      destinationId: dest.id,
                                      imageUrl: dest.imageUrl,
                                      seedUrls: dest.photoUrls,
                                      height: 150,
                                      borderRadius: 10,
                                    ),
                                    Positioned(
                                      top: 10,
                                      right: 10,
                                      child: Material(
                                        color: Colors.white.withValues(alpha: 0.92),
                                        shape: const CircleBorder(),
                                        child: IconButton(
                                          tooltip: isSaved
                                              ? 'Remove favourite'
                                              : 'Save favourite',
                                          onPressed: () => ref
                                              .read(savedDestinationIdsProvider
                                                  .notifier)
                                              .toggle(dest.id),
                                          icon: Icon(
                                            isSaved
                                                ? Icons.favorite_rounded
                                                : Icons.favorite_border_rounded,
                                            color: isSaved
                                                ? AppColors.danger
                                                : AppColors.navy,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 10,
                                      left: 10,
                                      child: StatusBadge(
                                        label:
                                            '${tempStatus.formatted(useFahrenheit: useFahrenheit)} · ${tempStatus.status}',
                                        color: tempStatus.color,
                                        backgroundColor:
                                            tempStatus.backgroundColor,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        dest.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    if (dest.rating != null)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.star_rounded,
                                            color: Color(0xFFF59E0B),
                                            size: 18,
                                          ),
                                          const SizedBox(width: 2),
                                          Text(
                                            dest.rating!.toStringAsFixed(1),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${dest.locationLabel} · ${dest.category}',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: WeatherPill(
                                        tempC: dest.weather.tempC,
                                        rainChance: dest.weather.rainChance,
                                        condition: dest.weather.condition,
                                        useFahrenheit: useFahrenheit,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton(
                                      onPressed: () {
                                        ref
                                            .read(selectedDestinationIdsProvider
                                                .notifier)
                                            .toggle(dest.id);
                                      },
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 38),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                      ),
                                      child: Text(
                                        isInTrip ? 'In Trip ✓' : 'Add to Trip',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
