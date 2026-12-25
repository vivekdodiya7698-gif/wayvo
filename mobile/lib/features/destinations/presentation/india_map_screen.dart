import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/maps/geocoding_service.dart';
import '../../../core/maps/map_config.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/osm_trip_map.dart';
import '../../planner/presentation/tour_provider.dart';
import '../data/destination_model.dart';
import 'destinations_provider.dart';

/// All-India OpenStreetMap Explorer allowing users to pan/zoom anywhere in India,
/// search curated places (autocomplete) or any Indian address (on submit),
/// inspect destination cards, and add destinations to their trip.
class IndiaMapScreen extends ConsumerStatefulWidget {
  const IndiaMapScreen({super.key});

  @override
  ConsumerState<IndiaMapScreen> createState() => _IndiaMapScreenState();
}

class _IndiaMapScreenState extends ConsumerState<IndiaMapScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  List<PlaceSearchResult> _suggestions = const [];
  bool _showSuggestions = false;
  bool _isSearching = false;
  Destination? _selectedDestination;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _onQueryChanged(String value) async {
    if (value.trim().isEmpty) {
      setState(() {
        _suggestions = const [];
        _showSuggestions = false;
      });
      return;
    }
    // Policy: Autocomplete ONLY queries curated destination database, never public Nominatim.
    final results = await ref
        .read(geocodingServiceProvider)
        .autocompleteFromDatabase(value);
    if (!mounted) return;
    setState(() {
      _suggestions = results;
      _showSuggestions = true;
    });
  }

  Future<void> _onSearchSubmitted(String value) async {
    if (value.trim().length < 2) return;
    setState(() {
      _isSearching = true;
      _showSuggestions = true;
    });
    final results = await ref
        .read(geocodingServiceProvider)
        .searchPlaceOnSubmit(value);
    if (!mounted) return;
    setState(() {
      _suggestions = results;
      _isSearching = false;
    });
    if (results.isNotEmpty) {
      _selectSearchResult(results.first);
    }
  }

  void _selectSearchResult(PlaceSearchResult result) {
    final destRepo = ref.read(destinationRepositoryProvider);
    final existing = result.destinationId != null
        ? destRepo.getById(result.destinationId!)
        : null;
    if (existing == null) return;

    _mapController.move(LatLng(existing.latitude, existing.longitude), 11.5);
    setState(() {
      _selectedDestination = existing;
      _showSuggestions = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final destinations = ref.watch(destinationsProvider);
    final selectedTripIds = ref.watch(selectedDestinationIdsProvider);
    final activeTour = ref.watch(tourSessionProvider).activeTour;

    final mapDestinations = destinations;

    return Scaffold(
      appBar: AppBar(
        title: const Text('WAYVO Map (OSM)'),
        actions: [
          if (selectedTripIds.isNotEmpty)
            TextButton.icon(
              onPressed: () {
                ref
                    .read(tourSessionProvider.notifier)
                    .optimizeAndStartTour(selectedTripIds);
                context.push('/live-map');
              },
              icon: const Icon(Icons.route_rounded, size: 18),
              label: Text('Route (${selectedTripIds.length})'),
            )
          else if (activeTour != null)
            TextButton.icon(
              onPressed: () => context.push('/live-map'),
              icon: const Icon(Icons.navigation_rounded, size: 18),
              label: const Text('Active Tour'),
            ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            OsmTripMap(
              mapController: _mapController,
              initialCenter: MapConfig.indiaCenter,
              initialZoom: MapConfig.indiaInitialZoom,
              exploreDestinations: mapDestinations,
              onDestinationTap: (dest) {
                setState(() {
                  _selectedDestination = dest;
                  _showSuggestions = false;
                });
              },
            ),

            // Search bar overlay (database autocomplete + submit geocoding)
            Positioned(
              top: 58,
              left: 12,
              right: 64,
              child: Column(
                children: [
                  Material(
                    elevation: 3,
                    borderRadius: BorderRadius.circular(12),
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: _onQueryChanged,
                      onSubmitted: _onSearchSubmitted,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search city, country, or place worldwide...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _isSearching
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : (_searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {
                                        _suggestions = const [];
                                        _showSuggestions = false;
                                      });
                                    },
                                  )
                                : IconButton(
                                    tooltip: 'Search place',
                                    icon: const Icon(Icons.arrow_forward_rounded),
                                    onPressed: () =>
                                        _onSearchSubmitted(_searchCtrl.text),
                                  )),
                      ),
                    ),
                  ),
                  if (_showSuggestions && _suggestions.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      constraints: const BoxConstraints(maxHeight: 220),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                        boxShadow: const [
                          BoxShadow(color: Colors.black12, blurRadius: 8),
                        ],
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _suggestions.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = _suggestions[index];
                          return ListTile(
                            dense: true,
                            leading: DynamicDestinationPhoto(
                              locationName: item.name,
                              city: item.city,
                              state: item.state,
                              destinationId: item.destinationId,
                              width: 40,
                              height: 40,
                              borderRadius: 8,
                            ),
                            title: Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              item.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _selectSearchResult(item),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),

            // Selected Destination Info Card at bottom
            if (_selectedDestination != null)
              Positioned(
                left: AppTheme.screenPadding,
                right: AppTheme.screenPadding,
                bottom: 24,
                child: _DestinationMapInfoCard(
                  destination: _selectedDestination!,
                  isInTrip: selectedTripIds.contains(_selectedDestination!.id),
                  onClose: () => setState(() => _selectedDestination = null),
                  onToggleTrip: () {
                    final d = _selectedDestination!;
                    ref.read(customTripDestinationsProvider.notifier).register(d);
                    ref
                        .read(selectedDestinationIdsProvider.notifier)
                        .toggle(d.id);
                  },
                  onViewDetails: () {
                    final d = _selectedDestination!;
                    if (ref.read(destinationRepositoryProvider).getById(d.id) !=
                        null) {
                      context.push('/destination/${d.id}');
                    } else {
                      context.push(
                        '/nearby?lat=${d.latitude}&lng=${d.longitude}&name=${Uri.encodeComponent(d.name)}',
                      );
                    }
                  },
                  onNearby: () {
                    final d = _selectedDestination!;
                    context.push(
                      '/nearby?lat=${d.latitude}&lng=${d.longitude}&name=${Uri.encodeComponent(d.name)}',
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DestinationMapInfoCard extends StatelessWidget {
  const _DestinationMapInfoCard({
    required this.destination,
    required this.isInTrip,
    required this.onClose,
    required this.onToggleTrip,
    required this.onViewDetails,
    required this.onNearby,
  });

  final Destination destination;
  final bool isInTrip;
  final VoidCallback onClose;
  final VoidCallback onToggleTrip;
  final VoidCallback onViewDetails;
  final VoidCallback onNearby;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DynamicDestinationPhoto(
                locationName: destination.name,
                city: destination.city,
                state: destination.stateName,
                destinationId: destination.id,
                imageUrl: destination.imageUrl,
                seedUrls: destination.photoUrls,
                width: 60,
                height: 60,
                borderRadius: 10,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      destination.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${destination.locationLabel} · ${destination.category}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    Text(
                      LocationFormatter.formatLocationName(
                        destination.address.isNotEmpty
                            ? destination.address
                            : destination.locationLabel,
                        fallback: destination.locationLabel,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: isInTrip ? 'Remove from Trip' : 'Add to Trip',
                  variant: isInTrip
                      ? AppButtonVariant.outlined
                      : AppButtonVariant.primary,
                  onPressed: onToggleTrip,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onViewDetails,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('Details'),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Nearby places',
                onPressed: onNearby,
                icon: const Icon(Icons.explore_outlined),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
