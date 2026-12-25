import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../privacy/presentation/privacy_consent_provider.dart';
import '../data/fuel_calculator_model.dart';
import '../data/fuel_route_service.dart';
import '../data/live_sharing_service.dart';
import 'fuel_comparison_section.dart';
import 'tour_provider.dart';

/// Interactive Fuel Expense Calculator connected to OSRM road distance.
class FuelCalculatorSheet extends ConsumerStatefulWidget {
  const FuelCalculatorSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const FuelCalculatorSheet(),
    );
  }

  @override
  ConsumerState<FuelCalculatorSheet> createState() => _FuelCalculatorSheetState();
}

class _FuelCalculatorSheetState extends ConsumerState<FuelCalculatorSheet> {
  late final TextEditingController _mileageCtrl;
  late final TextEditingController _rateCtrl;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(fuelCalculatorProvider);
    _mileageCtrl = TextEditingController(text: cfg.mileage.toStringAsFixed(1));
    _rateCtrl = TextEditingController(text: cfg.fuelRateInr.toStringAsFixed(1));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pts = _collectActiveRoutePoints();
      if (pts.isNotEmpty) {
        ref.read(fuelRouteOverviewProvider.notifier).refreshForRoute(pts);
      }
    });
  }

  List<LatLng> _collectActiveRoutePoints() {
    final tour = ref.read(tourSessionProvider).activeTour;
    if (tour == null) return const [];
    if (tour.routePolyline.isNotEmpty) return tour.routePolyline;
    return [
      if (tour.startLatLng != null) tour.startLatLng!,
      ...tour.visibleStops.map((s) => s.latLng),
    ];
  }

  @override
  void dispose() {
    _mileageCtrl.dispose();
    _rateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(activeTourFuelSummaryProvider);
    final cfg = summary.config;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppTheme.screenPadding,
        16,
        AppTheme.screenPadding,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.local_gas_station_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Fuel expense calculator',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge.primary(
                  summary.isOsrmDistance ? 'OSRM Road' : 'Route km',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: FuelType.values.map((t) {
                return ChoiceChip(
                  label: Text(t.label),
                  selected: cfg.fuelType == t,
                  onSelected: (_) {
                    ref.read(fuelCalculatorProvider.notifier).setFuelType(t);
                    final updated = ref.read(fuelCalculatorProvider);
                    _mileageCtrl.text =
                        updated.efficiencyFor(t).toStringAsFixed(1);
                    _rateCtrl.text = updated.rateFor(t).toStringAsFixed(1);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _mileageCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Mileage (km/${cfg.fuelType.unit})',
                    ),
                    onChanged: (v) {
                      final parsed = double.tryParse(v);
                      if (parsed != null && parsed > 0) {
                        ref
                            .read(fuelCalculatorProvider.notifier)
                            .setMileage(parsed);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _rateCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Rate (₹/${cfg.fuelType.unit})',
                    ),
                    onChanged: (v) {
                      final parsed = double.tryParse(v);
                      if (parsed != null && parsed >= 0) {
                        ref
                            .read(fuelCalculatorProvider.notifier)
                            .setFuelRate(parsed);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Passengers:'),
                const SizedBox(width: 10),
                IconButton(
                  onPressed: cfg.passengerCount > 1
                      ? () => ref
                          .read(fuelCalculatorProvider.notifier)
                          .setPassengerCount(cfg.passengerCount - 1)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Text(
                  '${cfg.passengerCount}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                IconButton(
                  onPressed: () => ref
                      .read(fuelCalculatorProvider.notifier)
                      .setPassengerCount(cfg.passengerCount + 1),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FuelComparisonSection(
              summary: summary,
              routePoints: _collectActiveRoutePoints(),
            ),
            const SizedBox(height: 10),
            AppCard(
              backgroundColor: AppColors.primaryLight.withValues(alpha: 0.45),
              child: Column(
                children: [
                  _FuelRow(
                    label: 'Per km / Per person',
                    value:
                        '₹${summary.costPerKm.toStringAsFixed(1)}/km · ₹${summary.costPerPassenger.toStringAsFixed(0)}/person',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FuelRow extends StatelessWidget {
  const _FuelRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.navy,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

/// Live GPS Location Sharing Sheet using Geolocator + Express + Socket.IO + OSM web map.
class LiveSharingSheet extends ConsumerStatefulWidget {
  const LiveSharingSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const LiveSharingSheet(),
    );
  }

  @override
  ConsumerState<LiveSharingSheet> createState() => _LiveSharingSheetState();
}

class _LiveSharingSheetState extends ConsumerState<LiveSharingSheet> {
  int _expiryHours = 4;

  @override
  Widget build(BuildContext context) {
    final share = ref.watch(liveSharingProvider);

    return Padding(
      padding: const EdgeInsets.all(AppTheme.screenPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            Row(
              children: [
                const Icon(Icons.share_location_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Live GPS sharing (OSM)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(width: 8),
                share.isSharing
                    ? StatusBadge.success('Live')
                    : StatusBadge.primary('Socket.IO'),
              ],
            ),
          const SizedBox(height: 8),
          Text(
            'Share a secure OpenStreetMap live tracking link with family or friends. Updates broadcast in real time via Socket.IO.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          if (!share.isSharing) ...[
            Text('Link expiry', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [2, 4, 8].map((hrs) {
                return ChoiceChip(
                  label: Text('$hrs hours'),
                  selected: _expiryHours == hrs,
                  onSelected: (_) => setState(() => _expiryHours = hrs),
                );
              }).toList(),
            ),
            if (share.errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                share.errorMessage!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            ],
            const SizedBox(height: 16),
            AppButton(
              label: share.isConnecting
                  ? 'Starting live share...'
                  : 'Start live GPS sharing',
              icon: Icons.podcasts_rounded,
              onPressed: share.isConnecting
                  ? null
                  : () async {
                      final consent = ref.read(privacyConsentProvider);
                      if (!consent.liveLocationSharingConsent) {
                        final approved = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Confirm Live Location Sharing'),
                            content: const Text(
                              'Device GPS permission never implies consent to share your location with others. '
                              'Confirm that you want to create a private, expiring OpenStreetMap live link for people you send it to.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('I Consent & Start'),
                              ),
                            ],
                          ),
                        );
                        if (approved != true || !context.mounted) return;
                        await ref
                            .read(privacyConsentProvider.notifier)
                            .updateConsents(
                              liveLocationSharingConsent: true,
                              source: 'live_sharing_prompt',
                            );
                      }

                      if (!context.mounted) return;
                      final locStatus = await ref
                          .read(permissionProvider.notifier)
                          .requestWithContext(
                            context,
                            AppPermissionType.location,
                            lang: consent.preferredLang,
                            forcePromptIfPreviouslyDenied: true,
                          );
                      if (locStatus != AppPermissionStatus.granted) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Location permission required for live GPS broadcast.',
                              ),
                            ),
                          );
                        }
                        return;
                      }

                      await ref
                          .read(liveSharingProvider.notifier)
                          .startSharing(expiresInHours: _expiryHours);
                    },
            ),
          ] else ...[
            AppCard(
              backgroundColor: AppColors.successLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tracking link active',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    share.trackingUrl ?? '',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (share.lastUpdatedAt != null)
                    Text(
                      'Last updated: ${share.lastUpdatedAt!.toLocal().toString().substring(11, 19)}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  if (share.expiresAt != null)
                    Text(
                      'Expires at: ${share.expiresAt!.toLocal().toString().substring(0, 16)}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'WhatsApp',
                    variant: AppButtonVariant.success,
                    icon: Icons.chat_rounded,
                    onPressed: () async {
                      final ok = await ref
                          .read(liveSharingProvider.notifier)
                          .shareViaWhatsApp();
                      if (!ok && context.mounted) {
                        await ref
                            .read(liveSharingProvider.notifier)
                            .shareViaSystem();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Share link',
                    variant: AppButtonVariant.outlined,
                    icon: Icons.share_rounded,
                    onPressed: () =>
                        ref.read(liveSharingProvider.notifier).shareViaSystem(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Copy link',
                  onPressed: () async {
                    if (share.trackingUrl != null) {
                      await Clipboard.setData(
                        ClipboardData(text: share.trackingUrl!),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Tracking link copied')),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Stop sharing',
              variant: AppButtonVariant.danger,
              icon: Icons.stop_circle_outlined,
              onPressed: () =>
                  ref.read(liveSharingProvider.notifier).stopSharing(),
            ),
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
