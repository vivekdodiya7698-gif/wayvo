import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../data/tour_model.dart';
import 'tour_provider.dart';

/// Screen 8: Skip Stop confirmation with next stop card, confirm and cancel buttons.
class SkipStopScreen extends ConsumerWidget {
  const SkipStopScreen({super.key, required this.stopId});

  final String stopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tour = ref.watch(tourSessionProvider).activeTour;
    TourStop? stopToSkip;
    if (tour != null) {
      for (final s in tour.stops) {
        if (s.id == stopId) {
          stopToSkip = s;
          break;
        }
      }
    }
    final nextStop = tour?.nextAfterCurrent;

    return Scaffold(
      appBar: AppBar(title: const Text('Skip stop')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          child: stopToSkip == null
              ? Center(
                  child: AppButton(
                    label: 'Back to map',
                    onPressed: () => context.pop(),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppCard(
                      backgroundColor: AppColors.dangerLight,
                      borderColor: AppColors.danger.withValues(alpha: 0.3),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.skip_next_rounded,
                            color: AppColors.danger,
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Skip ${stopToSkip.destination.name}?',
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'We will recalculate your route and ETAs from your current position.',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      nextStop != null
                          ? 'Your new next stop'
                          : 'Remaining itinerary',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    if (nextStop != null)
                      AppCard(
                        child: Row(
                          children: [
                            DestinationPhoto(
                              imageUrl: nextStop.destination.imageUrl,
                              title: nextStop.destination.name,
                              width: 82,
                              height: 82,
                              borderRadius: 10,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  StatusBadge.primary('Updated next stop'),
                                  const SizedBox(height: 6),
                                  Text(
                                    nextStop.destination.name,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${nextStop.destination.city} · ${nextStop.etaLabel}',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      AppCard(
                        child: Text(
                          'No other upcoming stops remain after skipping this stop.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    const Spacer(),
                    AppButton(
                      label: 'Confirm skip',
                      variant: AppButtonVariant.danger,
                      icon: Icons.check_rounded,
                      onPressed: () {
                        ref
                            .read(tourSessionProvider.notifier)
                            .skipStop(stopToSkip!.id);
                        context.go('/live-map');
                      },
                    ),
                    const SizedBox(height: 10),
                    AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.outlined,
                      onPressed: () => context.pop(),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
