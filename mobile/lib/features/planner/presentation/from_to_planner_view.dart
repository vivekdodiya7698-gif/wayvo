import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/maps/geocoding_service.dart';
import '../../../core/maps/map_config.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/services/weather_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/osm_trip_map.dart';
import '../../../core/widgets/weather_badge.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../destinations/data/destination_model.dart';
import '../../destinations/presentation/destinations_provider.dart';
import '../../stays/data/stays_model.dart';
import '../../stays/presentation/stays_planner_sections.dart';
import '../../stays/presentation/stays_provider.dart';
import '../../weather/presentation/weather_along_route_sheet.dart';
import '../../weather/presentation/weather_provider.dart';
import '../data/fuel_route_service.dart';
import 'fuel_and_sharing_sheets.dart';
import 'fuel_comparison_section.dart';
import 'trip_builder_provider.dart';

/// Complete From -> Multiple Intermediate Destinations -> To Trip Builder
/// with drag-and-drop reordering, live OSM map preview, OSRM routing,
/// consecutive stop distances, location-matched images, fuel estimate, and Start Trip.
class FromToPlannerView extends ConsumerStatefulWidget {
  const FromToPlannerView({super.key});

  @override
  ConsumerState<FromToPlannerView> createState() => _FromToPlannerViewState();
}

class _FromToPlannerViewState extends ConsumerState<FromToPlannerView> {
  final MapController _previewMapController = MapController();

