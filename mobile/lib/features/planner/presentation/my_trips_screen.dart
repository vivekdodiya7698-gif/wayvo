import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../data/tour_model.dart';
import '../data/trip_expense_service.dart';
import 'tour_provider.dart';
import 'trip_expense_widgets.dart';

/// My Trips module (Section 24 of implement.txt):
/// Upcoming, Active, Completed, and Cancelled tabs.
class MyTripsScreen extends ConsumerStatefulWidget {
  const MyTripsScreen({super.key});

  @override
  ConsumerState<MyTripsScreen> createState() => _MyTripsScreenState();
}

class _MyTripsScreenState extends ConsumerState<MyTripsScreen> {
  TourStatus _selectedTab = TourStatus.active;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(tourSessionProvider);
    final allTours = <Tour>[
      if (session.activeTour != null) session.activeTour!,
      ...session.pastTours,
    ];

    final filtered = allTours.where((t) {
      if (_selectedTab == TourStatus.planned) {
        return t.status == TourStatus.planned;
      }
      if (_selectedTab == TourStatus.active) {
        return t.status == TourStatus.active || t.status == TourStatus.paused;
      }
      if (_selectedTab == TourStatus.completed) {
        return t.status == TourStatus.completed;
      }
      return t.status == TourStatus.cancelled;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('My trips'),
        actions: [
          IconButton(
            tooltip: 'Plan new trip',
            onPressed: () => context.go('/plan'),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.screenPadding,
                vertical: 8,
              ),
              child: Row(
                children: [
                  _TabPill(
                    label: 'Upcoming',
                    selected: _selectedTab == TourStatus.planned,
                    onTap: () =>
                        setState(() => _selectedTab = TourStatus.planned),
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: 'Active',
                    selected: _selectedTab == TourStatus.active,
                    onTap: () =>
                        setState(() => _selectedTab = TourStatus.active),
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: 'Completed',
                    selected: _selectedTab == TourStatus.completed,
                    onTap: () =>
                        setState(() => _selectedTab = TourStatus.completed),
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: 'Cancelled',
                    selected: _selectedTab == TourStatus.cancelled,
                    onTap: () =>
                        setState(() => _selectedTab = TourStatus.cancelled),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: AppCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.luggage_outlined,
                                size: 44,
                                color: AppColors.primary,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No ${_selectedTab.name == 'planned' ? 'upcoming' : _selectedTab.name} trips',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Plan a multi-destination route across India to get started.',
                                style: Theme.of(context).textTheme.bodyMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              AppButton(
                                label: 'Plan new tour',
                                onPressed: () => context.go('/plan'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(AppTheme.screenPadding),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final tour = filtered[index];
                        final isActive = tour.status == TourStatus.active;
                        final isPaused = tour.status == TourStatus.paused;
                        final isPlanned = tour.status == TourStatus.planned;
                        final isResumable = isActive || isPaused;
                        final tourExpenses = ref
                            .watch(tripExpensesProvider)
                            .expensesFor(tour);
                        final spentTotal = tourExpenses.fold<double>(
                          0,
                          (sum, e) => sum + e.amount,
                        );
                        return AppCard(
                          onTap: () => isResumable
                              ? context.push('/live-map')
                              : context.push('/tour-summary?tourId=${tour.id}'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      LocationFormatter.formatTripTitle(
                                        tour.title,
                                        startNameHint: tour.startName,
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  if (isActive)
                                    StatusBadge.success('Active')
                                  else if (isPaused)
                                    StatusBadge.warning('Paused')
                                  else if (isPlanned)
                                    StatusBadge.primary('Planned')
                                  else if (tour.status == TourStatus.cancelled)
                                    StatusBadge.danger('Cancelled')
                                  else
                                    StatusBadge.primary('Completed'),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${tour.dateLabel} · ${tour.totalKm} km · ${tour.visibleStops.length} stops',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.receipt_long_rounded,
                                    size: 15,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      tourExpenses.isEmpty
                                          ? 'No expenses recorded yet'
                                          : 'Spent: ₹${spentTotal.toStringAsFixed(0)} (${tourExpenses.length} items)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => context.push(
                                        isResumable
                                            ? '/tour-summary'
                                            : '/tour-summary?tourId=${tour.id}',
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 40),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                      ),
                                      child: const Text('Summary'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => showModalBottomSheet<void>(
                                        context: context,
                                        isScrollControlled: true,
                                        useSafeArea: true,
                                        builder: (_) => DraggableScrollableSheet(
                                          initialChildSize: 0.85,
                                          maxChildSize: 0.95,
                                          minChildSize: 0.5,
                                          expand: false,
                                          builder: (ctx, sc) => ListView(
                                            controller: sc,
                                            padding: const EdgeInsets.all(16),
                                            children: [
                                              TripExpenseTrackerCard(tour: tour),
                                            ],
                                          ),
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 40),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.account_balance_wallet_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Expenses'),
                                    ),
                                  ),
                                  if (isResumable) ...[
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: () {
                                          if (isPaused) {
                                            ref
                                                .read(tourSessionProvider
                                                    .notifier)
                                                .resumeActiveTour();
                                          }
                                          context.push('/live-map');
                                        },
                                        style: ElevatedButton.styleFrom(
                                          minimumSize: const Size(0, 40),
                                        ),
                                        child: const Text('Resume Trip'),
                                      ),
                                    ),
                                  ] else if (isPlanned) ...[
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: () {
                                          ref
                                              .read(
                                                  tourSessionProvider.notifier)
                                              .startPlannedTour();
                                          context.push('/live-map');
                                        },
                                        style: ElevatedButton.styleFrom(
                                          minimumSize: const Size(0, 40),
                                        ),
                                        child: const Text('Start Trip'),
                                      ),
                                    ),
                                  ],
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
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}
