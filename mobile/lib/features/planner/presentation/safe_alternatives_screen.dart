import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/state/data_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/state_views.dart';
import '../../destinations/presentation/destinations_provider.dart';
import '../data/tour_model.dart';
import 'tour_provider.dart';

/// Screen 12: Safe Alternatives listing nearby indoor places with distance,
/// opening hours, "View" button, and option to swap into the active tour.
class SafeAlternativesScreen extends ConsumerWidget {
  const SafeAlternativesScreen({super.key, required this.stopId});

  final String stopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uiMode = ref.watch(uiStateProvider);
    final tour = ref.watch(tourSessionProvider).activeTour;
    final destRepo = ref.watch(destinationRepositoryProvider);

    TourStop? riskyStop;
    if (tour != null) {
      for (final s in tour.stops) {
        if (s.id == stopId) {
          riskyStop = s;
          break;
        }
      }
    }

    final alternatives = riskyStop != null
        ? destRepo.getIndoorAlternatives(riskyStop.destination)
        : destRepo.getAll().where((d) => d.isIndoor).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Safe alternatives')),
      body: SafeArea(
        child: StateAwareBody(
          mode: uiMode,
          emptyTitle: 'No indoor places nearby',
          emptyMessage: 'Try skipping this stop or keeping it for later.',
          onRetry: () => ref.read(uiStateProvider.notifier).retry(),
          child: ListView(
            padding: const EdgeInsets.all(AppTheme.screenPadding),
            children: [
              if (riskyStop != null) ...[
                AppCard(
                  backgroundColor: AppColors.primaryLight,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.roofing_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Open indoor places within 10 km of ${riskyStop.destination.name}',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              ...alternatives.map(
                (alt) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DynamicDestinationPhoto(
                              locationName: alt.name,
                              city: alt.city,
                              state: alt.stateName,
                              destinationId: alt.id,
                              imageUrl: alt.imageUrl,
                              seedUrls: alt.photoUrls,
                              width: 84,
                              height: 84,
                              borderRadius: 10,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  StatusBadge.success(
                                    alt.distanceHintKm != null
                                        ? '${alt.distanceHintKm} km away · Indoor'
                                        : 'Indoor Safe',
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    alt.name,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    alt.openingHours,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: AppButton(
                                label: 'View',
                                variant: AppButtonVariant.outlined,
                                onPressed: () =>
                                    context.push('/destination/${alt.id}'),
                              ),
                            ),
                            if (riskyStop != null) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: AppButton(
                                  label: 'Replace stop',
                                  variant: AppButtonVariant.success,
                                  onPressed: () {
                                    ref
                                        .read(tourSessionProvider.notifier)
                                        .replaceStopWithAlternative(
                                          riskyStop!.id,
                                          alt,
                                        );
                                    context.go('/live-map');
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
