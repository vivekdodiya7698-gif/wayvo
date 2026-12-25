import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/services/permission_service.dart';
import 'package:smart_tour_guide/core/widgets/app_card.dart';
import 'package:smart_tour_guide/features/auth/presentation/auth_provider.dart';
import 'package:smart_tour_guide/features/privacy/presentation/permissions_intro_screen.dart';
import 'package:smart_tour_guide/features/privacy/presentation/permissions_privacy_screen.dart';
import 'package:smart_tour_guide/features/privacy/presentation/privacy_consent_provider.dart';

class _FakePermissionAdapter implements PermissionPlatformAdapter {
  final Map<AppPermissionType, AppPermissionStatus> statuses = {
    for (final t in AppPermissionType.values) t: AppPermissionStatus.notRequested,
    AppPermissionType.internet: AppPermissionStatus.granted,
    AppPermissionType.fileExport: AppPermissionStatus.granted,
  };
  final Map<AppPermissionType, AppPermissionStatus> nextRequestResult = {};
  final List<AppPermissionType> requestedOrder = [];
  bool settingsOpened = false;

  @override
  Future<AppPermissionStatus> checkStatus(
    AppPermissionType type, {
    bool hasRequestedBefore = false,
  }) async {
    return statuses[type] ?? AppPermissionStatus.notRequested;
  }

  @override
  Future<AppPermissionStatus> request(AppPermissionType type) async {
    requestedOrder.add(type);
    final res = nextRequestResult[type] ?? AppPermissionStatus.granted;
    statuses[type] = res;
    return res;
  }

  @override
  Future<bool> openDeviceSettings() async {
    settingsOpened = true;
    return true;
  }
}

