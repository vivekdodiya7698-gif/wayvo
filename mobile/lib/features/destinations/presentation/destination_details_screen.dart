import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/location_image_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/weather_badge.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../planner/presentation/tour_provider.dart';
import '../data/destination_model.dart';
import 'destinations_provider.dart';

/// Destination Details, Special Information, History & Verified Visiting Schedules.
class DestinationDetailsScreen extends ConsumerStatefulWidget {
  const DestinationDetailsScreen({super.key, required this.destinationId});

  final String destinationId;

  @override
  ConsumerState<DestinationDetailsScreen> createState() =>
      _DestinationDetailsScreenState();
}

class _DestinationDetailsScreenState
    extends ConsumerState<DestinationDetailsScreen> {
  String _lang = 'en';
  bool _readMoreOverview = false;
  DateTime? _selectedTripDate;
  ScheduleDateStatus? _remoteDateCheck;

  Future<void> _checkTripDate(Destination dest) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedTripDate ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;

    final dateIso =
        '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';

    setState(() {
      _selectedTripDate = picked;
      _remoteDateCheck = dest.schedule?.evaluateForDate(picked);
    });

    // Recheck dynamically against MySQL schedule API if numeric DB destination
    if (int.tryParse(dest.id) != null) {
      try {
        final res = await ApiClient.instance.dio.get<Map<String, dynamic>>(
          '/destinations/${dest.id}/schedule',
          queryParameters: {'date': dateIso},
        );
        final cs =
            res.data?['data']?['schedule']?['currentStatus'] as Map<String, dynamic>?;
        if (cs != null && mounted) {
          setState(() {
            _remoteDateCheck = ScheduleDateStatus(
              status: cs['status']?.toString() ?? 'unavailable',
              label: cs['label']?.toString() ?? 'Timing information not available',
              todayTimings:
                  cs['todayTimings']?.toString() ?? 'Timing information not available',
              isClosedForDate: cs['isClosedForDate'] == true,
              warningMessage: cs['warningMessage']?.toString(),
            );
          });
        }
      } catch (_) {}
    }
  }

  StatusBadge _scheduleStatusBadge(String status, String label) {
    return switch (status) {
      'open_now' || 'open_scheduled' => StatusBadge.success(
          label,
          icon: Icons.check_circle_outline_rounded,
        ),
      'opening_soon' => StatusBadge.warning(
          label,
          icon: Icons.schedule_rounded,
        ),
      'closed_now' => StatusBadge.danger(
          label,
          icon: Icons.event_busy_rounded,
        ),
      _ => StatusBadge(
          label: 'Timing information not available',
          color: AppColors.textSecondary,
          backgroundColor: AppColors.background,
          icon: Icons.help_outline_rounded,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync =
        ref.watch(destinationDetailProvider(widget.destinationId));
    final cachedDest =
        ref.watch(destinationRepositoryProvider).getById(widget.destinationId);
    final dest = detailAsync.maybeWhen(
      data: (d) => d ?? cachedDest,
      orElse: () => cachedDest,
    );

    final selectedIds = ref.watch(selectedDestinationIdsProvider);
    final savedIds = ref.watch(savedDestinationIdsProvider);
    final user = ref.watch(authProvider).user;
    final useFahrenheit = user.useFahrenheit;

    if (dest == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Destination')),
        body: const Center(child: Text('Destination not found')),
      );
    }

    final isAdded = selectedIds.contains(dest.id);
    final isSaved = savedIds.contains(dest.id);
    final activeInfo = dest.specialInfo[_lang] ?? dest.specialInfo['en'];
    final schedule = dest.schedule;
    final activeStatus = _remoteDateCheck ??
        (schedule != null
            ? ScheduleDateStatus(
                status: schedule.currentStatus,
                label: schedule.currentStatusLabel,
                todayTimings: schedule.todayTimings,
                isClosedForDate: schedule.isTemporarilyClosed,
              )
            : ScheduleDateStatus(
                status: dest.openingHours.isEmpty ||
                        dest.openingHours == 'Timing information not available'
                    ? 'unavailable'
                    : 'open_scheduled',
                label: dest.isClosedToday
                    ? 'Closed Today'
                    : (dest.openingHours.isEmpty
                        ? 'Timing information not available'
                        : 'Scheduled Hours'),
                todayTimings: dest.openingHours.isEmpty
                    ? 'Timing information not available'
                    : dest.openingHours,
              ));

    final isGujarati = _lang == 'gu';
    final infoSections = <(String, String?)>[
      (
        isGujarati ? '૧. આ સ્થળ વિશે (About This Place)' : '1. About This Place',
        activeInfo?.aboutPlace ??
            (dest.description.isNotEmpty ? dest.description : null),
      ),
      (
        isGujarati
            ? '૨. આ સ્થળ કેમ ખાસ છે? (Why Special?)'
            : '2. Why Is This Place Special?',
        activeInfo?.whySpecial,
      ),
      (
        isGujarati ? '૩. ઇતિહાસ અને પૃષ્ઠભૂમિ' : '3. History & Background',
        activeInfo?.historyBackground ?? dest.history?.historicalBackground,
      ),
      (
        isGujarati ? '૪. ઐતિહાસિક મહત્વ' : '4. Historical Importance',
        activeInfo?.historicalImportance ?? dest.history?.importantEvents,
      ),
      (
        isGujarati
            ? '૫. સાંસ્કૃતિક અને ધાર્મિક મહત્વ'
            : '5. Cultural & Religious Importance',
        activeInfo?.culturalReligiousImportance ??
            dest.history?.culturalSignificance,
      ),
      (
        isGujarati ? '૬. પ્રખ્યાત આકર્ષણો' : '6. Famous Attractions',
        activeInfo?.famousAttractions,
      ),
      (
        isGujarati ? '૭. રસપ્રદ તથ્યો' : '7. Interesting Facts',
        activeInfo?.interestingFacts ?? dest.history?.famousFacts,
      ),
      (
        isGujarati
            ? '૮. સ્થાપત્ય અને અનોખી વિશેષતાઓ'
            : '8. Architecture, Nature or Unique Features',
        activeInfo?.architectureUniqueFeatures ?? dest.history?.architecture,
      ),
      (
        isGujarati ? '૯. મુલાકાત લેવાનો શ્રેષ્ઠ સમય' : '9. Best Time to Visit',
        activeInfo?.bestTimeToVisit,
      ),
      (
        isGujarati ? '૧૦. પ્રવાસ માટે ટિપ્સ' : '10. Travel Tips',
        activeInfo?.travelTips ?? dest.history?.touristTips,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(dest.name),
        actions: [
          if (user.isAdmin)
            IconButton(
              tooltip: 'Manage destination photos (Admin)',
              onPressed: () => _openAdminPhotoManager(
                context,
                ref,
                dest.id,
                dest.name,
                dest.photos,
              ),
              icon: const Icon(Icons.add_a_photo_outlined),
            ),
          IconButton(
            tooltip: isSaved ? 'Remove favourite' : 'Save favourite',
            onPressed: () =>
                ref.read(savedDestinationIdsProvider.notifier).toggle(dest.id),
            icon: Icon(
              isSaved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: isSaved ? AppColors.danger : AppColors.navy,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 11. Photo Gallery (cover + swipe carousel + fullscreen viewer)
              DestinationPhotoGallery(
                locationName: dest.name,
                city: dest.city,
                state: dest.stateName,
                latitude: dest.latitude,
                longitude: dest.longitude,
                destinationId: dest.id,
                initialImages: dest.photos,
                seedUrls: dest.photoUrls,
                height: 230,
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        StatusBadge.primary(dest.category),
                        if (dest.isIndoor)
                          StatusBadge.success(
                            'Indoor Safe',
                            icon: Icons.roofing_rounded,
                          ),
                      ],
                    ),
                  ),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'en', label: Text('EN')),
                      ButtonSegment(value: 'gu', label: Text('ગુજરાતી')),
                    ],
                    selected: {_lang},
                    onSelectionChanged: (sel) =>
                        setState(() => _lang = sel.first),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                dest.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 17,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${dest.city}, ${dest.stateName}${dest.address.isNotEmpty ? ' · ${dest.address}' : ''}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Weather Forecast Card
              AppCard(
                onTap: () => context.push('/weather/${dest.id}'),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: dest.weather.isRisky
                            ? AppColors.dangerLight
                            : AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        WeatherPill.iconForCondition(dest.weather.condition),
                        color: dest.weather.isRisky
                            ? AppColors.danger
                            : AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Forecast: ${dest.weather.condition}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 3),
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
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Accurate Opening, Closing & Visiting Schedule Card
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _scheduleStatusBadge(
                          activeStatus.status,
                          activeStatus.label,
                        ),
                        TextButton.icon(
                          onPressed: () => _checkTripDate(dest),
                          icon: const Icon(Icons.calendar_today_outlined, size: 15),
                          label: Text(
                            _selectedTripDate == null
                                ? 'Check Trip Date'
                                : '${_selectedTripDate!.day}/${_selectedTripDate!.month}',
                          ),
                        ),
                      ],
                    ),
                    if (activeStatus.warningMessage != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.dangerLight,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          activeStatus.warningMessage!,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _InfoRow(
                      icon: Icons.schedule_rounded,
                      label: _selectedTripDate == null
                          ? 'Opening hours'
                          : 'Selected date timings',
                      value: schedule != null
                          ? '${activeStatus.todayTimings} (${schedule.timezone})'
                          : activeStatus.todayTimings,
                    ),
                    if (schedule?.weeklyClosedDay != null &&
                        schedule!.weeklyClosedDay!.isNotEmpty) ...[
                      const Divider(height: 18),
                      _InfoRow(
                        icon: Icons.event_busy_outlined,
                        label: 'Weekly Closed Day',
                        value: schedule.weeklyClosedDay!,
                      ),
                    ],
                    if (schedule?.lunchBreakInfo != null &&
                        schedule!.lunchBreakInfo!.isNotEmpty) ...[
                      const Divider(height: 18),
                      _InfoRow(
                        icon: Icons.pause_circle_outline_rounded,
                        label: 'Midday / Lunch Break',
                        value: schedule.lunchBreakInfo!,
                      ),
                    ],
                    if (schedule?.lastEntryTime != null &&
                        schedule!.lastEntryTime!.isNotEmpty) ...[
                      const Divider(height: 18),
                      _InfoRow(
                        icon: Icons.login_rounded,
                        label: 'Last Entry Time',
                        value: schedule.lastEntryTime!,
                      ),
                    ],
                    if (schedule?.festivalSpecialTimings != null &&
                        schedule!.festivalSpecialTimings!.isNotEmpty) ...[
                      const Divider(height: 18),
                      _InfoRow(
                        icon: Icons.celebration_outlined,
                        label: 'Festival / Holiday Timings',
                        value: schedule.festivalSpecialTimings!,
                      ),
                    ],
                    const Divider(height: 18),
                    _InfoRow(
                      icon: Icons.confirmation_number_outlined,
                      label: 'Verified Entry Fee',
                      value: schedule?.entryFeeVerified ?? dest.ticketLabel,
                    ),
                    if (schedule?.requiredBookingInfo != null &&
                        schedule!.requiredBookingInfo!.isNotEmpty) ...[
                      const Divider(height: 18),
                      _InfoRow(
                        icon: Icons.book_online_outlined,
                        label: 'Booking Information',
                        value: schedule.requiredBookingInfo!,
                      ),
                    ],
                    const Divider(height: 18),
                    _InfoRow(
                      icon: Icons.timer_outlined,
                      label: 'Suggested visit duration',
                      value: '${dest.visitMinutes} minutes',
                    ),
                    const SizedBox(height: 8),
                    Text(
                      schedule?.isVerified == true
                          ? 'Verified (${schedule!.verificationSource ?? 'Official Schedule'}) · Last updated: ${schedule.lastVerifiedAt ?? 'Current'}'
                          : 'Unverified schedule notice — confirm local timings before departure.',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Discover This Place / Why Visit Section with Read More
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isGujarati ? 'આ સ્થળ શોધો' : 'Discover This Place',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (activeInfo != null) ...[
                    const SizedBox(width: 8),
                    StatusBadge(
                      label: activeInfo.isVerifiedCurated
                          ? 'Verified Info'
                          : 'AI Suggested',
                      color: activeInfo.isVerifiedCurated
                          ? AppColors.success
                          : AppColors.primary,
                      backgroundColor: activeInfo.isVerifiedCurated
                          ? AppColors.successLight
                          : AppColors.primaryLight,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeInfo?.whySpecial ??
                          activeInfo?.aboutPlace ??
                          (dest.description.isNotEmpty
                              ? dest.description
                              : 'Information coming soon.'),
                      maxLines: _readMoreOverview ? null : 4,
                      overflow:
                          _readMoreOverview ? null : TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    TextButton(
                      onPressed: () => setState(
                          () => _readMoreOverview = !_readMoreOverview),
                      child: Text(
                        _readMoreOverview ? 'Show less' : 'Read more',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // All 10 Expandable Information Sections
              Text(
                isGujarati
                    ? 'વિગતવાર માહિતી અને ઇતિહાસ'
                    : 'Destination History & Guide',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < infoSections.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ExpansionTile(
                      initiallyExpanded: i < 2,
                      title: Text(
                        infoSections[i].$1,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            infoSections[i].$2 != null &&
                                    infoSections[i].$2!.trim().isNotEmpty
                                ? infoSections[i].$2!
                                : 'Information coming soon.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 18),
              // Nearby approved attractions (e.g. Dwarka circuit cross-links)
              Builder(
                builder: (context) {
                  final repo = ref.read(destinationRepositoryProvider);
                  final nearby = dest.nearbyDestinationIds
                      .map(repo.getById)
                      .whereType<Destination>()
                      .toList();
                  if (nearby.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: AppCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nearby Attractions',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: nearby
                                .map(
                                  (n) => ActionChip(
                                    avatar: const Icon(
                                      Icons.place_outlined,
                                      size: 16,
                                      color: AppColors.primary,
                                    ),
                                    label: Text(
                                      n.name,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    onPressed: () =>
                                        context.push('/destination/${n.id}'),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/india-map'),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('View on Map'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push(
                        '/nearby?lat=${dest.latitude}&lng=${dest.longitude}&name=${Uri.encodeComponent(dest.name)}',
                      ),
                      icon: const Icon(Icons.explore_outlined, size: 18),
                      label: const Text('Nearby POIs'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppButton(
                label: isAdded
                    ? 'Added to itinerary (tap to remove)'
                    : 'Add to itinerary',
                variant: isAdded
                    ? AppButtonVariant.outlined
                    : AppButtonVariant.primary,
                icon: isAdded
                    ? Icons.check_circle_outline_rounded
                    : Icons.add_circle_outline_rounded,
                onPressed: () {
                  ref
                      .read(selectedDestinationIdsProvider.notifier)
                      .toggle(dest.id);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isAdded
                            ? 'Removed ${dest.name} from itinerary.'
                            : 'Added ${dest.name} to itinerary.',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAdminPhotoManager(
    BuildContext context,
    WidgetRef ref,
    String destinationId,
    String destinationName,
    List<LocationImage> currentPhotos,
  ) async {
    final urlCtrl = TextEditingController();
    final captionCtrl = TextEditingController();
    final attrCtrl = TextEditingController();
    var isPrimary = currentPhotos.isEmpty;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                AppTheme.screenPadding,
                16,
                AppTheme.screenPadding,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Admin Photo Manager · $destinationName',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: urlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Image URL',
                        hintText: 'https://...',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: captionCtrl,
                      decoration: const InputDecoration(labelText: 'Caption'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: attrCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Attribution / License',
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Set as primary photo'),
                      value: isPrimary,
                      onChanged: (v) => setSheetState(() => isPrimary = v),
                    ),
                    AppButton(
                      label: 'Add photo to destination',
                      onPressed: () async {
                        if (urlCtrl.text.trim().isEmpty) return;
                        try {
                          await ref.read(locationImageServiceProvider).addPhoto(
                                destinationId: destinationId,
                                photoUrl: urlCtrl.text.trim(),
                                caption: captionCtrl.text.trim(),
                                attribution: attrCtrl.text.trim(),
                                isPrimary: isPrimary,
                              );
                          ref.invalidate(destinationDetailProvider(destinationId));
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('Upload failed: $e')),
                            );
                          }
                        }
                      },
                    ),
                    if (currentPhotos.any((p) => p.id != null)) ...[
                      const Divider(height: 22),
                      Text(
                        'Stored DB Photos',
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      ...currentPhotos.where((p) => p.id != null).map(
                            (p) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: DestinationPhoto(
                                imageUrl: p.photoUrl,
                                title: p.caption ?? destinationName,
                                width: 48,
                                height: 48,
                                borderRadius: 8,
                              ),
                              title: Text(p.caption ?? 'Destination photo'),
                              subtitle: Text(
                                p.isPrimary ? 'Primary' : 'Gallery item',
                              ),
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.danger,
                                ),
                                onPressed: () async {
                                  await ref
                                      .read(locationImageServiceProvider)
                                      .deletePhoto(
                                        destinationId: destinationId,
                                        photoId: p.id!,
                                      );
                                  ref.invalidate(
                                    destinationDetailProvider(destinationId),
                                  );
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                },
                              ),
                            ),
                          ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 2),
              Text(value, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
      ],
    );
  }
}
