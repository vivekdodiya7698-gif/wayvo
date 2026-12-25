import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/config/app_config_provider.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/state/data_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/weather_badge.dart';
import '../../ai/ai_assistant_sheet.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../destinations/data/gujarat_sample_data.dart';
import '../../destinations/presentation/destinations_provider.dart';
import 'from_to_planner_view.dart';
import 'tour_provider.dart';

/// Plan Your Tour screen combining the From -> Intermediate -> To multi-stop
/// route builder (default) and the All-India destination catalog selector.
class PlanTourScreen extends ConsumerStatefulWidget {
  const PlanTourScreen({super.key, this.initialBrowseMode = false});

  final bool initialBrowseMode;

  @override
  ConsumerState<PlanTourScreen> createState() => _PlanTourScreenState();
}

class _PlanTourScreenState extends ConsumerState<PlanTourScreen> {
  static const _categories = GujaratSampleData.allCategories;
  late bool _browseMode;

  @override
  void initState() {
    super.initState();
    _browseMode = widget.initialBrowseMode;
  }

  Future<void> _pickStartPoint(BuildContext context, WidgetRef ref) async {
    final searchCtrl = TextEditingController();
    var suggestions = await ref
        .read(geocodingServiceProvider)
        .autocompleteFromDatabase('');
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.all(AppTheme.screenPadding),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select starting point',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    leading: const Icon(
                      Icons.my_location_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text('Use current GPS location'),
                    subtitle: const Text('Detect coordinates via Geolocator'),
                    onTap: () async {
                      final gps = await ref
                          .read(gpsProvider.notifier)
                          .refreshCurrentLocation();
                      if (gps.hasCoordinates) {
                        ref.read(startPointProvider.notifier).setStartPoint(
                              name: LocationFormatter.formatLocationName(
                                gps.locationName,
                                fallback: 'Current Location',
                              ),
                              latitude: gps.position!.latitude,
                              longitude: gps.position!.longitude,
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } else if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(
                              gps.message ?? 'Unable to acquire GPS fix.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const Divider(),
                  TextField(
                    controller: searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Filter approved destinations...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (q) async {
                      final res = await ref
                          .read(geocodingServiceProvider)
                          .autocompleteFromDatabase(q);
                      setSheetState(() => suggestions = res);
                    },
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 240,
                    child: ListView.separated(
                      itemCount: suggestions.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final item = suggestions[idx];
                        return ListTile(
                          dense: true,
                          title: Text(item.name),
                          subtitle: Text(item.displayName),
                          onTap: () {
                            ref.read(startPointProvider.notifier).setStartPoint(
                                  name: item.city.isNotEmpty
                                      ? '${item.name}, ${item.city}'
                                      : item.name,
                                  latitude: item.latitude,
                                  longitude: item.longitude,
                                );
                            Navigator.of(ctx).pop();
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showSelectedStopsSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return Consumer(
          builder: (ctx, ref, _) {
            final ids = ref.watch(selectedDestinationIdsProvider);
            final destRepo = ref.watch(destinationRepositoryProvider);
            final custom = ref.watch(customTripDestinationsProvider);
            final items = ids
                .map((id) => destRepo.getById(id) ?? custom[id])
                .toList();

            return Padding(
              padding: const EdgeInsets.all(AppTheme.screenPadding),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Selected stops order (${items.length})',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 280,
                    child: ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final dest = items[idx];
                        if (dest == null) return const SizedBox.shrink();
                        return AppCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: AppColors.primary,
                                child: Text(
                                  '${idx + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${dest.name} (${dest.city})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (idx > 0)
                                IconButton(
                                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                                  onPressed: () => ref
                                      .read(selectedDestinationIdsProvider.notifier)
                                      .reorder(idx, idx - 1),
                                ),
                              if (idx < items.length - 1)
                                IconButton(
                                  icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                                  onPressed: () => ref
                                      .read(selectedDestinationIdsProvider.notifier)
                                      .reorder(idx, idx + 2),
                                ),
                              IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: AppColors.danger,
                                ),
                                onPressed: () => ref
                                    .read(selectedDestinationIdsProvider.notifier)
                                    .remove(dest.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final uiMode = ref.watch(uiStateProvider);
    final destinations = ref.watch(filteredDestinationsProvider);
    final selectedIds = ref.watch(selectedDestinationIdsProvider);
    final activeCategory = ref.watch(categoryFilterProvider);
    final useFahrenheit = ref.watch(authProvider).user.useFahrenheit;

    final canOptimize = selectedIds.isNotEmpty && selectedIds.length <= 3;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan your tour'),
        actions: [
          if (ref.watch(appConfigProvider).isEnabled('ai_assistant'))
            IconButton(
              tooltip: 'AI Travel Assistant',
              onPressed: () => showAiAssistantSheet(context),
              icon: const Icon(Icons.auto_awesome_rounded),
            ),
          IconButton(
            tooltip: 'Change starting point',
            onPressed: () => _pickStartPoint(context, ref),
            icon: const Icon(Icons.my_location_rounded),
          ),
          IconButton(
            tooltip: 'Select on India Map',
            onPressed: () => context.push('/india-map'),
            icon: const Icon(Icons.map_outlined),
          ),
          if (_browseMode && selectedIds.isNotEmpty)
            TextButton(
              onPressed: () =>
                  ref.read(selectedDestinationIdsProvider.notifier).clear(),
              child: const Text('Clear'),
            ),
        ],
      ),
      body: SafeArea(
        child: StateAwareBody(
          mode: uiMode,
          emptyTitle: 'No destinations available',
          emptyMessage: 'Refresh to load destinations across India.',
          onRetry: () => ref.read(uiStateProvider.notifier).retry(),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.screenPadding,
                  4,
                  AppTheme.screenPadding,
                  6,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('From → To'),
                        selected: !_browseMode,
                        onSelected: (_) => setState(() => _browseMode = false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Browse Places'),
                        selected: _browseMode,
                        onSelected: (_) => setState(() => _browseMode = true),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_browseMode)
                const Expanded(child: FromToPlannerView())
              else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.screenPadding,
                  2,
                  AppTheme.screenPadding,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      onChanged: (value) =>
                          ref.read(searchQueryProvider.notifier).setQuery(value),
                      decoration: const InputDecoration(
                        hintText: 'Search Taj Mahal, Statue of Unity, or Somnath Temple...',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _categories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final cat = _categories[index];
                          final selected = cat == activeCategory;
                          return ChoiceChip(
                            label: Text(cat),
                            selected: selected,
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
                                Icons.search_off_rounded,
                                size: 48,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No matching places',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Try another keyword, press Enter to geocode, or reset the category filter.',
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
                          16,
                        ),
                        itemCount: destinations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final dest = destinations[index];
                          final isSelected = selectedIds.contains(dest.id);

                          return AppCard(
                            borderColor: isSelected
                                ? AppColors.primary
                                : AppColors.border,
                            onTap: () => context.push('/destination/${dest.id}'),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                DynamicDestinationPhoto(
                                  locationName: dest.name,
                                  city: dest.city,
                                  state: dest.stateName,
                                  destinationId: dest.id,
                                  imageUrl: dest.imageUrl,
                                  seedUrls: dest.photoUrls,
                                  width: 88,
                                  height: 92,
                                  borderRadius: 10,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              dest.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                          ),
                                          if (dest.isIndoor)
                                            StatusBadge.primary('Indoor'),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${dest.city}, ${dest.stateName}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
                                      ),
                                      const SizedBox(height: 8),
                                      WeatherPill(
                                        tempC: dest.weather.tempC,
                                        rainChance: dest.weather.rainChance,
                                        condition: dest.weather.condition,
                                        useFahrenheit: useFahrenheit,
                                      ),
                                    ],
                                  ),
                                ),
                                Checkbox(
                                  value: isSelected,
                                  activeColor: AppColors.primary,
                                  onChanged: (_) {
                                    ref
                                        .read(selectedDestinationIdsProvider
                                            .notifier)
                                        .toggle(dest.id);
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Container(
                padding: const EdgeInsets.all(AppTheme.screenPadding),
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GestureDetector(
                          onTap: selectedIds.isNotEmpty
                              ? () => _showSelectedStopsSheet(context, ref)
                              : null,
                          child: Row(
                            children: [
                              Text(
                                '${selectedIds.length} selected',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (selectedIds.isNotEmpty) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.reorder_rounded,
                                  size: 16,
                                  color: AppColors.primary,
                                ),
                              ],
                            ],
                          ),
                        ),
                        Flexible(
                          child: Text(
                            canOptimize
                                ? 'Approved destinations ready'
                                : 'Select 1 or more stops',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: canOptimize
                                  ? AppColors.success
                                  : AppColors.textSecondary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    AppButton(
                      label: 'Optimize route',
                      icon: Icons.auto_awesome_rounded,
                      onPressed: canOptimize
                          ? () {
                              ref
                                  .read(tourSessionProvider.notifier)
                                  .optimizeAndStartTour(selectedIds);
                              context.push('/live-map');
                            }
                          : null,
                    ),
                  ],
                ),
              ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
