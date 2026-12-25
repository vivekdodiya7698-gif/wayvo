import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../data/fuel_calculator_model.dart';
import '../data/fuel_route_service.dart';

/// Shared widget rendering:
/// 1) Selected vehicle highlight + 4-fuel price strip with source, location & timestamp
/// 2) 4-row Estimated Trip Cost Comparison table (Petrol, Diesel, CNG, EV Charging)
/// 3) Per-fuel configurable efficiency & rate editor
/// 4) Fuel & EV charging stations along the route (honest verified vs regional separation)
class FuelComparisonSection extends ConsumerStatefulWidget {
  const FuelComparisonSection({
    super.key,
    required this.summary,
    this.routePoints = const [],
    this.compact = false,
  });

  final ActiveTourFuelSummary summary;
  final List<LatLng> routePoints;
  final bool compact;

  @override
  ConsumerState<FuelComparisonSection> createState() =>
      _FuelComparisonSectionState();
}

class _FuelComparisonSectionState
    extends ConsumerState<FuelComparisonSection> {
  String _stationFilter = 'all'; // all | fuel | ev

  IconData _iconFor(FuelType type) {
    return switch (type) {
      FuelType.petrol => Icons.local_gas_station_rounded,
      FuelType.diesel => Icons.local_shipping_outlined,
      FuelType.cng => Icons.propane_tank_outlined,
      FuelType.ev => Icons.ev_station_rounded,
    };
  }

  String _formatUpdated(DateTime? dt) {
    if (dt == null) return 'Reference schedule';
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} $hh:$mm';
  }

  Future<void> _openEditAllEfficienciesDialog() async {
    final cfg = ref.read(fuelCalculatorProvider);
    final effCtrls = {
      for (final t in FuelType.values)
        t: TextEditingController(
          text: cfg.efficiencyFor(t).toStringAsFixed(1),
        ),
    };
    final rateCtrls = {
      for (final t in FuelType.values)
        t: TextEditingController(
          text: cfg.rateFor(t).toStringAsFixed(2),
        ),
    };

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vehicle Efficiencies & Rates'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final t in FuelType.values) ...[
                  Row(
                    children: [
                      Icon(_iconFor(t), size: 18, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(
                        t.label,
                        style: Theme.of(ctx).textTheme.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: effCtrls[t],
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Mileage (${t.efficiencyUnitLabel})',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: rateCtrls[t],
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Price (${t.priceUnitLabel})',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final notifier = ref.read(fuelCalculatorProvider.notifier);
              for (final t in FuelType.values) {
                final eff = double.tryParse(effCtrls[t]!.text.trim());
                if (eff != null && eff > 0) {
                  notifier.setEfficiencyFor(t, eff);
                }
                final rate = double.tryParse(rateCtrls[t]!.text.trim());
                if (rate != null && rate >= 0) {
                  notifier.setRateFor(t, rate);
                }
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    for (final c in effCtrls.values) {
      c.dispose();
    }
    for (final c in rateCtrls.values) {
      c.dispose();
    }
  }

  Future<void> _openStationDirections(RouteFuelStation station) async {
    final uri = Uri.parse(
      'https://www.openstreetmap.org/?mlat=${station.latitude}&mlon=${station.longitude}#map=16/${station.latitude}/${station.longitude}',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final cfg = summary.config;
    final overview = ref.watch(fuelRouteOverviewProvider);
    final selectedEntry = summary.comparisons.firstWhere(
      (c) => c.isSelected,
      orElse: () => summary.comparisons.first,
    );

    final filteredStations = overview.stations.where((s) {
      if (_stationFilter == 'ev') return s.isEvCharging;
      if (_stationFilter == 'fuel') return !s.isEvCharging;
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Selected Vehicle Highlight Card
        AppCard(
          backgroundColor: AppColors.primaryLight.withValues(alpha: 0.72),
          borderColor: AppColors.primary.withValues(alpha: 0.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_iconFor(cfg.fuelType), color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Selected: ${cfg.fuelType.label}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  StatusBadge.primary('Selected Vehicle'),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '₹${selectedEntry.totalCostInr.toStringAsFixed(0)} (est.)',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${summary.distanceKm.toStringAsFixed(1)} km · ${selectedEntry.estimatedConsumption.toStringAsFixed(2)} ${cfg.fuelType.unit} @ ${selectedEntry.efficiency.toStringAsFixed(1)} ${cfg.fuelType.efficiencyUnitLabel}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openEditAllEfficienciesDialog,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: const Text('Edit Mileages'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. Estimated Trip Cost Comparison Card (All 4 Fuel Types Together)
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Estimated Trip Cost Comparison',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  StatusBadge.success(
                    '${summary.distanceKm.toStringAsFixed(1)} km',
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Rates: ${cfg.rateLocationLabel} · ${cfg.rateSource} · Updated ${_formatUpdated(cfg.ratesUpdatedAt ?? overview.updatedAt)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        'Fuel Type',
                        style: TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Price',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'Est. Consumption',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Total Cost',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              ...summary.comparisons.map((row) {
                final t = row.fuelType;
                return InkWell(
                  onTap: () =>
                      ref.read(fuelCalculatorProvider.notifier).setFuelType(t),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                    decoration: BoxDecoration(
                      color: row.isSelected
                          ? AppColors.primaryLight.withValues(alpha: 0.6)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: row.isSelected
                            ? AppColors.primary
                            : AppColors.border.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Row(
                            children: [
                              Icon(
                                _iconFor(t),
                                size: 16,
                                color: row.isSelected
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: row.isSelected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: row.isSelected
                                            ? AppColors.primary
                                            : null,
                                      ),
                                    ),
                                    Text(
                                      '${row.efficiency.toStringAsFixed(1)} ${t.efficiencyUnitLabel}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            '₹${row.pricePerUnitInr.toStringAsFixed(1)}/${t.unit}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            '${row.estimatedConsumption.toStringAsFixed(1)} ${t.unit}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            '₹${row.totalCostInr.toStringAsFixed(0)}',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: row.isSelected
                                  ? AppColors.primary
                                  : AppColors.navy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 8),
              Text(
                'Approximate estimates using current route distance, your configured vehicle efficiency, and regional reference tariffs — not guaranteed actual expenses.',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),

        // 3. Fuel & EV Charging Stations Along Route
        if (!widget.compact || overview.stations.isNotEmpty || overview.isLoading) ...[
          const SizedBox(height: 10),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.ev_station_rounded,
                        color: AppColors.primary, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Fuel & EV Stations Along Route',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (overview.isLoading)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else if (widget.routePoints.isNotEmpty)
                      IconButton(
                        tooltip: 'Refresh stations',
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        onPressed: () => ref
                            .read(fuelRouteOverviewProvider.notifier)
                            .refreshForRoute(widget.routePoints, force: true),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text('All (${overview.stations.length})'),
                      selected: _stationFilter == 'all',
                      onSelected: (_) => setState(() => _stationFilter = 'all'),
                    ),
                    ChoiceChip(
                      label: const Text('Petrol / Diesel / CNG'),
                      selected: _stationFilter == 'fuel',
                      onSelected: (_) =>
                          setState(() => _stationFilter = 'fuel'),
                    ),
                    ChoiceChip(
                      label: const Text('EV Charging'),
                      selected: _stationFilter == 'ev',
                      onSelected: (_) => setState(() => _stationFilter = 'ev'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (filteredStations.isEmpty)
                  Text(
                    overview.isLoading
                        ? 'Scanning OpenStreetMap fuel pumps and EV chargers along route...'
                        : (overview.errorMessage ??
                            'No OSM stations cached for this segment yet — regional estimated prices are displayed in the comparison table above.'),
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  ...filteredStations.take(6).map((st) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            st.isEvCharging
                                ? Icons.ev_station_rounded
                                : Icons.local_gas_station_rounded,
                            color: st.isEvCharging
                                ? AppColors.success
                                : AppColors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  st.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  '${st.supportedFuels.map((f) => f.label).join(', ')} · ${st.distanceFromRouteKm} km from route',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  st.hasVerifiedStationPrice
                                      ? 'Verified station tariff: ${st.verifiedPriceLabel}'
                                      : st.priceStatusNote,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'View on OSM',
                            icon: const Icon(Icons.directions_outlined,
                                color: AppColors.primary),
                            onPressed: () => _openStationDirections(st),
                          ),
                        ],
                      ),
                    );
                  }),
                Text(
                  overview.attribution,
                  style: const TextStyle(
                      fontSize: 10.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
