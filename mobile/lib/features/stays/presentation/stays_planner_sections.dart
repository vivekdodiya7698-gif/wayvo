import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../data/stays_model.dart';
import 'stays_provider.dart';

class SmartTripPreferencesCard extends ConsumerWidget {
  const SmartTripPreferencesCard({super.key});

  String _fmtDate(DateTime? dt, String fallback) {
    if (dt == null) return fallback;
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$d-$m-$y';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stays = ref.watch(staysProvider);
    final prefs = stays.preferences;
    final ctrl = ref.read(staysProvider.notifier);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Smart Trip Schedule & Preferences',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Switch(
                value: prefs.isMultiDay,
                onChanged: ctrl.setMultiDay,
              ),
              Text(
                prefs.isMultiDay ? 'Multi-day' : '1 Day',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Travel Dates
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: prefs.startDate ?? now,
                      firstDate: now.subtract(const Duration(days: 1)),
                      lastDate: now.add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      ctrl.setDates(
                        startDate: picked,
                        returnDate: prefs.returnDate != null &&
                                prefs.returnDate!.isBefore(picked)
                            ? picked
                            : prefs.returnDate,
                      );
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 15),
                  label: Text(
                    'Start: ${_fmtDate(prefs.startDate, 'Today')}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final start = prefs.startDate ?? DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: prefs.returnDate ?? start.add(const Duration(days: 2)),
                      firstDate: start,
                      lastDate: start.add(const Duration(days: 60)),
                    );
                    if (picked != null) {
                      ctrl.setDates(startDate: start, returnDate: picked);
                    }
                  },
                  icon: const Icon(Icons.event_available_rounded, size: 15),
                  label: Text(
                    'Return: ${_fmtDate(prefs.returnDate, 'Flexible')}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Travel Mode
          const Text(
            'Travel Mode',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: TravelMode.values.map((mode) {
              return ChoiceChip(
                label: Text(mode.label, style: const TextStyle(fontSize: 12)),
                selected: prefs.travelMode == mode,
                onSelected: (_) => ctrl.setTravelMode(mode),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          // Travellers & Rooms
          Row(
            children: [
              _StepperTile(
                label: 'Travellers',
                value: prefs.travellersCount,
                onDec: () => ctrl.setTravellersCount(prefs.travellersCount - 1),
                onInc: () => ctrl.setTravellersCount(prefs.travellersCount + 1),
              ),
              const SizedBox(width: 10),
              _StepperTile(
                label: 'Rooms',
                value: prefs.roomsCount,
                onDec: () => ctrl.setRoomsCount(prefs.roomsCount - 1),
                onInc: () => ctrl.setRoomsCount(prefs.roomsCount + 1),
              ),
            ],
          ),
          const Divider(height: 22),
          // Optional Hotels & Restaurants toggles (never forced!)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              'Find Hotels & Rooms (Optional)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            subtitle: const Text(
              'Suggest indicative stays near destinations & overnight stops',
              style: TextStyle(fontSize: 11.5),
            ),
            value: prefs.hotelRequired,
            onChanged: ctrl.toggleHotelRequired,
          ),
          if (prefs.hotelRequired) ...[
            const SizedBox(height: 4),
            Text(
              'Max Hotel Budget / Night: ₹${(prefs.hotelBudgetPerNightInr ?? 4500).round()}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            Slider(
              min: 1000,
              max: 15000,
              divisions: 14,
              value: (prefs.hotelBudgetPerNightInr ?? 4500).clamp(1000, 15000),
              onChanged: (v) => ctrl.setHotelBudget(v),
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              'Find Restaurants (Optional)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            subtitle: const Text(
              'Suggest food stops along route & near stays',
              style: TextStyle(fontSize: 11.5),
            ),
            value: prefs.restaurantsRequired,
            onChanged: ctrl.toggleRestaurantsRequired,
          ),
          if (prefs.restaurantsRequired) ...[
            const SizedBox(height: 4),
            Text(
              'Food Budget / Person: ₹${(prefs.foodBudgetPerPersonInr ?? 450).round()}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            Slider(
              min: 100,
              max: 1500,
              divisions: 14,
              value: (prefs.foodBudgetPerPersonInr ?? 450).clamp(100, 1500),
              onChanged: (v) => ctrl.setFoodBudget(v),
            ),
          ],
        ],
      ),
    );
  }
}

