import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/config/app_config_provider.dart';
import '../../../core/constants/brand_constants.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/state/data_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/wayvo_logo.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../destinations/presentation/destinations_provider.dart';
import '../../planner/presentation/tour_provider.dart';
import '../../privacy/presentation/privacy_consent_provider.dart';
import '../../stays/presentation/stays_provider.dart';

/// Profile & Settings with backend sync indicator, guest sign-in prompt,
/// edit profile, alert/unit toggles, tour history, UI state switcher, and logout.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final ImagePicker _imagePicker = ImagePicker();

  Future<void> _pickProfilePhoto(ImageSource source) async {
    final permType = source == ImageSource.camera
        ? AppPermissionType.camera
        : AppPermissionType.photos;
    final status = await ref
        .read(permissionProvider.notifier)
        .requestWithContext(
          context,
          permType,
          lang: ref.read(privacyConsentProvider).preferredLang,
          forcePromptIfPreviouslyDenied: true,
        );
    if (!mounted) return;

    if (status != AppPermissionStatus.granted) {
      final fallbackMsg = source == ImageSource.camera
          ? 'Camera denied — choose a photo from Gallery or keep initials.'
          : 'Gallery access skipped — continuing with profile initials.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(fallbackMsg),
          action: source == ImageSource.camera
              ? SnackBarAction(
                  label: 'Try Gallery',
                  onPressed: () => _pickProfilePhoto(ImageSource.gallery),
                )
              : null,
        ),
      );
      return;
    }

    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 640,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        await ref
            .read(authProvider.notifier)
            .updateProfile(localAvatarPath: picked.path);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo picker unavailable; keeping initials avatar.'),
          ),
        );
      }
    }
  }

  void _openAvatarOptionsSheet() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined,
                    color: AppColors.primary),
                title: const Text('Take Photo (Camera)'),
                subtitle: const Text('Requests camera access only now'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickProfilePhoto(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined,
                    color: AppColors.primary),
                title: const Text('Choose from Gallery'),
                subtitle: const Text('Uses platform photo picker'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickProfilePhoto(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('Use Initials Avatar (No Photo)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  ref
                      .read(authProvider.notifier)
                      .updateProfile(clearAvatar: true);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openEditNameDialog(String currentName, String currentMobile) {
    final nameCtrl = TextEditingController(text: currentName);
    final mobileCtrl = TextEditingController(text: currentMobile);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit profile'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Full name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: mobileCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile number'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (nameCtrl.text.trim().isNotEmpty) {
                ref.read(authProvider.notifier).updateProfile(
                      name: nameCtrl.text.trim(),
                      mobileNumber: mobileCtrl.text.trim(),
                    );
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final pastTours = ref.watch(tourSessionProvider).pastTours;
    final uiMode = ref.watch(uiStateProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          children: [
            AppCard(
              child: Row(
                children: [
                  InkWell(
                    onTap: auth.isGuest ? null : _openAvatarOptionsSheet,
                    borderRadius: BorderRadius.circular(32),
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: AppColors.primaryLight,
                          backgroundImage: user.localAvatarPath != null &&
                                  File(user.localAvatarPath!).existsSync()
                              ? FileImage(File(user.localAvatarPath!))
                              : null,
                          child: user.localAvatarPath == null ||
                                  !File(user.localAvatarPath!).existsSync()
                              ? Text(
                                  user.name.isNotEmpty
                                      ? user.name[0].toUpperCase()
                                      : 'W',
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                )
                              : null,
                        ),
                        if (!auth.isGuest)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                color: Colors.white,
                                size: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                user.name,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            auth.isBackendSynced
                                ? StatusBadge.success('MySQL Synced')
                                : (auth.isGuest
                                    ? StatusBadge.warning('Guest')
                                    : StatusBadge.primary('Local')),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user.email,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (user.mobileNumber.isNotEmpty)
                          Text(
                            user.mobileNumber,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                      ],
                    ),
                  ),
                  if (!auth.isGuest)
                    IconButton(
                      tooltip: 'Edit profile',
                      onPressed: () =>
                          _openEditNameDialog(user.name, user.mobileNumber),
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: AppColors.primary,
                      ),
                    ),
                ],
              ),
            ),
            if (auth.isGuest) ...[
              const SizedBox(height: 12),
              AppCard(
                backgroundColor: AppColors.primaryLight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Guest Mode Active',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sign in or create an account to save trips, vehicles, and favourites to MySQL.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      label: 'Log in / Register',
                      onPressed: () => context.go('/auth?mode=login'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'DEMO & TESTING',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    letterSpacing: 0.4,
                  ),
            ),
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.tempGreen.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.thunderstorm_rounded,
                          color: AppColors.tempGreen,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Weather Alert Demo',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Test temperature alerts and emergency siren.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => context.push('/weather-testing'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.tempGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.science_outlined, size: 19),
                      label: const Text(
                        'Open Weather Testing',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Alert & unit settings',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Weather alerts'),
                    subtitle: const Text('Push & banner alerts before arrival'),
                    value: user.alertsEnabled,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) async {
                      final messenger = ScaffoldMessenger.of(context);
                      if (v) {
                        final notifStatus = await ref
                            .read(permissionProvider.notifier)
                            .requestWithContext(
                              context,
                              AppPermissionType.notifications,
                              lang: ref.read(privacyConsentProvider).preferredLang,
                              forcePromptIfPreviouslyDenied: true,
                            );
                        if (notifStatus != AppPermissionStatus.granted &&
                            mounted) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Notifications denied — weather warnings will still show inside the app.',
                              ),
                            ),
                          );
                        }
                      }
                      await ref
                          .read(privacyConsentProvider.notifier)
                          .updateConsents(
                            weatherAlertsConsent: v,
                            source: 'settings',
                          );
                    },
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Severe-only for indoor places'),
                    subtitle: const Text('Ignore mild rain for indoor stops'),
                    value: user.severeOnlyForIndoor,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) => ref
                        .read(authProvider.notifier)
                        .updateProfile(severeOnlyForIndoor: v),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.science_outlined,
                      color: AppColors.primary,
                    ),
                    title: const Text('Test Weather Alerts'),
                    subtitle: const Text(
                      'Offline Blue / Green / Yellow / Orange popup tester',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/weather-testing'),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Use Fahrenheit (°F)'),
                    subtitle: const Text('Default is Celsius (°C)'),
                    value: user.useFahrenheit,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) => ref
                        .read(authProvider.notifier)
                        .updateProfile(useFahrenheit: v),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Use miles (mi)'),
                    subtitle: const Text('Default is kilometres (km)'),
                    value: user.useMiles,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) => ref
                        .read(authProvider.notifier)
                        .updateProfile(useMiles: v),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Dark theme'),
                    subtitle: const Text('Switch light/dark appearance'),
                    value: ref.watch(appConfigProvider).isDarkMode,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) =>
                        ref.read(appConfigProvider.notifier).toggleDarkMode(v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.admin_panel_settings_outlined,
                        color: AppColors.primary),
                    title: const Text('Permissions & Privacy'),
                    subtitle: const Text(
                      'Location, camera, photos, mic, notifications & consents',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/privacy-settings'),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.menu_book_outlined, color: AppColors.primary),
                    title: const Text('Help, Travel Tips & Policies'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      final pages = ref.read(appConfigProvider).contentPages;
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (ctx) => ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(20),
                          children: [
                            Text(
                              '${BrandConstants.appName} Info & FAQ',
                              style: Theme.of(ctx).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            if (pages.isEmpty)
                              const Text(
                                '${BrandConstants.appName} uses OpenStreetMap, OSRM, OpenWeatherMap, and Wikimedia Commons to help you plan road trips responsibly.',
                              )
                            else
                              for (final p in pages) ...[
                                Text(
                                  p.title,
                                  style: Theme.of(ctx).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(p.body),
                                const Divider(height: 20),
                              ],
                          ],
                        ),
                      );
                    },
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.support_agent_outlined, color: AppColors.primary),
                    title: const Text('Contact Support / Send Feedback'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      final subjCtrl = TextEditingController();
                      final msgCtrl = TextEditingController();
                      showDialog<void>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Send Feedback / Support'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextField(
                                controller: subjCtrl,
                                decoration: const InputDecoration(labelText: 'Subject'),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: msgCtrl,
                                maxLines: 3,
                                decoration: const InputDecoration(labelText: 'Message'),
                              ),
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dCtx).pop(),
                              child: const Text('Cancel'),
                            ),
                            ElevatedButton(
                              onPressed: () async {
                                try {
                                  await ApiClient.instance.dio.post<void>(
                                    '/support/tickets',
                                    data: {
                                      'subject': subjCtrl.text.trim(),
                                      'message': msgCtrl.text.trim(),
                                      'category': 'feedback',
                                    },
                                  );
                                } catch (_) {}
                                if (dCtx.mounted) Navigator.of(dCtx).pop();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Ticket sent to Support Team'),
                                    ),
                                  );
                                }
                              },
                              child: const Text('Submit'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (!auth.isGuest) ...[
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person_off_outlined, color: AppColors.danger),
                      title: const Text('Deactivate Account'),
                      onTap: () async {
                        await ref.read(authProvider.notifier).deactivateAccount();
                        if (context.mounted) context.go('/auth?mode=login');
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Tour history',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            if (pastTours.isEmpty)
              AppCard(
                child: Text(
                  'No completed tours yet.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              ...pastTours.map(
                (t) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    onTap: () => context.push('/tour-summary?tourId=${t.id}'),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.history_rounded,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                '${t.dateLabel} · ${t.totalKm} km',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Builder(
              builder: (context) {
                final stays = ref.watch(staysProvider);
                final selectedIds = ref.watch(selectedDestinationIdsProvider);
                final repo = ref.watch(destinationRepositoryProvider);
                final savedDests = selectedIds
                    .map(repo.getById)
                    .whereType<dynamic>()
                    .toList();
                final hasAnyFav = savedDests.isNotEmpty ||
                    stays.favouriteHotels.isNotEmpty ||
                    stays.favouriteRestaurants.isNotEmpty;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saved & Favourite Places',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    if (!hasAnyFav)
                      AppCard(
                        child: Text(
                          'Bookmark hotels, restaurants, or trip stops to see them here with location photos.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      )
                    else
                      SizedBox(
                        height: 146,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final d in savedDests)
                              Container(
                                width: 140,
                                margin: const EdgeInsets.only(right: 10),
                                child: AppCard(
                                  padding: const EdgeInsets.all(8),
                                  onTap: () =>
                                      context.push('/destination/${d.id}'),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      DynamicDestinationPhoto(
                                        locationName: d.name as String,
                                        city: d.city as String,
                                        state: d.stateName as String,
                                        latitude: d.latitude as double,
                                        longitude: d.longitude as double,
                                        destinationId: d.id as String,
                                        imageUrl: d.imageUrl as String,
                                        seedUrls: d.photoUrls as List<String>,
                                        height: 76,
                                        borderRadius: 8,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        d.name as String,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      Text(
                                        d.city as String,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            for (final h in stays.favouriteHotels)
                              Container(
                                width: 140,
                                margin: const EdgeInsets.only(right: 10),
                                child: AppCard(
                                  padding: const EdgeInsets.all(8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      DynamicDestinationPhoto(
                                        locationName: h.name,
                                        city: h.address,
                                        latitude: h.latitude,
                                        longitude: h.longitude,
                                        imageUrl: h.primaryImageUrl ?? '',
                                        height: 76,
                                        borderRadius: 8,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        h.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      const Text(
                                        'Favourite Hotel',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            for (final r in stays.favouriteRestaurants)
                              Container(
                                width: 140,
                                margin: const EdgeInsets.only(right: 10),
                                child: AppCard(
                                  padding: const EdgeInsets.all(8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      DynamicDestinationPhoto(
                                        locationName: r.name,
                                        city: r.address,
                                        latitude: r.latitude,
                                        longitude: r.longitude,
                                        imageUrl: r.primaryImageUrl ?? '',
                                        height: 76,
                                        borderRadius: 8,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        r.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      const Text(
                                        'Favourite Food',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFFE65100),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Text(
              'Test UI states',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: UiStateMode.values.map((m) {
                return ChoiceChip(
                  label: Text(m.name),
                  selected: uiMode == m,
                  onSelected: (_) =>
                      ref.read(uiStateProvider.notifier).setMode(m),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Text(
              'About ${BrandConstants.appName}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            AppCard(
              child: Row(
                children: [
                  const WayvoLogo(height: 40),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          BrandConstants.appName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          BrandConstants.tagline,
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Version ${BrandConstants.version} · Smart weather-aware travel companion',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            AppButton(
              label: auth.isGuest ? 'Sign in' : 'Log out',
              variant: auth.isGuest
                  ? AppButtonVariant.primary
                  : AppButtonVariant.danger,
              icon: Icons.logout_rounded,
              onPressed: () async {
                await ref.read(authProvider.notifier).logout();
                if (context.mounted) {
                  context.go('/auth?mode=login');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
