import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/auth_provider.dart';
import '../../planner/data/live_sharing_service.dart';

class ConsentLogEntry {
  const ConsentLogEntry({
    required this.consentType,
    required this.granted,
    required this.consentVersion,
    required this.source,
    this.createdAt,
  });

  final String consentType;
  final bool granted;
  final String consentVersion;
  final String source;
  final DateTime? createdAt;

  factory ConsentLogEntry.fromJson(Map<String, dynamic> j) => ConsentLogEntry(
        consentType: j['consentType']?.toString() ?? '',
        granted: j['granted'] == true,
        consentVersion: j['consentVersion']?.toString() ?? '1.0',
        source: j['source']?.toString() ?? 'app',
        createdAt: DateTime.tryParse(j['createdAt']?.toString() ?? ''),
      );
}

class PrivacyConsentState {
  const PrivacyConsentState({
    this.activeUserEmail = '',
    this.permissionsIntroCompleted = false,
    this.permissionsIntroSkipped = false,
    this.liveLocationSharingConsent = false,
    this.liveLocationConsentAt,
    this.backgroundLocationConsent = false,
    this.backgroundLocationConsentAt,
    this.weatherAlertsConsent = true,
    this.voiceAssistantConsent = false,
    this.consentVersion = '1.0',
    this.privacyPolicy =
        'WAYVO only accesses optional permissions (Location, Notifications, Camera, Photos, Microphone, File Export) when you use those specific features. '
            'No continuous GPS breadcrumb trail is stored. Live sharing links require your explicit consent and can be stopped anytime.',
    this.termsConditions =
        'WAYVO provides route, weather, and trip planning guidance on an informational basis. Always follow local traffic and safety laws.',
    this.consentHistory = const [],
    this.isSyncing = false,
    this.preferredLang = 'en',
  });

  final String activeUserEmail;
  final bool permissionsIntroCompleted;
  final bool permissionsIntroSkipped;
  final bool liveLocationSharingConsent;
  final DateTime? liveLocationConsentAt;
  final bool backgroundLocationConsent;
  final DateTime? backgroundLocationConsentAt;
  final bool weatherAlertsConsent;
  final bool voiceAssistantConsent;
  final String consentVersion;
  final String privacyPolicy;
  final String termsConditions;
  final List<ConsentLogEntry> consentHistory;
  final bool isSyncing;
  final String preferredLang;

  PrivacyConsentState copyWith({
    String? activeUserEmail,
    bool? permissionsIntroCompleted,
    bool? permissionsIntroSkipped,
    bool? liveLocationSharingConsent,
    DateTime? liveLocationConsentAt,
    bool? backgroundLocationConsent,
    DateTime? backgroundLocationConsentAt,
    bool? weatherAlertsConsent,
    bool? voiceAssistantConsent,
    String? consentVersion,
    String? privacyPolicy,
    String? termsConditions,
    List<ConsentLogEntry>? consentHistory,
    bool? isSyncing,
    String? preferredLang,
  }) {
    return PrivacyConsentState(
      activeUserEmail: activeUserEmail ?? this.activeUserEmail,
      permissionsIntroCompleted:
          permissionsIntroCompleted ?? this.permissionsIntroCompleted,
      permissionsIntroSkipped:
          permissionsIntroSkipped ?? this.permissionsIntroSkipped,
      liveLocationSharingConsent:
          liveLocationSharingConsent ?? this.liveLocationSharingConsent,
      liveLocationConsentAt:
          liveLocationConsentAt ?? this.liveLocationConsentAt,
      backgroundLocationConsent:
          backgroundLocationConsent ?? this.backgroundLocationConsent,
      backgroundLocationConsentAt:
          backgroundLocationConsentAt ?? this.backgroundLocationConsentAt,
      weatherAlertsConsent: weatherAlertsConsent ?? this.weatherAlertsConsent,
      voiceAssistantConsent:
          voiceAssistantConsent ?? this.voiceAssistantConsent,
      consentVersion: consentVersion ?? this.consentVersion,
      privacyPolicy: privacyPolicy ?? this.privacyPolicy,
      termsConditions: termsConditions ?? this.termsConditions,
      consentHistory: consentHistory ?? this.consentHistory,
      isSyncing: isSyncing ?? this.isSyncing,
      preferredLang: preferredLang ?? this.preferredLang,
    );
  }
}