  void _showHotelPreviewSheet(HotelRecommendation hotel) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DynamicDestinationPhoto(
                  locationName: hotel.name,
                  city: hotel.address,
                  imageUrl: hotel.primaryImageUrl ?? '',
                  width: 64,
                  height: 64,
                  borderRadius: 10,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(hotel.name,
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(hotel.address,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.textSecondary)),
                      const SizedBox(height: 4),
                      Text(
                        hotel.indicativePricePerNightInr != null
                            ? 'Approx. ₹${hotel.indicativePricePerNightInr!.round()}/night (indicative)'
                            : 'Rates unavailable — verify on provider site',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (hotel.bookingUrl != null && hotel.bookingUrl!.isNotEmpty) ...[
              const SizedBox(height: 12),
              AppButton(
                label: 'Open Booking Website',
                icon: Icons.open_in_new_rounded,
                onPressed: () async {
                  final uri = Uri.tryParse(hotel.bookingUrl!);
                  if (uri != null && await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showRestaurantPreviewSheet(RestaurantRecommendation rest) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            DynamicDestinationPhoto(
              locationName: rest.name,
              city: rest.address,
              imageUrl: rest.primaryImageUrl ?? '',
              width: 64,
              height: 64,
              borderRadius: 10,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rest.name,
                      style: Theme.of(context).textTheme.titleMedium),
                  Text(rest.cuisineTags.join(' · '),
                      style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFE65100),
                          fontWeight: FontWeight.w600)),
                  Text(rest.address,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                  if (rest.openingHours != null)
                    Text('Hours: ${rest.openingHours}',
                        style: const TextStyle(
                            fontSize: 11.5, color: AppColors.success)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final notifier = ref.read(tripBuilderProvider.notifier);
      final builder = ref.read(tripBuilderProvider);
      if (builder.fromLocation == null) {
        await notifier.useCurrentGpsAsFrom();
      } else if (builder.routePolyline.isEmpty && builder.canStartTrip) {
        await notifier.recalculateRoute();
      }
    });
  }

  Future<void> _openLocationSearch({
    required String title,
    Future<void> Function(PlaceSearchResult result)? onSelected,
    bool multiSelectIntermediate = false,
  }) async {
    final searchCtrl = TextEditingController();
    var results = <PlaceSearchResult>[];
    var isLoading = true;
    String? errorMsg;
    var initialized = false;

    Future<void> loadQuery(
      String q,
      void Function(void Function()) setSheetState,
    ) async {
      setSheetState(() {
        isLoading = true;
        errorMsg = null;
      });
      try {
        final list = await ref
            .read(geocodingServiceProvider)
            .autocompleteFromDatabase(q);
        setSheetState(() {
          results = list;
          isLoading = false;
        });
      } catch (e) {
        setSheetState(() {
          results = const [];
          isLoading = false;
          errorMsg = 'Could not load approved destinations. Tap Retry.';
        });
      }
    }

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            if (!initialized) {
              initialized = true;
              Future.microtask(() => loadQuery('', setSheetState));
            }
            final builderState = ref.read(tripBuilderProvider);
            final selectedInterIds =
                builderState.intermediateStops.map((d) => d.id).toSet();
            final toId = builderState.toLocation?.id;

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.78,
              maxChildSize: 0.94,
              builder: (_, scrollCtrl) {
                return Padding(
                  padding: const EdgeInsets.all(AppTheme.screenPadding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: Theme.of(ctx).textTheme.titleLarge,
                            ),
                          ),
                          if (multiSelectIntermediate) ...[
                            Text(
                              '${selectedInterIds.length} selected',
                              style: Theme.of(ctx)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                              ),
                              child: const Text('Done'),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: searchCtrl,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText:
                              'Search approved destinations (Bet Dwarka, Nageshwar, Shivrajpur, Rukmini...)',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    searchCtrl.clear();
                                    loadQuery('', setSheetState);
                                  },
                                )
                              : null,
                        ),
                        onChanged: (q) => loadQuery(q, setSheetState),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: isLoading
                            ? const Center(child: CircularProgressIndicator())
                            : errorMsg != null
                                ? Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          errorMsg!,
                                          textAlign: TextAlign.center,
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                        const SizedBox(height: 10),
                                        OutlinedButton.icon(
                                          onPressed: () => loadQuery(
                                            searchCtrl.text,
                                            setSheetState,
                                          ),
                                          icon: const Icon(
                                            Icons.refresh_rounded,
                                          ),
                                          label: const Text('Retry'),
                                        ),
                                      ],
                                    ),
                                  )
                                : results.isEmpty
                                    ? Center(
                                        child: Text(
                                          'No matching approved destinations found.',
                                          textAlign: TextAlign.center,
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                      )
                                    : ListView.separated(
                                        controller: scrollCtrl,
                                        itemCount: results.length,
                                        separatorBuilder: (_, _) =>
                                            const Divider(height: 1),
                                        itemBuilder: (_, idx) {
                                          final item = results[idx];
                                          final itemDestId =
                                              item.destinationId ?? item.id;
                                          final isSelectedInter =
                                              multiSelectIntermediate &&
                                                  selectedInterIds
                                                      .contains(itemDestId);
                                          final isFinalDest =
                                              multiSelectIntermediate &&
                                                  toId != null &&
                                                  toId == itemDestId;

                                          return ListTile(
                                            leading: DynamicDestinationPhoto(
                                              imageUrl: item.imageUrl,
                                              locationName: item.name,
                                              city: item.city,
                                              state: item.state,
                                              destinationId: item.destinationId,
                                              width: 44,
                                              height: 44,
                                              borderRadius: 8,
                                            ),
                                            title: Text(item.name),
                                            subtitle: Text(
                                              [
                                                if (item.city.isNotEmpty)
                                                  item.city,
                                                if (item.state.isNotEmpty)
                                                  item.state,
                                              ].join(', '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            trailing: multiSelectIntermediate
                                                ? isFinalDest
                                                    ? const Chip(
                                                        label: Text(
                                                          'Final Stop',
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                          ),
                                                        ),
                                                        visualDensity:
                                                            VisualDensity
                                                                .compact,
                                                      )
                                                    : Icon(
                                                        isSelectedInter
                                                            ? Icons
                                                                .check_circle_rounded
                                                            : Icons
                                                                .add_circle_outline_rounded,
                                                        color: isSelectedInter
                                                            ? AppColors.primary
                                                            : AppColors
                                                                .textSecondary,
                                                      )
                                                : null,
                                            onTap: () async {
                                              if (multiSelectIntermediate) {
                                                if (isFinalDest) {
                                                  ScaffoldMessenger.of(ctx)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        '"${item.name}" is already selected as your final destination.',
                                                      ),
                                                    ),
                                                  );
                                                  return;
                                                }
                                                final notifier = ref.read(
                                                  tripBuilderProvider.notifier,
                                                );
                                                if (isSelectedInter) {
                                                  final removeIdx = ref
                                                      .read(tripBuilderProvider)
                                                      .intermediateStops
                                                      .indexWhere(
                                                        (s) =>
                                                            s.id == itemDestId,
                                                      );
                                                  if (removeIdx >= 0) {
                                                    await notifier
                                                        .removeIntermediateStop(
                                                      removeIdx,
                                                    );
                                                  }
                                                } else {
                                                  final dest =
                                                      _resolveDestination(item);
                                                  if (dest == null) return;
                                                  final added = await notifier
                                                      .addIntermediateStop(
                                                    dest,
                                                  );
                                                  if (!added && ctx.mounted) {
                                                    final msg = ref
                                                        .read(
                                                          tripBuilderProvider,
                                                        )
                                                        .duplicateMessage;
                                                    if (msg != null) {
                                                      ScaffoldMessenger.of(ctx)
                                                          .showSnackBar(
                                                        SnackBar(
                                                          content: Text(msg),
                                                        ),
                                                      );
                                                    }
                                                  }
                                                }
                                                setSheetState(() {});
                                                return;
                                              }
                                              Navigator.of(ctx).pop();
                                              if (onSelected != null) {
                                                await onSelected(item);
                                              }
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
      },
    );
  }

