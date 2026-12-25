import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config_provider.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../../core/maps/map_providers.dart';
import '../data/fuel_calculator_model.dart';
import '../data/tour_model.dart';
import '../data/trip_expense_model.dart';
import '../data/trip_expense_service.dart';
import 'navigation_provider.dart';
import 'tour_provider.dart';
import 'trip_expense_widgets.dart';

/// Screen 11: Tour Summary showing stop list with Completed, Upcoming, or
/// Skipped status and the "End tour" button.
class TourSummaryScreen extends ConsumerWidget {
  const TourSummaryScreen({super.key, this.tourId});

  final String? tourId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(tourSessionProvider);
    final useMiles = ref.watch(authProvider).user.useMiles;

    Tour? tour;
    var isPastTour = false;
    if (tourId != null && tourId!.isNotEmpty) {
      for (final past in session.pastTours) {
        if (past.id == tourId) {
          tour = past;
          isPastTour = true;
          break;
        }
      }
    }
    tour ??= session.activeTour ??
        (session.pastTours.isNotEmpty ? session.pastTours.first : null);

    if (tour == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tour summary')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: AppButton(
              label: 'Back to Home',
              onPressed: () => context.go('/home'),
            ),
          ),
        ),
      );
    }

    final nav = ref.watch(navigationProvider);
    final travelledKm = tour.actualDistanceKm ??
        (nav.distanceTravelledKm > 0 ? nav.distanceTravelledKm : tour.totalKm);
    final distanceText = useMiles
        ? '${(travelledKm * 0.621371).toStringAsFixed(1)} mi'
        : '${travelledKm.toStringAsFixed(1)} km';
    final plannedKmText = useMiles
        ? '${(tour.totalKm * 0.621371).toStringAsFixed(1)} mi'
        : '${tour.totalKm.toStringAsFixed(1)} km';
    final cleanStartName = LocationFormatter.formatLocationName(
      tour.startName,
      fallback: 'Current Location',
    );
    final cleanTitle = LocationFormatter.formatTripTitle(
      tour.title,
      startNameHint: cleanStartName,
    );
    final routeSummaryText = [
      cleanStartName,
      ...tour.visibleStops.map((s) => s.destination.name),
    ].join(' → ');

    return Scaffold(
      appBar: AppBar(title: const Text('Tour summary')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          cleanTitle,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      StatusBadge.primary(
                        isPastTour || tour.status == TourStatus.completed
                            ? 'Completed'
                            : (tour.currentStop == null
                                ? 'Final Stop Reached'
                                : 'In progress'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Starting location: $cleanStartName',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Route: $routeSummaryText',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (tour.startedAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Started: ${DurationFormatter.formatLocalDateTime(tour.startedAt!)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  if (tour.completedAt != null)
                    Text(
                      'Completed: ${DurationFormatter.formatLocalDateTime(tour.completedAt!)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else
                    Text(
                      'Current Local Time: ${DurationFormatter.formatLocalTime(DateTime.now())}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: _SummaryMetric(
                          label: 'Distance travelled',
                          value: distanceText,
                        ),
                      ),
                      Expanded(
                        child: _SummaryMetric(
                          label: 'Planned route',
                          value: plannedKmText,
                        ),
                      ),
                      Expanded(
                        child: _SummaryMetric(
                          label: 'Stops',
                          value: '${tour.stops.length}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _SummaryMetric(
                          label: 'Estimated travel time',
                          value: tour.formattedDuration,
                        ),
                      ),
                      Expanded(
                        child: _SummaryMetric(
                          label: 'Actual trip duration',
                          value: tour.formattedActualDuration,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TripExpenseTrackerCard(tour: tour),
            if (ref.watch(appConfigProvider).isEnabled('pdf_export')) ...[
              const SizedBox(height: 14),
              AppButton(
                label: 'Export / Share Trip Expense PDF',
                variant: AppButtonVariant.outlined,
                icon: Icons.picture_as_pdf_outlined,
                onPressed: () async {
                  final status = await ref
                      .read(permissionProvider.notifier)
                      .checkSingle(AppPermissionType.fileExport);
                  if (status != AppPermissionStatus.granted) return;
                  final categories = ref.read(expenseCategoriesProvider);
                  final expenses =
                      ref.read(tripExpensesProvider).expensesFor(tour!);
                  final summary = TripExpenseSummary.compute(
                    expenses,
                    catalog: categories,
                  );
                  final estFuel = tour.estimatedFuelCostInr ??
                      ref
                          .read(fuelCalculatorProvider)
                          .fuelExpenseInr(tour.totalKm);
                  final comparison = EstimatedVsActualComparison(
                    estimatedFuelCostInr: estFuel,
                    actualFuelExpensesInr: summary.fuelAndChargingTotal,
                    actualOtherExpensesInr: double.parse(
                      (summary.totalExpenses - summary.fuelAndChargingTotal)
                          .toStringAsFixed(2),
                    ),
                    actualTotalSpendingInr: summary.totalExpenses,
                  );
                  await TripExpensePdfExporter.sharePdfReport(
                    tour: tour,
                    expenses: expenses,
                    summary: summary,
                    comparison: comparison,
                    catalog: categories,
                  );
                },
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'Stop itinerary',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            ...tour.stops.map(
              (stop) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  onTap: () =>
                      context.push('/destination/${stop.destination.id}'),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: AppColors.primaryLight,
                        child: Text(
                          '${stop.seq}',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      DynamicDestinationPhoto(
                        locationName: stop.destination.name,
                        city: stop.destination.city,
                        state: stop.destination.stateName,
                        destinationId: stop.destination.id,
                        imageUrl: stop.destination.imageUrl,
                        seedUrls: stop.destination.photoUrls,
                        width: 46,
                        height: 46,
                        borderRadius: 8,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stop.destination.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${stop.destination.city} · ${stop.etaLabel}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      _statusBadge(stop.status),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (!isPastTour && session.activeTour != null) ...[
              AppButton(
                label: 'End tour',
                variant: AppButtonVariant.danger,
                icon: Icons.flag_rounded,
                onPressed: () async {
                  final actualDist = nav.distanceTravelledKm > 0
                      ? nav.distanceTravelledKm
                      : tour?.totalKm;
                  await ref.read(gpsProvider.notifier).stopLiveTracking();
                  ref
                      .read(tourSessionProvider.notifier)
                      .endActiveTour(actualDistanceKm: actualDist);
                  ref.read(navigationProvider.notifier).resetSession();
                  if (context.mounted) context.go('/home');
                },
              ),
              const SizedBox(height: 10),
              AppButton(
                label: 'Cancel trip',
                variant: AppButtonVariant.outlined,
                icon: Icons.cancel_outlined,
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Cancel Trip?'),
                      content: const Text(
                        'This trip will be marked cancelled and removed from Resume Trip on Home.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Keep Trip'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: const Text('Cancel Trip'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true && context.mounted) {
                    ref.read(tourSessionProvider.notifier).cancelActiveTour();
                    context.go('/home');
                  }
                },
              ),
              const SizedBox(height: 10),
              AppButton(
                label: 'Back to live map',
                variant: AppButtonVariant.outlined,
                onPressed: () => context.go('/live-map'),
              ),
            ] else
              AppButton(
                label: 'Back to Home',
                onPressed: () => context.go('/home'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _statusBadge(StopStatus status) {
    return switch (status) {
      StopStatus.completed => StatusBadge.success('Completed'),
      StopStatus.upcoming => StatusBadge.primary('Upcoming'),
      StopStatus.skipped => StatusBadge.warning('Skipped'),
      StopStatus.replaced => StatusBadge.danger('Replaced'),
    };
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 2),
        Text(value, style: Theme.of(context).textTheme.titleMedium),
      ],
    );
  }
}
