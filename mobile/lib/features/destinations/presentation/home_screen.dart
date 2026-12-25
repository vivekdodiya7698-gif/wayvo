import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/config/app_config_provider.dart';
import '../../../core/maps/location_service.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/state/data_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/utils/temperature_utils.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/wayvo_logo.dart';
import '../../../core/widgets/weather_badge.dart';
import '../../ai/ai_assistant_sheet.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../planner/data/tour_model.dart';
import '../../planner/presentation/tour_provider.dart';
import '../../weather/presentation/temperature_weather_alert_dialog.dart';
import '../../weather/presentation/weather_alert_test_provider.dart';
import '../../weather/presentation/weather_provider.dart';
import 'destinations_provider.dart';

/// WAYVO Home Dashboard:
/// Header, "Where do you want to travel?" search bar, current weather card
/// with TemperatureUtils colour indicator, 9 feature shortcuts, popular
/// destinations across India, and active/past tour access.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uiMode = ref.watch(uiStateProvider);
    final auth = ref.watch(authProvider);
    final appConfig = ref.watch(appConfigProvider);
    final tourSession = ref.watch(tourSessionProvider);
    final popular = ref.watch(popularDestinationsProvider);
    // Only show Resume Trip card for explicitly started (`active`) or `paused` trips.
    final activeTour = tourSession.resumableTrip;
    final pastTours = tourSession.pastTours;
    final useFahrenheit = auth.user.useFahrenheit;
    final gps = ref.watch(gpsProvider);

    final currentLocationLabel = gps.hasCoordinates
        ? LocationFormatter.formatLocationName(
            gps.locationName,
            fallback: 'Current Location',
          )
        : (gps.status == LocationStatus.loading
            ? 'Detecting GPS location...'
            : 'Location unavailable');

    final featuredPlace = popular.isNotEmpty ? popular.first : null;
    final liveGpsWeather = ref.watch(currentGpsWeatherProvider).value;
    final hasLiveWeather =
        liveGpsWeather != null && liveGpsWeather.available;
    final currentWeatherTemp = hasLiveWeather
        ? liveGpsWeather.temperatureC
        : (featuredPlace?.weather.tempC ?? 0).toDouble();
    final currentTempStatus =
        TemperatureUtils.getTemperatureStatus(currentWeatherTemp);

    // Sync real live temperature into the isolated test controller & show
    // a one-time deduplicated alert popup when live weather crosses >= 40°C.
    ref.listen(currentGpsWeatherProvider, (prev, next) {
      final live = next.value;
      if (live == null || !live.available) return;
      final testCtrl = ref.read(weatherAlertTestProvider.notifier);
      testCtrl.syncActualTemperature(live.temperatureC);
      if (!auth.user.alertsEnabled || live.isTestMode) return;
      final status = TemperatureUtils.getTemperatureStatus(live.temperatureC);
      if (status.category == TemperatureCategory.hot ||
          status.category == TemperatureCategory.extremeHeat) {
        final loc = LocationFormatter.formatLocationName(
          gps.locationName,
          fallback: 'Current Location',
        );
        final sig = 'live_${loc}_${status.category.name}';
        if (testCtrl.tryMarkLiveAlertShown(sig) && context.mounted) {
          TemperatureWeatherAlertDialog.show(
            context,
            temperatureC: live.temperatureC,
            locationName: loc,
            isTestAlert: false,
            onViewWeather: () {
              if (gps.hasCoordinates && gps.position != null) {
                context.push(
                  '/weather/coords?lat=${gps.position!.latitude}&lon=${gps.position!.longitude}&name=${Uri.encodeComponent(loc)}',
                );
              }
            },
          );
        }
      }
    });

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppTheme.screenPadding,
        title: Row(
          children: [
            const WayvoLogo(height: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Namaste, ${auth.user.name.split(' ').first}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  GestureDetector(
                    onTap: () => ref
                        .read(gpsProvider.notifier)
                        .refreshCurrentLocation(),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: gps.hasCoordinates
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            currentLocationLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          _StatePreviewMenu(
            current: uiMode,
            onSelected: (m) => ref.read(uiStateProvider.notifier).setMode(m),
          ),
          IconButton(
            tooltip: 'Weather notifications',
            onPressed: () {
              final currentStop = activeTour?.currentStop;
              if (currentStop != null) {
                context.push('/weather/${currentStop.destination.id}');
              } else {
                context.push('/profile');
              }
            },
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: IconButton(
              tooltip: 'Profile & Settings',
              onPressed: () => context.push('/profile'),
              icon: CircleAvatar(
                radius: 17,
                backgroundColor: AppColors.primaryLight,
                child: Text(
                  auth.user.name.isNotEmpty
                      ? auth.user.name[0].toUpperCase()
                      : 'W',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: StateAwareBody(
          mode: uiMode,
          emptyTitle: 'No tours or places loaded',
          emptyMessage: 'Tap refresh to load curated Indian destinations.',
          onRetry: () {
            ref.invalidate(destinationsFeedProvider);
            ref.read(uiStateProvider.notifier).retry();
          },
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(destinationsFeedProvider);
              await Future.wait([
                ref.read(uiStateProvider.notifier).retry(),
                ref
                    .read(tourSessionProvider.notifier)
                    .refreshActiveTripFromBackend(force: true),
              ]);
            },
            child: ListView(
              padding: const EdgeInsets.all(AppTheme.screenPadding),
              children: [
                TextField(
                  readOnly: true,
                  onTap: () => context.go('/explore'),
                  decoration: const InputDecoration(
                    hintText: 'Where do you want to travel?',
                    prefixIcon: Icon(Icons.search_rounded),
                    suffixIcon: Icon(Icons.tune_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                // Current Weather Card with TemperatureUtils colour indicator & condition accent
                AppCard(
                  backgroundColor: hasLiveWeather
                      ? WeatherCardVisualStyle.forCondition(
                          liveGpsWeather.condition,
                          currentWeatherTemp,
                        ).gradientColors.first
                      : Theme.of(context).colorScheme.surface,
                  onTap: () {
                    if (gps.hasCoordinates && gps.position != null) {
                      final label = LocationFormatter.formatLocationName(
                        gps.locationName,
                        fallback: 'Current Location',
                      );
                      context.push(
                        '/weather/coords?lat=${gps.position!.latitude}&lon=${gps.position!.longitude}&name=${Uri.encodeComponent(label)}',
                      );
                    } else if (popular.isNotEmpty) {
                      context.push('/weather/${popular.first.id}');
                    }
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: hasLiveWeather
                              ? currentTempStatus.backgroundColor
                              : AppColors.background,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          hasLiveWeather
                              ? liveGpsWeather.iconData
                              : (liveGpsWeather?.dailyLimitReached == true
                                  ? Icons.hourglass_disabled_rounded
                                  : Icons.cloud_off_rounded),
                          color: hasLiveWeather
                              ? currentTempStatus.color
                              : AppColors.textSecondary,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hasLiveWeather && gps.hasCoordinates
                                  ? '${LocationFormatter.shortLocationLabel(gps.locationName)} · ${liveGpsWeather.condition}'
                                  : (gps.hasCoordinates
                                      ? '${LocationFormatter.shortLocationLabel(gps.locationName)} · Live GPS'
                                      : 'Worldwide Weather'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (liveGpsWeather?.isTestMode == true) ...[
                              const SizedBox(height: 3),
                              StatusBadge.warning(
                                'TEST WEATHER MODE',
                                icon: Icons.science_rounded,
                              ),
                            ],
                            const SizedBox(height: 3),
                            Text(
                              hasLiveWeather
                                  ? 'Feels ${liveGpsWeather.feelsLikeC.round()}°C · Rain ${liveGpsWeather.rainProbability}% · Wind ${liveGpsWeather.windSpeedKmh.round()} km/h'
                                  : (liveGpsWeather != null && !liveGpsWeather.available
                                      ? (liveGpsWeather.errorMessage ??
                                          'Weather data temporarily unavailable')
                                      : (gps.hasCoordinates
                                          ? 'Loading live weather for your coordinates...'
                                          : 'Enable GPS to see live weather here')),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            hasLiveWeather
                                ? currentTempStatus.formatted(
                                    useFahrenheit: useFahrenheit,
                                  )
                                : '--',
                            style: TextStyle(
                              color: hasLiveWeather
                                  ? currentTempStatus.color
                                  : AppColors.textSecondary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          StatusBadge(
                            label: hasLiveWeather
                                ? currentTempStatus.status
                                : (liveGpsWeather?.dailyLimitReached == true
                                    ? 'Limit Reached'
                                    : (gps.hasCoordinates
                                        ? 'Unavailable'
                                        : 'GPS Needed')),
                            color: hasLiveWeather
                                ? currentTempStatus.color
                                : AppColors.textSecondary,
                            backgroundColor: hasLiveWeather
                                ? currentTempStatus.backgroundColor
                                : AppColors.background,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (activeTour != null) ...[
                  _ActiveTourBanner(
                    title: LocationFormatter.formatTripTitle(
                      activeTour.title,
                      startNameHint: activeTour.startName,
                    ),
                    startName: LocationFormatter.shortLocationLabel(
                      activeTour.startName,
                      fallback: 'Current Location',
                    ),
                    finalDestinationName:
                        activeTour.finalDestinationStop?.name,
                    isPaused: activeTour.status == TourStatus.paused,
                    nextStopName: activeTour.currentStop?.destination.name ??
                        'All stops visited',
                    dayNo: activeTour.currentDayNo,
                    isMultiDay: activeTour.totalDays > 1,
                    etaLabel:
                        activeTour.currentStop?.etaLabel ?? 'Ready to finish',
                    completedCount: activeTour.completedVisibleCount,
                    totalCount: activeTour.visibleStops.length,
                    hasWeatherRisk:
                        activeTour.currentStop?.destination.weather.isRisky ??
                            false,
                    onResume: () {
                      final notifier = ref.read(tourSessionProvider.notifier);
                      if (activeTour.status == TourStatus.paused) {
                        notifier.resumeActiveTour();
                      }
                      context.push('/live-map');
                    },
                    onSummary: () => context.push('/tour-summary'),
                  ),
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'Plan new tour',
                    variant: AppButtonVariant.outlined,
                    icon: Icons.add_location_alt_outlined,
                    onPressed: () => context.push('/plan'),
                  ),
                ] else ...[
                  if (tourSession.activeTour?.status == TourStatus.planned) ...[
                    AppCard(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.event_note_rounded,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Planned: ${tourSession.activeTour!.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  '${tourSession.activeTour!.visibleStops.length} stops · Not started yet',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.go('/trips'),
                            child: const Text('View Planned Trip'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  AppButton(
                    label: 'Add Trip / Plan New Trip',
                    icon: Icons.add_location_alt_outlined,
                    onPressed: () => context.push('/plan'),
                  ),
                ],
                if (appConfig.isEnabled('ai_assistant')) ...[
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'AI Travel Assistant',
                    variant: AppButtonVariant.outlined,
                    icon: Icons.auto_awesome_rounded,
                    onPressed: () => showAiAssistantSheet(context),
                  ),
                ],
                if (appConfig.banners.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 92,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: appConfig.banners.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, idx) {
                        final b = appConfig.banners[idx];
                        return SizedBox(
                          width: 270,
                          child: AppCard(
                            onTap: () {
                              if (b.actionTarget.startsWith('/')) {
                                context.go(b.actionTarget);
                              }
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  b.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                if (b.subtitle.isNotEmpty)
                                  Text(
                                    b.subtitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                Text(
                  'Quick travel tools',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                _FeatureShortcutsGrid(
                  onNavigate: (route) => context.go(route),
                  onPush: (route) => context.push(route),
                  hasActiveTour: activeTour != null,
                  firstDestId: popular.isNotEmpty ? popular.first.id : null,
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Popular places across India',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    TextButton(
                      onPressed: () => context.go('/explore'),
                      child: const Text('Explore all'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 256,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: popular.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final dest = popular[index];
                      return SizedBox(
                        width: 230,
                        child: AppCard(
                          padding: const EdgeInsets.all(10),
                          onTap: () => context.push('/destination/${dest.id}'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DynamicDestinationPhoto(
                                locationName: dest.name,
                                city: dest.city,
                                state: dest.stateName,
                                destinationId: dest.id,
                                imageUrl: dest.imageUrl,
                                seedUrls: dest.photoUrls,
                                height: 120,
                                borderRadius: 10,
                              ),
                              const SizedBox(height: 10),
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
                                  if (dest.rating != null)
                                    Text(
                                      '★ ${dest.rating!.toStringAsFixed(1)}',
                                      style: const TextStyle(
                                        color: Color(0xFFD97706),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dest.locationLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const Spacer(),
                              WeatherPill(
                                tempC: dest.weather.tempC,
                                rainChance: dest.weather.rainChance,
                                condition: dest.weather.condition,
                                useFahrenheit: useFahrenheit,
                                showStatusLabel: true,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Past tours',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                if (pastTours.isEmpty)
                  AppCard(
                    child: Text(
                      'Completed tours will appear here for quick review.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  )
                else
                  ...pastTours.map(
                    (tour) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        onTap: () =>
                            context.push('/tour-summary?tourId=${tour.id}'),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.map_outlined,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tour.title,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${tour.dateLabel} · ${tour.totalKm} km · ${tour.stops.length} stops',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureShortcutsGrid extends StatelessWidget {
  const _FeatureShortcutsGrid({
    required this.onNavigate,
    required this.onPush,
    required this.hasActiveTour,
    required this.firstDestId,
  });

  final ValueChanged<String> onNavigate;
  final ValueChanged<String> onPush;
  final bool hasActiveTour;
  final String? firstDestId;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.alt_route_rounded, 'Plan Trip', () => onNavigate('/plan')),
      (Icons.public_rounded, 'Explore India', () => onNavigate('/explore')),
      (Icons.map_outlined, 'India Map', () => onPush('/india-map')),
      (
        Icons.navigation_rounded,
        'Live Map',
        () => onPush(hasActiveTour ? '/live-map' : '/plan'),
      ),
      (
        Icons.wb_cloudy_outlined,
        'Weather',
        () => onPush(
              firstDestId != null ? '/weather/$firstDestId' : '/explore',
            ),
      ),
      (Icons.work_history_outlined, 'My Trips', () => onNavigate('/trips')),
      (
        Icons.local_activity_outlined,
        'Nearby POIs',
        () => onPush('/nearby'),
      ),
      (
        Icons.favorite_outline_rounded,
        'Saved',
        () => onNavigate('/explore'),
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.25,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return AppCard(
          padding: const EdgeInsets.all(10),
          onTap: item.$3,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(item.$1, color: AppColors.primary, size: 24),
              const SizedBox(height: 6),
              Text(
                item.$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ActiveTourBanner extends StatelessWidget {
  const _ActiveTourBanner({
    required this.title,
    required this.startName,
    this.finalDestinationName,
    required this.isPaused,
    required this.nextStopName,
    required this.dayNo,
    required this.isMultiDay,
    required this.etaLabel,
    required this.completedCount,
    required this.totalCount,
    required this.hasWeatherRisk,
    required this.onResume,
    required this.onSummary,
  });

  final String title;
  final String startName;
  final String? finalDestinationName;
  final bool isPaused;
  final String nextStopName;
  final int? dayNo;
  final bool isMultiDay;
  final String etaLabel;
  final int completedCount;
  final int totalCount;
  final bool hasWeatherRisk;
  final VoidCallback onResume;
  final VoidCallback onSummary;

  @override
  Widget build(BuildContext context) {
    final statusLabel = isPaused
        ? 'Paused Trip ($completedCount/$totalCount)'
        : 'Active Trip ($completedCount/$totalCount)';
    final subtitle = dayNo != null
        ? 'Next: $nextStopName · Day $dayNo'
        : 'Next: $nextStopName · $etaLabel';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navy, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              isPaused
                  ? StatusBadge.warning(statusLabel)
                  : StatusBadge.success(statusLabel),
              const Spacer(),
              if (hasWeatherRisk)
                StatusBadge.danger(
                  'Weather risk',
                  icon: Icons.warning_amber_rounded,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (finalDestinationName != null &&
              finalDestinationName!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'From: $startName → $finalDestinationName',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onResume,
                  icon: const Icon(Icons.navigation_rounded, size: 18),
                  label: const Text('Resume Trip'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.navy,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: onSummary,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  minimumSize: const Size(0, 44),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Summary'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatePreviewMenu extends StatelessWidget {
  const _StatePreviewMenu({
    required this.current,
    required this.onSelected,
  });

  final UiStateMode current;
  final ValueChanged<UiStateMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<UiStateMode>(
      tooltip: 'Preview UI states',
      icon: Icon(
        current == UiStateMode.ready
            ? Icons.cloud_done_outlined
            : Icons.wifi_tethering_error_rounded,
        color: current == UiStateMode.ready ? AppColors.navy : AppColors.danger,
      ),
      onSelected: onSelected,
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: UiStateMode.ready,
          child: Text('State: Ready (Live)'),
        ),
        PopupMenuItem(
          value: UiStateMode.loading,
          child: Text('State: Loading'),
        ),
        PopupMenuItem(value: UiStateMode.empty, child: Text('State: Empty')),
        PopupMenuItem(value: UiStateMode.error, child: Text('State: Error')),
        PopupMenuItem(
          value: UiStateMode.noInternet,
          child: Text('State: No Internet'),
        ),
      ],
    );
  }
}
