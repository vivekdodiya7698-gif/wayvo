import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/maps/nearby_places_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import 'tour_provider.dart';

/// Displays Nearby Places (10 OSM + curated categories) OR Restaurants Along Route.
/// Never invents Google ratings, reviews, or opening hours when OSM lacks them.
class NearbyPlacesScreen extends ConsumerStatefulWidget {
  const NearbyPlacesScreen({
    super.key,
    this.lat,
    this.lng,
    this.locationLabel,
    this.routeRestaurantsMode = false,
  });

  final double? lat;
  final double? lng;
  final String? locationLabel;
  final bool routeRestaurantsMode;

  @override
  ConsumerState<NearbyPlacesScreen> createState() => _NearbyPlacesScreenState();
}

class _NearbyPlacesScreenState extends ConsumerState<NearbyPlacesScreen> {
  NearbyCategory _selectedCategory = NearbyCategory.all;
  bool _isLoading = true;
  String? _error;
  List<NearbyPlace> _places = const [];
  late bool _restaurantsAlongRoute;

  @override
  void initState() {
    super.initState();
    _restaurantsAlongRoute = widget.routeRestaurantsMode;
    if (_restaurantsAlongRoute) {
      _selectedCategory = NearbyCategory.restaurants;
    }
    Future.microtask(_loadPlaces);
  }

  Future<void> _loadPlaces() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final svc = ref.read(nearbyPlacesServiceProvider);
      final tour = ref.read(tourSessionProvider).activeTour;
      var gps = ref.read(gpsProvider);
      if (widget.lat == null && !gps.hasCoordinates && tour?.currentStop == null) {
        gps = await ref.read(gpsProvider.notifier).refreshCurrentLocation();
      }