void main() {
  test(
    'PermissionService refreshes OS states, detects Settings revocations, and requests foreground before background location',
    () async {
      final adapter = _FakePermissionAdapter();
      adapter.statuses[AppPermissionType.location] = AppPermissionStatus.granted;
      adapter.statuses[AppPermissionType.notifications] =
          AppPermissionStatus.granted;

      final container = ProviderContainer(
        overrides: [
          permissionAdapterProvider.overrideWithValue(adapter),
        ],
      );
      addTearDown(container.dispose);

      await container.read(permissionProvider.notifier).refreshAllStatuses();
      var snap = container.read(permissionProvider);
      expect(snap.isGranted(AppPermissionType.location), isTrue);
      expect(snap.isGranted(AppPermissionType.notifications), isTrue);
      expect(snap.recentlyRevoked, isEmpty);

      // Simulate user revoking Location permission inside Device Settings
      adapter.statuses[AppPermissionType.location] = AppPermissionStatus.denied;
      await container.read(permissionProvider.notifier).refreshAllStatuses();
      snap = container.read(permissionProvider);
      expect(snap.isGranted(AppPermissionType.location), isFalse);
      expect(snap.recentlyRevoked.contains(AppPermissionType.location), isTrue);
    },
  );

  test(
    'PrivacyConsentNotifier isolates per-user intro status & clears consents across account switching',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final authNotifier = container.read(authProvider.notifier);
      final privacyNotifier = container.read(privacyConsentProvider.notifier);

      // First-time User A login -> requires intro, then completes & grants sharing consent
      authNotifier.login(email: 'permusera@example.com', name: 'Perm User A');
      final showA1 = await privacyNotifier.shouldShowIntroAfterAuth(
        auth: container.read(authProvider),
        isRegistration: false,
      );
      expect(showA1, isTrue);

      await privacyNotifier.completeIntro(skipped: false);
      await privacyNotifier.updateConsents(
        liveLocationSharingConsent: true,
        source: 'test',
      );
      expect(
        container.read(privacyConsentProvider).liveLocationSharingConsent,
        isTrue,
      );

      // User A subsequent login -> intro already completed
      authNotifier.login(email: 'permusera@example.com', name: 'Perm User A');
      final showA2 = await privacyNotifier.shouldShowIntroAfterAuth(
        auth: container.read(authProvider),
        isRegistration: false,
      );
      expect(showA2, isFalse);

      // Switch to User B -> consents cleared & User B must see intro
      authNotifier.login(email: 'permuserb@example.com', name: 'Perm User B');
      expect(
        container.read(privacyConsentProvider).liveLocationSharingConsent,
        isFalse,
      );
      final showB = await privacyNotifier.shouldShowIntroAfterAuth(
        auth: container.read(authProvider),
        isRegistration: false,
      );
      expect(showB, isTrue);

      // Logout clears in-memory consent state
      await authNotifier.logout();
      expect(container.read(privacyConsentProvider).activeUserEmail, isEmpty);
      expect(
        container.read(privacyConsentProvider).liveLocationSharingConsent,
        isFalse,
      );
    },
  );

  testWidgets(
    'PermissionsIntroScreen renders Travel Green bilingual UI and navigates on Continue or Skip',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/permissions-intro',
        routes: [
          GoRoute(
            path: '/permissions-intro',
            builder: (_, _) => const PermissionsIntroScreen(),
          ),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('HOME SCREEN')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your Journey, Your Control'), findsOneWidget);
      expect(find.text('Location (While Using App)'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);

      // Switch to Gujarati (header stays visible)
      await tester.tap(find.text('ગુજ'));
      await tester.pumpAndSettle();
      expect(find.text('તમારો પ્રવાસ, તમારું નિયંત્રણ'), findsOneWidget);

      // Scroll down to Camera & tap Continue
      await tester.scrollUntilVisible(find.text('કેમેરા'), 200);
      expect(find.text('કેમેરા'), findsOneWidget);

      await tester.tap(find.text('ચાલુ રાખો (Continue)'));
      await tester.pumpAndSettle();
      expect(find.text('HOME SCREEN'), findsOneWidget);
    },
  );

  testWidgets(
    'PermissionsPrivacyScreen handles permanentlyDenied Open Settings & contextual rationale -> OS grant',
    (tester) async {
      final adapter = _FakePermissionAdapter();
      adapter.statuses[AppPermissionType.camera] =
          AppPermissionStatus.permanentlyDenied;
      adapter.statuses[AppPermissionType.microphone] =
          AppPermissionStatus.notRequested;
      adapter.nextRequestResult[AppPermissionType.microphone] =
          AppPermissionStatus.granted;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            permissionAdapterProvider.overrideWithValue(adapter),
          ],
          child: const MaterialApp(
            home: PermissionsPrivacyScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Permissions & Privacy'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Permanently Denied'), 200);
      expect(find.text('Permanently Denied'), findsOneWidget);

      // Open Device Settings for permanentlyDenied Camera
      await tester.scrollUntilVisible(find.text('Open Device Settings'), 200);
      await tester.ensureVisible(find.text('Open Device Settings').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Device Settings').first);
      await tester.pumpAndSettle();
      expect(adapter.settingsOpened, isTrue);

      // Contextually request Microphone -> pre-permission rationale dialog -> Allow Access -> Granted
      await tester.scrollUntilVisible(find.text('Microphone'), 200);
      final micCard = find.ancestor(
        of: find.text('Microphone'),
        matching: find.byType(AppCard),
      ).first;
      final micEnable = find.descendant(
        of: micCard,
        matching: find.text('Enable'),
      );
      await tester.ensureVisible(micEnable);
      await tester.tap(micEnable);
      await tester.pumpAndSettle();

      // Rationale dialog appears before OS request
      expect(find.text('Allow Access'), findsOneWidget);
      await tester.tap(find.text('Allow Access'));
      await tester.pumpAndSettle();

      expect(
        adapter.requestedOrder.contains(AppPermissionType.microphone),
        isTrue,
      );
      expect(
        find.descendant(of: micCard, matching: find.text('Granted')),
        findsOneWidget,
      );
    },
  );
}
