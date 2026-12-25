import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/destination_photo.dart';
import 'privacy_consent_provider.dart';

/// Privacy & Permissions Introduction screen displayed after registration or
/// first login. Explains why WAYVO needs each permission without forcing
/// all native prompts up front.
class PermissionsIntroScreen extends ConsumerStatefulWidget {
  const PermissionsIntroScreen({super.key});

  @override
  ConsumerState<PermissionsIntroScreen> createState() =>
      _PermissionsIntroScreenState();
}

class _PermissionsIntroScreenState
    extends ConsumerState<PermissionsIntroScreen> {
  bool _submitting = false;

  Future<void> _finish({required bool skipped}) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    await ref
        .read(privacyConsentProvider.notifier)
        .completeIntro(skipped: skipped);
    if (!mounted) return;
    context.go('/home');
  }

  void _showLearnMoreSheet(String lang, PrivacyConsentState consent) {
    final isGu = lang == 'gu';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              const Icon(Icons.verified_user_outlined, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isGu
                      ? 'ગોપનીયતા અને પરવાનગી માર્ગદર્શિકા'
                      : 'Privacy & Permission Policy Guide',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            isGu ? 'ગોપનીયતા નીતિ (Privacy Policy)' : 'Privacy Policy',
            style: Theme.of(ctx).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(consent.privacyPolicy, style: Theme.of(ctx).textTheme.bodyMedium),
          const SizedBox(height: 14),
          Text(
            isGu ? 'નિયમો અને શરતો (Terms)' : 'Terms & Conditions',
            style: Theme.of(ctx).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            consent.termsConditions,
            style: Theme.of(ctx).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          AppCard(
            backgroundColor: AppColors.primaryLight,
            child: Text(
              isGu
                  ? 'બધી વૈકલ્પિક પરવાનગીઓ ફક્ત ત્યારે જ માંગવામાં આવે છે જ્યારે તમે સંબંધિત સુવિધા વાપરો છો. તમે Settings -> Permissions & Privacy માંથી ગમે ત્યારે બદલી શકો છો.'
                  : 'All optional permissions are requested contextually only when you use those features. You can review or revoke them anytime in Settings -> Permissions & Privacy.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: isGu ? 'સમજાઈ ગયું' : 'Got it',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(privacyConsentProvider);
    final lang = consent.preferredLang;
    final isGu = lang == 'gu';

    const introTypes = [
      AppPermissionType.location,
      AppPermissionType.notifications,
      AppPermissionType.camera,
      AppPermissionType.photos,
      AppPermissionType.microphone,
      AppPermissionType.fileExport,
      AppPermissionType.internet,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isGu ? 'ગોપનીયતા અને પરવાનગીઓ' : 'Privacy & Permissions',
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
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
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppTheme.screenPadding),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.navy, AppColors.primary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isGu
                                    ? 'તમારો પ્રવાસ, તમારું નિયંત્રણ'
                                    : 'Your Journey, Your Control',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isGu
                                    ? 'WAYVO ફક્ત જરૂરી હોય ત્યારે જ પરવાનગી માંગે છે. કોઈ પણ પરવાનગી ફરજિયાત નથી.'
                                    : 'WAYVO asks for permissions only when you use a feature. Optional permissions never block core planning.',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...introTypes.map((type) {
                    final item = kPermissionCatalog[type]!;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                item.icon,
                                color: AppColors.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.title(lang),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ),
                                      StatusBadge.primary(
                                        item.isOptional
                                            ? (isGu ? 'વૈકલ્પિક' : 'Optional')
                                            : (isGu ? 'મૂળભૂત' : 'Core'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.purpose(lang),
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${isGu ? "ઉપયોગ: " : "Used by: "}${item.features(lang)}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _showLearnMoreSheet(lang, consent),
                      icon: const Icon(Icons.info_outline_rounded),
                      label: Text(
                        isGu
                            ? 'વધુ જાણો (Privacy Policy & Terms)'
                            : 'Learn More · Privacy Policy & Terms',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                border: Border(
                  top: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: isGu ? 'અત્યારે છોડો (Skip)' : 'Skip',
                      variant: AppButtonVariant.outlined,
                      onPressed:
                          _submitting ? null : () => _finish(skipped: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      label: isGu ? 'ચાલુ રાખો (Continue)' : 'Continue',
                      icon: Icons.arrow_forward_rounded,
                      onPressed:
                          _submitting ? null : () => _finish(skipped: false),
                    ),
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