  Destination? _resolveDestination(PlaceSearchResult result) {
    final destRepo = ref.read(destinationRepositoryProvider);
    final existing = result.destinationId != null
        ? destRepo.getById(result.destinationId!)
        : null;
    if (existing != null) return existing;
    final dynamicDest = result.toDestination();
    return dynamicDest.id.isNotEmpty ? dynamicDest : null;
  }

  void _showDuplicateIfAny() {
    final msg = ref.read(tripBuilderProvider).duplicateMessage;
    if (msg != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final builder = ref.watch(tripBuilderProvider);
    final fuel = ref.watch(tripBuilderFuelSummaryProvider);
    final stays = ref.watch(staysProvider);
    final user = ref.watch(authProvider).user;
    final useFahrenheit = user.useFahrenheit;
    final useMiles = user.useMiles;

    String fmtDist(double km) => useMiles
        ? '${(km * 0.621371).toStringAsFixed(1)} mi'
        : '${km.toStringAsFixed(1)} km';

    final previewStops = builder.buildPreviewStops();
    final from = builder.fromLocation;
    final to = builder.toLocation;

    final routeFuelPoints = <LatLng>[
      if (from != null) from.latLng,
      ...builder.routePolyline,
      ...builder.allOrderedDestinations.map((d) => LatLng(d.latitude, d.longitude)),
    ];

    ref.listen<TripBuilderState>(tripBuilderProvider, (prev, next) {
      final pts = <LatLng>[
        if (next.fromLocation != null) next.fromLocation!.latLng,
        ...next.routePolyline,
        ...next.allOrderedDestinations
            .map((d) => LatLng(d.latitude, d.longitude)),
      ];
      if (pts.isNotEmpty &&
          (prev?.totalDistanceKm != next.totalDistanceKm ||
              prev?.allOrderedDestinations.length !=
                  next.allOrderedDestinations.length)) {
        ref.read(fuelRouteOverviewProvider.notifier).refreshForRoute(
              pts,
              stateHint: next.toLocation?.stateName ?? '',
            );
      }
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.screenPadding,
        8,
        AppTheme.screenPadding,
        24,
      ),
      children: [
        // 1. FROM LOCATION
        AppCard(
          borderColor: AppColors.success.withValues(alpha: 0.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.success,
                    child: Text(
                      'S',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'From (Starting Location)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (from?.isCurrentGps == true) ...[
                    const SizedBox(width: 6),
                    StatusBadge.success('GPS'),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                from != null
                    ? LocationFormatter.formatLocationName(
                        from.name,
                        fallback: 'Current Location',
                      )
                    : 'Select starting point',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (from != null) ...[
                Text(
                  from.isCurrentGps
                      ? 'GPS location active'
                      : 'Selected starting location',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                _LiveCoordWeatherPill(
                  name: from.name,
                  latitude: from.latitude,
                  longitude: from.longitude,
                  useFahrenheit: useFahrenheit,
                  onTap: () => context.push(
                    '/weather/coords?lat=${from.latitude}&lon=${from.longitude}&name=${Uri.encodeComponent(from.name)}',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await ref
                            .read(tripBuilderProvider.notifier)
                            .useCurrentGpsAsFrom();
                        if (!ok && context.mounted) {
                          final msg = ref.read(gpsProvider).message ??
                              'Unable to get current GPS location.';
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(msg)));
                        }
                      },
                      icon: const Icon(Icons.my_location_rounded, size: 17),
                      label: const Text('Use GPS'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openLocationSearch(
                        title: 'Select From Location',
                        onSelected: (res) => ref
                            .read(tripBuilderProvider.notifier)
                            .setFromLocation(
                              FromLocation(
                                name: res.city.isNotEmpty
                                    ? '${res.name}, ${res.city}'
                                    : res.name,
                                city: res.city,
                                state: res.state,
                                latitude: res.latitude,
                                longitude: res.longitude,
                              ),
                            ),
                      ),
                      icon: const Icon(Icons.search_rounded, size: 17),
                      label: const Text('Search'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 2. MULTIPLE INTERMEDIATE DESTINATIONS
        Row(
          children: [
            Expanded(
              child: Text(
                'Intermediate Destinations (${builder.intermediateStops.length})',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: ElevatedButton.icon(
                onPressed: () => _openLocationSearch(
                  title: 'Add Intermediate Destination',
                  multiSelectIntermediate: true,
                ),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text(
                  'Add Destination (+)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (builder.intermediateStops.isEmpty)
          AppCard(
            child: Text(
              'No intermediate stops yet. Tap "Add Destination (+)" to add stops between From and To, or keep direct route.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          )
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: builder.intermediateStops.length,
            onReorderItem: (oldIndex, newIndex) => ref
                .read(tripBuilderProvider.notifier)
                .moveIntermediateStop(oldIndex, newIndex),
            itemBuilder: (context, index) {
              final stop = builder.intermediateStops[index];
              final legKm = index < builder.legDistancesKm.length
                  ? builder.legDistancesKm[index]
                  : null;
              final legMin = index < builder.legDurationsMin.length
                  ? builder.legDurationsMin[index]
                  : null;

              return Padding(
                key: ValueKey('inter_${stop.id}_$index'),
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DynamicDestinationPhoto(
                        locationName: stop.name,
                        city: stop.city,
                        state: stop.stateName,
                        destinationId: stop.id,
                        imageUrl: stop.imageUrl,
                        seedUrls: stop.photoUrls,
                        width: 48,
                        height: 48,
                        borderRadius: 8,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Destination ${index + 1}: ${stop.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              legKm != null && legMin != null
                                  ? '${stop.city} · ${fmtDist(legKm)} · ${DurationFormatter.formatHoursMinutes(legMin)}'
                                  : stop.locationLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                _LiveCoordWeatherPill(
                                  name: stop.name,
                                  latitude: stop.latitude,
                                  longitude: stop.longitude,
                                  useFahrenheit: useFahrenheit,
                                  onTap: () => context.push(
                                    '/weather/coords?lat=${stop.latitude}&lon=${stop.longitude}&name=${Uri.encodeComponent(stop.name)}',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () {
                                    if (ref
                                            .read(destinationRepositoryProvider)
                                            .getById(stop.id) !=
                                        null) {
                                      context.push('/destination/${stop.id}');
                                    } else {
                                      context.push(
                                        '/nearby?lat=${stop.latitude}&lng=${stop.longitude}&name=${Uri.encodeComponent(stop.name)}',
                                      );
                                    }
                                  },
                                  child: const Text(
                                    'Details',
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove stop',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.danger,
                        ),
                        onPressed: () => ref
                            .read(tripBuilderProvider.notifier)
                            .removeIntermediateStop(index),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

        const SizedBox(height: 10),

        // 3. TO (FINAL DESTINATION)
        AppCard(
          borderColor: AppColors.navy.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.navy,
                    child: Icon(
                      Icons.flag_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'To (Final Destination)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _openLocationSearch(
                      title: 'Select To (Final Destination)',
                      onSelected: (res) async {
                        final dest = _resolveDestination(res);
                        if (dest == null) return;
                        final ok = await ref
                            .read(tripBuilderProvider.notifier)
                            .setToLocation(dest);
                        if (!ok) _showDuplicateIfAny();
                      },
                    ),
                    child: Text(to == null ? 'Select Destination' : 'Change'),
                  ),
                ],
              ),
              if (to == null)
                Text(
                  'Select Final Destination',
                  style: Theme.of(context).textTheme.bodyMedium,
                )
              else ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    DynamicDestinationPhoto(
                      locationName: to.name,
                      city: to.city,
                      state: to.stateName,
                      destinationId: to.id,
                      imageUrl: to.imageUrl,
                      seedUrls: to.photoUrls,
                      width: 56,
                      height: 56,
                      borderRadius: 10,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            to.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            builder.legDistancesKm.length ==
                                    builder.allOrderedDestinations.length &&
                                builder.legDistancesKm.isNotEmpty
                                ? '${to.locationLabel} · ${fmtDist(builder.legDistancesKm.last)} · ${DurationFormatter.formatHoursMinutes(builder.legDurationsMin.last)}'
                                : to.locationLabel,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _LiveCoordWeatherPill(
                                name: to.name,
                                latitude: to.latitude,
                                longitude: to.longitude,
                                useFahrenheit: useFahrenheit,
                                onTap: () => context.push(
                                  '/weather/coords?lat=${to.latitude}&lon=${to.longitude}&name=${Uri.encodeComponent(to.name)}',
                                ),
                              ),
                              GestureDetector(
                                onTap: () {
                                  if (ref
                                          .read(destinationRepositoryProvider)
                                          .getById(to.id) !=
                                      null) {
                                    context.push('/destination/${to.id}');
                                  } else {
                                    context.push(
                                      '/nearby?lat=${to.latitude}&lng=${to.longitude}&name=${Uri.encodeComponent(to.name)}',
                                    );
                                  }
                                },
                                child: const Text(
                                  'Details & Nearby',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 3.5 DATES, TRAVELLERS, TRAVEL MODE & OPTIONAL PREFERENCES
        const SmartTripPreferencesCard(),

        const SizedBox(height: 14),

        // 4. INTERACTIVE FLUTTER MAP PREVIEW (From -> Stops -> To + Hotels/Restaurants)
        SizedBox(
          height: 240,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              ),
              child: OsmTripMap(
                mapController: _previewMapController,
                initialCenter: from?.latLng ?? MapConfig.indiaCenter,
                initialZoom: 5.5,
                fitBoundsOnLoad: previewStops.isNotEmpty,
                autoCenterOnGps: previewStops.isEmpty,
                startPoint: from?.latLng,
                startLabel: from != null
                    ? LocationFormatter.formatLocationName(
                        from.name,
                        fallback: 'Current Location',
                      )
                    : 'Current Location',
                stops: previewStops,
                hotels: stays.visibleHotels,
                restaurants: stays.visibleRestaurants,
                onHotelTap: _showHotelPreviewSheet,
                onRestaurantTap: _showRestaurantPreviewSheet,
                primaryPolyline: builder.routePolyline,
                isLoadingRoute: builder.isCalculating,
                routeError: builder.routeError,
                onRetryRoute: () =>
                    ref.read(tripBuilderProvider.notifier).recalculateRoute(),
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // 4.5 SMART DAY-WISE ITINERARY & OPTIONAL HOTELS / RESTAURANTS
        const SmartDayWiseItineraryCard(),
        if (stays.preferences.hotelRequired) ...[
          const SizedBox(height: 12),
          FindHotelsSection(
            onShowOnMap: (pt) => _previewMapController.move(pt, 13.0),
          ),
        ],
        if (stays.preferences.restaurantsRequired) ...[
          const SizedBox(height: 12),
          FindRestaurantsSection(
            onShowOnMap: (pt) => _previewMapController.move(pt, 13.0),
          ),
        ],

        const SizedBox(height: 12),

        // 5. ROUTE ORDER & FINAL TRIP SUMMARY
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Optimize intermediate stop order'),
                subtitle: Text(
                  builder.optimizeOrder
                      ? 'Using OSRM Trip optimization'
                      : 'Preserving your exact selected stop order',
                ),
                value: builder.optimizeOrder,
                activeThumbColor: AppColors.primary,
                onChanged: (v) =>
                    ref.read(tripBuilderProvider.notifier).setOptimizeOrder(v),
              ),
              const Divider(height: 18),
              Text(
                'Final Trip Summary',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _SummaryStat(
                      label: 'Destinations',
                      value: '${builder.totalDestinationCount}',
                    ),
                  ),
                  Expanded(
                    child: _SummaryStat(
                      label: builder.isOsrmVerified ? 'OSRM Road' : 'Est. Road',
                      value: fmtDist(builder.totalDistanceKm),
                    ),
                  ),
                  Expanded(
                    child: _SummaryStat(
                      label: 'Travel Time',
                      value: builder.formattedDuration,
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => FuelCalculatorSheet.show(context),
                      child: _SummaryStat(
                        label: 'Fuel Cost',
                        value: '₹${fuel.fuelExpenseInr.toStringAsFixed(0)}',
                        highlight: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.explore_outlined, size: 15),
                    label: const Text('Nearby Attractions'),
                    onPressed: () {
                      final lat = to?.latitude ?? from?.latitude;
                      final lng = to?.longitude ?? from?.longitude;
                      if (lat != null && lng != null) {
                        context.push(
                          '/nearby?lat=$lat&lng=$lng&name=${Uri.encodeComponent(to?.name ?? from?.name ?? 'India')}',
                        );
                      }
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.restaurant_rounded, size: 15),
                    label: const Text('Restaurants'),
                    onPressed: () {
                      final lat = to?.latitude ?? from?.latitude;
                      final lng = to?.longitude ?? from?.longitude;
                      if (lat != null && lng != null) {
                        context.push(
                          '/nearby?lat=$lat&lng=$lng&name=${Uri.encodeComponent(to?.name ?? 'Route')}',
                        );
                      }
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.cloud_outlined, size: 15),
                    label: const Text('Weather Along Route'),
                    onPressed: () {
                      final reqs = <RouteWeatherStopRequest>[];
                      var cursor = DateTime.now();
                      if (from != null) {
                        reqs.add(
                          RouteWeatherStopRequest(
                            name: from.name,
                            latitude: from.latitude,
                            longitude: from.longitude,
                            eta: cursor,
                          ),
                        );
                      }
                      final allStops = [
                        ...builder.intermediateStops,
                        ?to,
                      ];
                      for (var i = 0; i < allStops.length; i += 1) {
                        final durMins = i < builder.legDurationsMin.length
                            ? builder.legDurationsMin[i]
                            : 0;
                        if (durMins > 0) {
                          cursor = cursor.add(Duration(minutes: durMins));
                        }
                        reqs.add(
                          RouteWeatherStopRequest(
                            name: allStops[i].name,
                            latitude: allStops[i].latitude,
                            longitude: allStops[i].longitude,
                            eta: cursor,
                            destinationId: allStops[i].id,
                          ),
                        );
                      }
                      ref
                          .read(routeWeatherProvider.notifier)
                          .refreshForStops(reqs, force: true);
                      WeatherAlongRouteSheet.show(context);
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.local_gas_station_rounded, size: 15),
                    label: const Text('Fuel Calculator'),
                    onPressed: () => FuelCalculatorSheet.show(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              AppButton(
                label: 'START TRIP',
                icon: Icons.play_arrow_rounded,
                onPressed: () async {
                  if (builder.toLocation == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Please select your final destination first.',
                        ),
                      ),
                    );
                    return;
                  }
                  if (!builder.canStartTrip) return;
                  final started = await ref
                      .read(tripBuilderProvider.notifier)
                      .startTrip();
                  if (started && context.mounted) {
                    context.push('/live-map');
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FuelComparisonSection(
          summary: fuel,
          routePoints: routeFuelPoints,
        ),
      ],
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: highlight ? AppColors.primary : AppColors.navy,
          ),
        ),
      ],
    );
  }
}


class _LiveCoordWeatherPill extends ConsumerWidget {
  const _LiveCoordWeatherPill({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.useFahrenheit,
    required this.onTap,
  });

  final String name;
  final double latitude;
  final double longitude;
  final bool useFahrenheit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncWeather = ref.watch(
      locationWeatherProvider(
        WeatherCoordKey(
          latitude: latitude,
          longitude: longitude,
          placeName: name,
        ),
      ),
    );
    final weather = asyncWeather.value;

    if (asyncWeather.isLoading && weather == null) {
      return const Text(
        'Checking weather...',
        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
      );
    }

    if (weather == null || !weather.available) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 13,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                weather?.dailyLimitReached == true
                    ? 'Limit Reached'
                    : 'Weather N/A',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: WeatherPill(
        tempC: weather.tempC,
        rainChance: weather.rainChance,
        condition: weather.condition,
        useFahrenheit: useFahrenheit,
      ),
    );
  }
}
