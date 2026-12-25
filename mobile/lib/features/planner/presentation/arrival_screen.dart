import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import 'tour_provider.dart';

/// Screen 6: Arrival confirmation with photo, green check, "Destination reached",
/// next stop card, "Start navigation", and Undo check-in.
class ArrivalScreen extends ConsumerWidget {
  const ArrivalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(tourSessionProvider);
    final reachedStop = session.lastReachedStop;
    final nextStop = session.activeTour?.currentStop;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Arrival check-in'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          child: Column(
            children: [
              if (reachedStop != null)
                DynamicDestinationPhoto(
                  locationName: reachedStop.destination.name,
                  city: reachedStop.destination.city,
                  state: reachedStop.destination.stateName,
                  destinationId: reachedStop.destination.id,
                  imageUrl: reachedStop.destination.imageUrl,
                  seedUrls: reachedStop.destination.photoUrls,
                  height: 190,
                  borderRadius: AppTheme.cardRadius,
                ),
              const SizedBox(height: 20),
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.successLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 46,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                nextStop != null
                    ? 'Destination reached'
                    : 'Final destination reached',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                reachedStop != null
                    ? 'Checked in at ${reachedStop.destination.name}, ${reachedStop.destination.city}.'
                    : 'Your stop check-in has been recorded.',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 22),
              if (nextStop != null)
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusBadge.primary('Next stop · ${nextStop.etaLabel}'),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          DestinationPhoto(
                            imageUrl: nextStop.destination.imageUrl,
                            title: nextStop.destination.name,
                            width: 72,
                            height: 72,
                            borderRadius: 10,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nextStop.destination.name,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${nextStop.destination.city} · ${nextStop.driveKmFromPrev} km (${DurationFormatter.formatHoursMinutes(nextStop.driveMinutesFromPrev)})',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else
                AppCard(
                  backgroundColor: AppColors.successLight,
                  borderColor: AppColors.success.withValues(alpha: 0.3),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.emoji_events_rounded,
                        color: AppColors.success,
                        size: 32,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'All planned stops reached! Review your summary to complete the tour.',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              AppButton(
                label: nextStop != null ? 'Start navigation' : 'View tour summary',
                icon: nextStop != null
                    ? Icons.navigation_rounded
                    : Icons.summarize_outlined,
                onPressed: () {
                  if (nextStop != null) {
                    context.go('/live-map');
                  } else {
                    context.go('/tour-summary');
                  }
                },
              ),
              const SizedBox(height: 12),
              if (reachedStop != null)
                AppButton(
                  label: 'Undo check-in',
                  variant: AppButtonVariant.outlined,
                  icon: Icons.undo_rounded,
                  onPressed: () {
                    ref.read(tourSessionProvider.notifier).undoLastCheckIn();
                    context.go('/live-map');
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