class SmartDayWiseItineraryCard extends ConsumerWidget {
  const SmartDayWiseItineraryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stays = ref.watch(staysProvider);
    final itinerary = stays.itinerary;
    if (stays.isPlanningItinerary && itinerary == null) {
      return const AppCard(
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (itinerary == null || itinerary.days.isEmpty) {
      return const SizedBox.shrink();
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_note_rounded, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Smart Day-Wise Itinerary (${itinerary.totalDays} ${itinerary.totalDays == 1 ? 'Day' : 'Days'})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                itinerary.travelMode.label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final day in itinerary.days)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          day.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Text(
                        '${day.distanceKm} km · ${day.formattedDuration}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  if (day.overnightStopName != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Overnight stop: ${day.overnightStopName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (day.recommendedBreaks.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    for (final b in day.recommendedBreaks)
                      Text(
                        '• ${b.title}: ${b.note}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                  if (day.recommendedPlaces.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 84,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: day.recommendedPlaces.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final p = day.recommendedPlaces[idx];
                          return Container(
                            width: 170,
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                DynamicDestinationPhoto(
                                  locationName: p.name,
                                  city: p.district,
                                  latitude: p.latitude,
                                  longitude: p.longitude,
                                  destinationId: p.id,
                                  width: 56,
                                  height: 68,
                                  borderRadius: 8,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        '${p.distanceKm} km',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class FindHotelsSection extends ConsumerWidget {
  const FindHotelsSection({super.key, this.onShowOnMap});
  final ValueChanged<LatLng>? onShowOnMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stays = ref.watch(staysProvider);
    if (!stays.preferences.hotelRequired) return const SizedBox.shrink();
    final ctrl = ref.read(staysProvider.notifier);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hotel_rounded, color: Color(0xFF3949AB)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Find Hotels & Rooms (${stays.hotels.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                '${stays.preferences.roomsCount} rm · ${stays.preferences.travellersCount} guests',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Indicative discovery rates only. Live room availability and booking confirmation happen on external provider sites.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          // Category filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: HotelCategoryFilter.values.map((cat) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(cat.label, style: const TextStyle(fontSize: 11.5)),
                    selected: stays.hotelCategoryFilter == cat,
                    onSelected: (_) => ctrl.setHotelCategoryFilter(cat),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),
          // Facility & Distance filters
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final am in const ['Wi-Fi', 'Parking', 'AC', 'Pool', 'Breakfast'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(am, style: const TextStyle(fontSize: 11)),
                      selected: stays.selectedAmenities.contains(am),
                      onSelected: (_) => ctrl.toggleHotelAmenity(am),
                    ),
                  ),
                for (final distKm in const [15.0, 45.0, 100.0])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('≤ ${distKm.round()} km',
                          style: const TextStyle(fontSize: 11)),
                      selected: stays.hotelRadiusKm == distKm,
                      onSelected: (_) => ctrl.setHotelRadiusKm(distKm),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (stays.isLoadingHotels)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (stays.hotels.isEmpty)
            const Text(
              'No matching hotels within your selected budget/filters along this corridor.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            )
          else
            for (final h in stays.hotels)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DynamicDestinationPhoto(
                          locationName: h.name,
                          city: h.address,
                          imageUrl: h.primaryImageUrl ?? '',
                          width: 72,
                          height: 72,
                          borderRadius: 10,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      h.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Save favourite hotel',
                                    icon: Icon(
                                      h.isFavourite
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      color: h.isFavourite
                                          ? AppColors.danger
                                          : AppColors.textSecondary,
                                      size: 20,
                                    ),
                                    onPressed: () => ctrl.toggleHotelFavourite(h),
                                  ),
                                ],
                              ),
                              Text(
                                '${h.category.label}${h.distanceKm != null ? ' · ${h.distanceKm} km from route' : ''}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF3949AB),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                h.address,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                h.indicativePricePerNightInr != null
                                    ? 'Approx. ₹${h.indicativePricePerNightInr!.round()}/night (indicative)'
                                    : 'Price unavailable — check booking link',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (h.amenities.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: h.amenities
                            .map(
                              (a) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(a, style: const TextStyle(fontSize: 10.5)),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            ctrl.focusOnMapPoint(LatLng(h.latitude, h.longitude));
                            onShowOnMap?.call(LatLng(h.latitude, h.longitude));
                          },
                          icon: const Icon(Icons.map_outlined, size: 15),
                          label: const Text('Show on Map',
                              style: TextStyle(fontSize: 11.5)),
                        ),
                        const SizedBox(width: 8),
                        if (h.bookingUrl != null && h.bookingUrl!.isNotEmpty)
                          FilledButton.icon(
                            onPressed: () async {
                              final uri = Uri.tryParse(h.bookingUrl!);
                              if (uri != null && await canLaunchUrl(uri)) {
                                await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                              }
                            },
                            icon: const Icon(Icons.open_in_new_rounded, size: 15),
                            label: const Text('Book / Website',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class FindRestaurantsSection extends ConsumerWidget {
  const FindRestaurantsSection({super.key, this.onShowOnMap});
  final ValueChanged<LatLng>? onShowOnMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stays = ref.watch(staysProvider);
    if (!stays.preferences.restaurantsRequired) return const SizedBox.shrink();
    final ctrl = ref.read(staysProvider.notifier);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.restaurant_rounded, color: Color(0xFFE65100)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Find Restaurants (${stays.restaurants.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: FoodFilter.values.map((f) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(f.label, style: const TextStyle(fontSize: 11.5)),
                    selected: stays.foodFilter == f,
                    onSelected: (_) => ctrl.setFoodFilter(f),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          if (stays.isLoadingRestaurants)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (stays.restaurants.isEmpty)
            const Text(
              'No restaurants matched these filters along this route.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            )
          else
            for (final r in stays.restaurants)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DynamicDestinationPhoto(
                      locationName: r.name,
                      city: r.address,
                      imageUrl: r.primaryImageUrl ?? '',
                      width: 68,
                      height: 68,
                      borderRadius: 10,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Save favourite restaurant',
                                icon: Icon(
                                  r.isFavourite
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  color: r.isFavourite
                                      ? AppColors.danger
                                      : AppColors.textSecondary,
                                  size: 20,
                                ),
                                onPressed: () =>
                                    ctrl.toggleRestaurantFavourite(r),
                              ),
                            ],
                          ),
                          Text(
                            '${r.cuisineTags.join(' · ')}${r.distanceKm != null ? ' • ${r.distanceKm} km' : ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFFE65100),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            r.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (r.openingHours != null && r.openingHours!.isNotEmpty)
                            Text(
                              'Hours: ${r.openingHours}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              if (r.avgPricePerPersonInr != null)
                                Text(
                                  '~₹${r.avgPricePerPersonInr!.round()}/person',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )
                              else
                                Text(
                                  r.providerRating != null
                                      ? 'Rating ${r.providerRating}'
                                      : 'Ratings N/A',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () {
                                  ctrl.focusOnMapPoint(
                                      LatLng(r.latitude, r.longitude));
                                  onShowOnMap
                                      ?.call(LatLng(r.latitude, r.longitude));
                                },
                                icon: const Icon(Icons.map_outlined, size: 15),
                                label: const Text('Map',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _StepperTile extends StatelessWidget {
  const _StepperTile({
    required this.label,
    required this.value,
    required this.onDec,
    required this.onInc,
  });

  final String label;
  final int value;
  final VoidCallback onDec;
  final VoidCallback onInc;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$label: $value',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onDec,
              icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onInc,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