      if (_restaurantsAlongRoute) {
        final routePts = (tour != null && tour.routePolyline.isNotEmpty)
            ? tour.routePolyline
            : <LatLng>[
                if (tour != null) ...[
                  if (tour.startLatLng != null) tour.startLatLng!,
                  ...tour.visibleStops.map((s) => s.latLng),
                ] else if (widget.lat != null && widget.lng != null)
                  LatLng(widget.lat!, widget.lng!)
                else if (gps.hasCoordinates)
                  gps.position!,
              ];

        if (routePts.isEmpty) {
          if (!mounted) return;
          setState(() {
            _error = 'GPS location unavailable. Enable GPS or start a route first.';
            _isLoading = false;
          });
          return;
        }

        final items = await svc.fetchRestaurantsAlongRoute(routePts, bufferKm: 5);
        if (!mounted) return;
        setState(() {
          _places = items;
          _isLoading = false;
        });
      } else {
        final targetLat = widget.lat ??
            gps.position?.latitude ??
            tour?.currentStop?.destination.latitude;
        final targetLng = widget.lng ??
            gps.position?.longitude ??
            tour?.currentStop?.destination.longitude;

        if (targetLat == null || targetLng == null) {
          if (!mounted) return;
          setState(() {
            _error = gps.message ??
                'Current GPS location unavailable. Allow location permission and retry.';
            _isLoading = false;
          });
          return;
        }

        final items = await svc.fetchNearbyPlaces(
          lat: targetLat,
          lng: targetLng,
          radiusKm: 12,
          category: _selectedCategory,
        );
        if (!mounted) return;
        setState(() {
          _places = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load nearby places: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _openOsmDirections(NearbyPlace place) async {
    final gps = ref.read(gpsProvider).position;
    final tour = ref.read(tourSessionProvider).activeTour;
    final origin = gps ?? tour?.startLatLng;
    final uri = origin != null
        ? Uri.parse(
            'https://www.openstreetmap.org/directions?engine=fossgis_osrm_car&route=${origin.latitude}%2C${origin.longitude}%3B${place.latitude}%2C${place.longitude}',
          )
        : Uri.parse(
            'https://www.openstreetmap.org/?mlat=${place.latitude}&mlon=${place.longitude}#map=15/${place.latitude}/${place.longitude}',
          );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _restaurantsAlongRoute
        ? 'Restaurants along route'
        : (widget.locationLabel?.isNotEmpty == true
            ? 'Near ${widget.locationLabel}'
            : 'Nearby places (OSM)');
    final hasActiveTour = ref.watch(tourSessionProvider).activeTour != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadPlaces,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.screenPadding,
                6,
                AppTheme.screenPadding,
                8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasActiveTour)
                    Row(
                      children: [
                        ChoiceChip(
                          label: const Text('Nearby POIs'),
                          selected: !_restaurantsAlongRoute,
                          onSelected: (_) {
                            if (_restaurantsAlongRoute) {
                              setState(() => _restaurantsAlongRoute = false);
                              _loadPlaces();
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Restaurants along route'),
                          selected: _restaurantsAlongRoute,
                          onSelected: (_) {
                            if (!_restaurantsAlongRoute) {
                              setState(() => _restaurantsAlongRoute = true);
                              _loadPlaces();
                            }
                          },
                        ),
                      ],
                    ),
                  if (!_restaurantsAlongRoute) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: NearbyCategory.values.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final cat = NearbyCategory.values[index];
                          return ChoiceChip(
                            label: Text(cat.label),
                            selected: _selectedCategory == cat,
                            onSelected: (_) {
                              setState(() => _selectedCategory = cat);
                              _loadPlaces();
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_error!, textAlign: TextAlign.center),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                  onPressed: _loadPlaces,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _places.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  _restaurantsAlongRoute
                                      ? 'No restaurants found within 5 km of the route (or Overpass API is offline).'
                                      : 'No places found in this category within 12 km.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(AppTheme.screenPadding),
                              itemCount: _places.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final p = _places[index];
                                return AppCard(
                                  onTap: p.destinationId != null
                                      ? () => context.push(
                                            '/destination/${p.destinationId}',
                                          )
                                      : null,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          StatusBadge.primary(p.category),
                                          const Spacer(),
                                          Text(
                                            _restaurantsAlongRoute
                                                ? '${p.distanceKm} km off route'
                                                : '${p.distanceKm} km away',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.navy,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          DynamicDestinationPhoto(
                                            locationName: p.name,
                                            city: p.address,
                                            latitude: p.latitude,
                                            longitude: p.longitude,
                                            width: 68,
                                            height: 68,
                                            borderRadius: 10,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  p.name,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                                if (p.address.isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    p.address,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodyMedium,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        p.address.trim().isNotEmpty
                                            ? LocationFormatter
                                                .formatLocationName(
                                                  p.address,
                                                  fallback:
                                                      '${p.distanceKm.toStringAsFixed(1)} km away',
                                                )
                                            : '${p.distanceKm.toStringAsFixed(1)} km away',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      Text(
                                        p.openingHours != null &&
                                                p.openingHours!.isNotEmpty
                                            ? 'Hours: ${p.openingHours}'
                                            : 'Timing information not available',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        p.reviewsNote,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontStyle: FontStyle.italic,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton.icon(
                                              onPressed: () =>
                                                  _openOsmDirections(p),
                                              icon: const Icon(
                                                Icons.directions_rounded,
                                                size: 18,
                                              ),
                                              label: const Text('Directions'),
                                              style: OutlinedButton.styleFrom(
                                                minimumSize: const Size(0, 40),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: ElevatedButton.icon(
                                              onPressed: () {
                                                final dest = p.toDestination();
                                                if (hasActiveTour) {
                                                  ref
                                                      .read(tourSessionProvider
                                                          .notifier)
                                                      .addStopToActiveTour(dest);
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Added ${p.name} to route & recalculating...',
                                                      ),
                                                    ),
                                                  );
                                                  context.pop();
                                                } else {
                                                  ref
                                                      .read(
                                                          customTripDestinationsProvider
                                                              .notifier)
                                                      .register(dest);
                                                  ref
                                                      .read(
                                                          selectedDestinationIdsProvider
                                                              .notifier)
                                                      .add(dest.id);
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Added ${p.name} to trip planner.',
                                                      ),
                                                    ),
                                                  );
                                                }
                                              },
                                              icon: const Icon(
                                                Icons.add_location_alt_rounded,
                                                size: 18,
                                              ),
                                              label: const Text('Add Stop'),
                                              style: ElevatedButton.styleFrom(
                                                minimumSize: const Size(0, 40),
                                              ),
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
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              color: AppColors.surface,
              child: const Text(
                'POI data © OpenStreetMap contributors · Ratings & reviews unavailable for OSM places',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