/// Manages per-user privacy preferences & explicit feature consents.
/// Clears state cleanly on logout/account switch so zero data leaks between users.
class PrivacyConsentNotifier extends Notifier<PrivacyConsentState> {
  static String _introFlagKey(String email) =>
      'wayvo_perm_intro_${email.trim().toLowerCase()}';

  @override
  PrivacyConsentState build() {
    ref.listen<AuthState>(authProvider, (prev, next) {
      final switchedUser = prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              prev.user.email != next.user.email ||
              (prev.isAuthenticated && !next.isAuthenticated));

      if (switchedUser) {
        // Strict privacy isolation: reset memory state immediately on user switch/logout
        state = PrivacyConsentState(
          activeUserEmail: next.isAuthenticated ? next.user.email : '',
          preferredLang: state.preferredLang,
        );
        if (next.isAuthenticated && next.user.email.isNotEmpty) {
          Future.microtask(() => loadForCurrentUser(next));
        }
      }
    });

    final initialAuth = ref.read(authProvider);
    return PrivacyConsentState(
      activeUserEmail:
          initialAuth.isAuthenticated ? initialAuth.user.email : '',
    );
  }

  void setLanguage(String lang) {
    state = state.copyWith(preferredLang: lang == 'gu' ? 'gu' : 'en');
  }

  /// Checks per-user local flag AND server sync to decide whether to show
  /// the Permissions & Privacy Introduction screen right after login/registration.
  Future<bool> shouldShowIntroAfterAuth({
    required AuthState auth,
    required bool isRegistration,
  }) async {
    if (!auth.isAuthenticated || auth.isGuest || auth.user.email.isEmpty) {
      return false;
    }

    if (isRegistration) {
      await loadForCurrentUser(auth);
      return true;
    }

    await loadForCurrentUser(auth);
    return !state.permissionsIntroCompleted;
  }

  Future<void> loadForCurrentUser([AuthState? explicitAuth]) async {
    final AuthState auth = explicitAuth ?? ref.read(authProvider);
    final email = auth.user.email.trim().toLowerCase();
    if (!auth.isAuthenticated || email.isEmpty) return;

    final localCompleted =
        await ApiClient.instance.readSecureFlag(_introFlagKey(email)) == '1';
    if (!ref.mounted) return;

    state = state.copyWith(
      activeUserEmail: email,
      permissionsIntroCompleted: localCompleted,
    );

    if (!auth.isBackendSynced) return;
    try {
      state = state.copyWith(isSyncing: true);
      final res = await ApiClient.instance.dio
          .get<Map<String, dynamic>>('/privacy/consents');
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (!ref.mounted || data == null) return;

      _applyBackendPayload(email, data, localCompletedFallback: localCompleted);
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(isSyncing: false);
      }
    }
  }

  void _applyBackendPayload(
    String email,
    Map<String, dynamic> data, {
    bool localCompletedFallback = false,
  }) {
    final prefs = (data['preferences'] as Map<String, dynamic>?) ?? {};
    final policies = (data['policies'] as Map<String, dynamic>?) ?? {};
    final historyRaw = (data['consentHistory'] as List<dynamic>?) ?? [];
    final serverCompleted = prefs['permissionsIntroCompleted'] == true;
    final completed = serverCompleted || localCompletedFallback;

    if (completed && email.isNotEmpty) {
      ApiClient.instance.writeSecureFlag(_introFlagKey(email), '1');
    }

    state = state.copyWith(
      activeUserEmail: email,
      permissionsIntroCompleted: completed,
      permissionsIntroSkipped: prefs['permissionsIntroSkipped'] == true,
      liveLocationSharingConsent: prefs['liveLocationSharingConsent'] == true,
      liveLocationConsentAt: DateTime.tryParse(
        prefs['liveLocationConsentAt']?.toString() ?? '',
      ),
      backgroundLocationConsent: prefs['backgroundLocationConsent'] == true,
      backgroundLocationConsentAt: DateTime.tryParse(
        prefs['backgroundLocationConsentAt']?.toString() ?? '',
      ),
      weatherAlertsConsent: prefs['weatherAlertsConsent'] != false,
      voiceAssistantConsent: prefs['voiceAssistantConsent'] == true,
      consentVersion: prefs['consentVersion']?.toString() ?? '1.0',
      privacyPolicy:
          policies['privacyPolicy']?.toString() ?? state.privacyPolicy,
      termsConditions:
          policies['termsConditions']?.toString() ?? state.termsConditions,
      consentHistory: historyRaw
          .whereType<Map<String, dynamic>>()
          .map(ConsentLogEntry.fromJson)
          .toList(),
      isSyncing: false,
    );
  }

  Future<void> completeIntro({required bool skipped}) async {
    final auth = ref.read(authProvider);
    final email = auth.user.email.trim().toLowerCase();
    if (email.isNotEmpty) {
      await ApiClient.instance.writeSecureFlag(_introFlagKey(email), '1');
    }
    state = state.copyWith(
      activeUserEmail: email,
      permissionsIntroCompleted: true,
      permissionsIntroSkipped: skipped,
    );

    if (auth.isBackendSynced) {
      try {
        final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
          '/privacy/intro-complete',
          data: {
            'skipped': skipped,
            'consentVersion': state.consentVersion,
          },
        );
        final data = res.data?['data'] as Map<String, dynamic>?;
        if (ref.mounted && data != null) {
          _applyBackendPayload(email, data, localCompletedFallback: true);
        }
      } catch (_) {}
    }
  }

  Future<void> updateConsents({
    bool? liveLocationSharingConsent,
    bool? backgroundLocationConsent,
    bool? weatherAlertsConsent,
    bool? voiceAssistantConsent,
    String source = 'settings',
  }) async {
    final auth = ref.read(authProvider);
    final email = auth.user.email.trim().toLowerCase();
    final now = DateTime.now();

    state = state.copyWith(
      liveLocationSharingConsent: liveLocationSharingConsent,
      liveLocationConsentAt:
          liveLocationSharingConsent != null ? now : state.liveLocationConsentAt,
      backgroundLocationConsent: backgroundLocationConsent,
      backgroundLocationConsentAt: backgroundLocationConsent != null
          ? now
          : state.backgroundLocationConsentAt,
      weatherAlertsConsent: weatherAlertsConsent,
      voiceAssistantConsent: voiceAssistantConsent,
    );

    if (weatherAlertsConsent != null) {
      await ref
          .read(authProvider.notifier)
          .updateProfile(alertsEnabled: weatherAlertsConsent);
    }

    if (liveLocationSharingConsent == false &&
        ref.read(liveSharingProvider).isSharing) {
      await ref.read(liveSharingProvider.notifier).stopSharing();
    }

    if (auth.isBackendSynced) {
      try {
        final res = await ApiClient.instance.dio.put<Map<String, dynamic>>(
          '/privacy/consents',
          data: {
            'liveLocationSharingConsent': ?liveLocationSharingConsent,
            'backgroundLocationConsent': ?backgroundLocationConsent,
            'weatherAlertsConsent': ?weatherAlertsConsent,
            'voiceAssistantConsent': ?voiceAssistantConsent,
            'consentVersion': state.consentVersion,
            'source': source,
          },
        );
        final data = res.data?['data'] as Map<String, dynamic>?;
        if (ref.mounted && data != null) {
          _applyBackendPayload(
            email,
            data,
            localCompletedFallback: state.permissionsIntroCompleted,
          );
        }
      } catch (_) {}
    }
  }

  Future<void> withdrawConsent(String consentType) async {
    final auth = ref.read(authProvider);
    final email = auth.user.email.trim().toLowerCase();

    if (consentType == 'live_location_sharing') {
      state = state.copyWith(liveLocationSharingConsent: false);
      if (ref.read(liveSharingProvider).isSharing) {
        await ref.read(liveSharingProvider.notifier).stopSharing();
      }
    } else if (consentType == 'background_location') {
      state = state.copyWith(backgroundLocationConsent: false);
    } else if (consentType == 'weather_alerts') {
      state = state.copyWith(weatherAlertsConsent: false);
    } else if (consentType == 'voice_assistant') {
      state = state.copyWith(voiceAssistantConsent: false);
    }

    if (auth.isBackendSynced) {
      try {
        final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
          '/privacy/withdraw',
          data: {'consentType': consentType, 'source': 'settings'},
        );
        final data = res.data?['data'] as Map<String, dynamic>?;
        if (ref.mounted && data != null) {
          _applyBackendPayload(
            email,
            data,
            localCompletedFallback: state.permissionsIntroCompleted,
          );
        }
      } catch (_) {}
    }
  }
}

final privacyConsentProvider =
    NotifierProvider<PrivacyConsentNotifier, PrivacyConsentState>(
  PrivacyConsentNotifier.new,
);
