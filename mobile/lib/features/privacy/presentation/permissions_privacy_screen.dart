import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import 'privacy_consent_provider.dart';

/// Dedicated Settings -> Permissions & Privacy screen.
/// Shows real OS status per permission, allows contextual enable / Settings navigation,
/// separates OS permissions from feature consents, and displays policies & audit logs.
class PermissionsPrivacyScreen extends ConsumerStatefulWidget {
  const PermissionsPrivacyScreen({super.key});

  @override
  ConsumerState<PermissionsPrivacyScreen> createState() =>
      _PermissionsPrivacyScreenState();
}

class _PermissionsPrivacyScreenState
    extends ConsumerState<PermissionsPrivacyScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(permissionProvider.notifier).refreshAllStatuses();
      ref.read(privacyConsentProvider.notifier).loadForCurrentUser();
    });
  }

  StatusBadge _statusBadge(AppPermissionStatus status, String lang) {
    final isGu = lang == 'gu';
    return switch (status) {
      AppPermissionStatus.granted => StatusBadge.success(
          isGu ? 'મંજૂર (Granted)' : 'Granted',
          icon: Icons.check_circle_outline_rounded,
        ),
      AppPermissionStatus.denied => StatusBadge.warning(
          isGu ? 'નકાર્યું (Denied)' : 'Denied',
          icon: Icons.cancel_outlined,
        ),
      AppPermissionStatus.permanentlyDenied => StatusBadge.danger(
          isGu ? 'કાયમી બંધ' : 'Permanently Denied',
          icon: Icons.block_rounded,
        ),
      AppPermissionStatus.restricted => StatusBadge.danger(
          isGu ? 'પ્રતિબંધિત' : 'Restricted',
          icon: Icons.lock_outline_rounded,
        ),
      AppPermissionStatus.notRequested => StatusBadge.primary(
          isGu ? 'પૂછેલ નથી' : 'Not Requested',
          icon: Icons.help_outline_rounded,
        ),
    };
  }

  void _showPolicyDialog(String title, String body) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snap = ref.watch(permissionProvider);
    final consent = ref.watch(privacyConsentProvider);
    final lang = consent.preferredLang;
    final isGu = lang == 'gu';

    return Scaffold(
      appBar: AppBar(
        title: Text(isGu ? 'પરવાનગીઓ અને ગોપનીયતા' : 'Permissions & Privacy'),
        actions: [
          IconButton(
            tooltip: isGu ? 'સ્થિતિ તાજી કરો' : 'Refresh status',
            onPressed: () =>
                ref.read(permissionProvider.notifier).refreshAllStatuses(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'en', label: Text('EN')),
                ButtonSegment(value: 'gu', label: Text('ગુજ')),
              ],
              selected: {lang},
              onSelectionChanged: (sel) {
                ref.read(privacyConsentProvider.notifier).setLanguage(sel.first);
              },
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          children: [
            if (snap.recentlyRevoked.isNotEmpty) ...[
              AppCard(
                backgroundColor: AppColors.warningLight,
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: AppColors.warning),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isGu
                            ? 'તમે ઉપકરણની સેટિંગ્સમાંથી અમુક પરવાનગી બંધ કરી છે. નીચે વિકલ્પો તપાસો.'
                            : 'Permission status changed from Device Settings: ${snap.recentlyRevoked.map((t) => kPermissionCatalog[t]!.title(lang)).join(', ')}.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              isGu ? 'ઉપકરણ પરવાનગીઓ (Device Permissions)' : 'Device Permissions',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              isGu
                  ? 'દરેક પરવાનગી વૈકલ્પિક છે અને ફક્ત સંબંધિત સુવિધા માટે જ વપરાય છે.'
                  : 'Operating system statuses refresh automatically when returning from Settings.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            ...AppPermissionType.values.map((type) {
              final info = kPermissionCatalog[type]!;
              final status = snap.statusOf(type);
              final isGranted = status == AppPermissionStatus.granted;
              final isPermDenied =
                  status == AppPermissionStatus.permanentlyDenied;
              final isRestricted = status == AppPermissionStatus.restricted;

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(info.icon,
                                color: AppColors.primary, size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              info.title(lang),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          _statusBadge(status, lang),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        info.purpose(lang),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${isGu ? "જ્યારે નકારવામાં આવે ત્યારે: " : "When denied: "}${info.deniedAlternative(lang)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      if (type != AppPermissionType.internet &&
                          !info.usesScopedPickerOnly) ...[
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (isPermDenied || isGranted)
                              OutlinedButton.icon(
                                onPressed: () => ref
                                    .read(permissionProvider.notifier)
                                    .openDeviceSettings(),
                                icon: const Icon(Icons.settings_outlined,
                                    size: 16),
                                label: Text(
                                  isGu
                                      ? 'સેટિંગ્સ ખોલો'
                                      : (isGranted
                                          ? 'Manage in Settings'
                                          : 'Open Device Settings'),
                                ),
                              )
                            else if (!isRestricted)
                              FilledButton.icon(
                                onPressed: () async {
                                  await ref
                                      .read(permissionProvider.notifier)
                                      .requestWithContext(
                                        context,
                                        type,
                                        lang: lang,
                                        forcePromptIfPreviouslyDenied: true,
                                      );
                                },
                                icon: const Icon(
                                    Icons.verified_user_outlined,
                                    size: 16),
                                label: Text(
                                  isGu ? 'ચાલુ કરો (Enable)' : 'Enable',
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 16),
            Text(
              isGu
                  ? 'વૈકલ્પિક સુવિધા સંમતિઓ (Feature Consents)'
                  : 'Optional Feature Consents',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              isGu
                  ? 'GPS પરવાનગી આપવાનો અર્થ એ નથી કે તમારું સ્થાન અન્ય સાથે શેર થશે. શેરિંગ માટે અલગ સંમતિ જરૂરી છે.'
                  : 'OS location permission never implies consent to share your live location. Manage optional consents below (Version ${consent.consentVersion}).',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isGu
                          ? 'લાઈવ લોકેશન શેરિંગ સંમતિ'
                          : 'Live Location Sharing Consent',
                    ),
                    subtitle: Text(
                      consent.liveLocationConsentAt != null
                          ? 'Recorded: ${consent.liveLocationConsentAt!.toLocal().toString().substring(0, 16)}'
                          : (isGu
                              ? 'ફક્ત તમારી સ્પષ્ટ મંજૂરી પછી જ શેરિંગ લિંક બનશે'
                              : 'Required before creating any live tracking link'),
                    ),
                    value: consent.liveLocationSharingConsent,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) async {
                      if (!v) {
                        await ref
                            .read(privacyConsentProvider.notifier)
                            .withdrawConsent('live_location_sharing');
                      } else {
                        await ref
                            .read(privacyConsentProvider.notifier)
                            .updateConsents(
                              liveLocationSharingConsent: true,
                              source: 'settings',
                            );
                      }
                    },
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isGu
                          ? 'બેકગ્રાઉન્ડ ટ્રિપ ટ્રેકિંગ સંમતિ'
                          : 'Background Trip Tracking Consent',
                    ),
                    subtitle: Text(
                      isGu
                          ? 'સક્રિય ટ્રિપ દરમિયાન રૂટ અને આગમન અપડેટ માટે'
                          : 'Used only during active navigation if Background Location is also enabled',
                    ),
                    value: consent.backgroundLocationConsent,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) async {
                      if (v && !snap.isGranted(AppPermissionType.backgroundLocation)) {
                        await ref
                            .read(permissionProvider.notifier)
                            .requestWithContext(
                              context,
                              AppPermissionType.backgroundLocation,
                              lang: lang,
                              forcePromptIfPreviouslyDenied: true,
                            );
                      }
                      await ref
                          .read(privacyConsentProvider.notifier)
                          .updateConsents(
                            backgroundLocationConsent: v,
                            source: 'settings',
                          );
                    },
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isGu
                          ? 'હવામાન અને ટ્રિપ ચેતવણીઓ'
                          : 'Weather & Trip Alert Notifications',
                    ),
                    subtitle: Text(
                      isGu
                          ? 'આગામી સ્થળો માટે ગંભીર હવામાન સૂચનાઓ'
                          : 'Alert notifications before reaching affected stops',
                    ),
                    value: consent.weatherAlertsConsent,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) => ref
                        .read(privacyConsentProvider.notifier)
                        .updateConsents(
                          weatherAlertsConsent: v,
                          source: 'settings',
                        ),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isGu
                          ? 'વૉઇસ આસિસ્ટન્ટ સંમતિ'
                          : 'Voice Assistant & Spoken Navigation',
                    ),
                    subtitle: Text(
                      isGu
                          ? 'ફક્ત ત્યારે જ માઇક્રોફોન / વૉઇસ વાપરો'
                          : 'Optional voice guidance and spoken assistant prompts',
                    ),
                    value: consent.voiceAssistantConsent,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) => ref
                        .read(privacyConsentProvider.notifier)
                        .updateConsents(
                          voiceAssistantConsent: v,
                          source: 'settings',
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.privacy_tip_outlined,
                        color: AppColors.primary),
                    title: Text(
                        isGu ? 'ગોપનીયતા નીતિ (Privacy Policy)' : 'Privacy Policy'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showPolicyDialog(
                      'WAYVO Privacy Policy',
                      consent.privacyPolicy,
                    ),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.description_outlined,
                        color: AppColors.primary),
                    title: Text(isGu
                        ? 'નિયમો અને શરતો (Terms & Conditions)'
                        : 'Terms & Conditions'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showPolicyDialog(
                      'Terms & Conditions',
                      consent.termsConditions,
                    ),
                  ),
                ],
              ),
            ),
            if (consent.consentHistory.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                isGu ? 'તાજેતરનો સંમતિ ઇતિહાસ' : 'Recent Consent Audit History',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              ...consent.consentHistory.take(6).map(
                    (h) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: AppCard(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            Icon(
                              h.granted
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.remove_circle_outline_rounded,
                              size: 18,
                              color: h.granted
                                  ? AppColors.primary
                                  : AppColors.warning,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${h.consentType} · v${h.consentVersion} (${h.source})',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            Text(
                              h.createdAt != null
                                  ? h.createdAt!
                                      .toLocal()
                                      .toString()
                                      .substring(0, 16)
                                  : '',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
            const SizedBox(height: 20),
            AppButton(
              label: isGu ? 'ઉપકરણ એપ સેટિંગ્સ ખોલો' : 'Open Device App Settings',
              variant: AppButtonVariant.outlined,
              icon: Icons.settings_outlined,
              onPressed: () =>
                  ref.read(permissionProvider.notifier).openDeviceSettings(),
            ),
          ],
        ),
      ),
    );
  }
}
