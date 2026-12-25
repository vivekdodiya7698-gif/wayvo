import 'dart:async';
import 'dart:io' show InternetAddress;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import '../theme/app_colors.dart';

/// All app permissions surfaced in Intro, contextual requests & Privacy Settings.
enum AppPermissionType {
  location,
  backgroundLocation,
  notifications,
  camera,
  photos,
  microphone,
  fileExport,
  internet,
}

/// Normalized runtime permission state across Android & iOS.
enum AppPermissionStatus {
  notRequested,
  granted,
  denied,
  permanentlyDenied,
  restricted,
}

class PermissionItemInfo {
  const PermissionItemInfo({
    required this.type,
    required this.icon,
    required this.titleEn,
    required this.titleGu,
    required this.purposeEn,
    required this.purposeGu,
    required this.featuresEn,
    required this.featuresGu,
    required this.deniedAlternativeEn,
    required this.deniedAlternativeGu,
    this.isOptional = true,
    this.usesScopedPickerOnly = false,
  });

  final AppPermissionType type;
  final IconData icon;
  final String titleEn;
  final String titleGu;
  final String purposeEn;
  final String purposeGu;
  final String featuresEn;
  final String featuresGu;
  final String deniedAlternativeEn;
  final String deniedAlternativeGu;
  final bool isOptional;
  final bool usesScopedPickerOnly;

  String title(String lang) => lang == 'gu' ? titleGu : titleEn;
  String purpose(String lang) => lang == 'gu' ? purposeGu : purposeEn;
  String features(String lang) => lang == 'gu' ? featuresGu : featuresEn;
  String deniedAlternative(String lang) =>
      lang == 'gu' ? deniedAlternativeGu : deniedAlternativeEn;
}

const Map<AppPermissionType, PermissionItemInfo> kPermissionCatalog = {
  AppPermissionType.location: PermissionItemInfo(
    type: AppPermissionType.location,
    icon: Icons.my_location_rounded,
    titleEn: 'Location (While Using App)',
    titleGu: 'લોકેશન (એપ ઉપયોગ દરમિયાન)',
    purposeEn:
        'Shows your live GPS marker on the OpenStreetMap, calculates routes from your position, and finds nearby places.',
    purposeGu:
        'તમારું લાઈવ GPS સ્થાન OpenStreetMap પર બતાવે છે, રૂટ ગણે છે અને નજીકના સ્થળો શોધે છે.',
    featuresEn: 'Live Map, Start Point GPS, Arrival Detection, Nearby Places',
    featuresGu: 'લાઈવ મેપ, પ્રારંભિક સ્થાન GPS, આગમન ઓળખ, નજીકના સ્થળો',
    deniedAlternativeEn:
        'You can still search and select any city or starting point manually.',
    deniedAlternativeGu:
        'તમે કોઈપણ શહેર કે પ્રારંભિક સ્થળ મેન્યુઅલી શોધી અને પસંદ કરી શકો છો.',
  ),
  AppPermissionType.backgroundLocation: PermissionItemInfo(
    type: AppPermissionType.backgroundLocation,
    icon: Icons.share_location_rounded,
    titleEn: 'Background Location',
    titleGu: 'બેકગ્રાઉન્ડ લોકેશન',
    purposeEn:
        'Requested only when you actively enable background live trip tracking or share a live tracking link while minimized.',
    purposeGu:
        'ફક્ત ત્યારે જ વિનંતી કરાય છે જ્યારે તમે લાઈવ ટ્રિપ ટ્રેકિંગ અથવા લાઈવ શેરિંગ ચાલુ કરો.',
    featuresEn: 'Active Trip Tracking, Optional Live Family Sharing',
    featuresGu: 'લાઈવ ટ્રિપ ટ્રેકિંગ, વૈકલ્પિક લાઈવ લોકેશન શેરિંગ',
    deniedAlternativeEn:
        'Trip tracking keeps working while the app is open on screen; background updates are skipped.',
    deniedAlternativeGu:
        'એપ સ્ક્રીન પર ખુલ્લી હોય ત્યારે ટ્રેકિંગ ચાલુ રહેશે; બેકગ્રાઉન્ડ અપડેટ્સ બંધ રહેશે.',
  ),
  AppPermissionType.notifications: PermissionItemInfo(
    type: AppPermissionType.notifications,
    icon: Icons.notifications_active_outlined,
    titleEn: 'Notifications',
    titleGu: 'નોટિફિકેશન્સ (સૂચનાઓ)',
    purposeEn:
        'Sends severe weather warnings, departure reminders, and arrival notifications along your route.',
    purposeGu:
        'ખરાબ હવામાનની ચેતવણી, ટ્રિપ રિમાઇન્ડર અને સ્થળ આગમન સૂચનાઓ મોકલે છે.',
    featuresEn: 'Severe Weather Alerts, Trip Reminders, Destination Updates',
    featuresGu: 'હવામાન ચેતવણી, ટ્રિપ રિમાઇન્ડર, સ્થળ અપડેટ્સ',
    deniedAlternativeEn:
        'Weather warnings still appear visually inside the app; push alerts remain off.',
    deniedAlternativeGu:
        'હવામાન ચેતવણી એપની અંદર દેખાશે; પુશ નોટિફિકેશન બંધ રહેશે.',
  ),
  AppPermissionType.camera: PermissionItemInfo(
    type: AppPermissionType.camera,
    icon: Icons.photo_camera_outlined,
    titleEn: 'Camera',
    titleGu: 'કેમેરા',
    purposeEn:
        'Lets you capture a profile picture or optional trip photos directly when requested.',
    purposeGu:
        'જ્યારે તમે પસંદ કરો ત્યારે પ્રોફાઇલ ફોટો અથવા ટ્રિપનો ફોટો પાડવા માટે.',
    featuresEn: 'Profile Photo Capture',
    featuresGu: 'પ્રોફાઇલ ફોટો કેપ્ચર',
    deniedAlternativeEn:
        'You can choose an existing image from your gallery or continue without a profile photo.',
    deniedAlternativeGu:
        'તમે ગેલેરીમાંથી ફોટો પસંદ કરી શકો છો અથવા ફોટા વગર આગળ વધી શકો છો.',
  ),
  AppPermissionType.photos: PermissionItemInfo(
    type: AppPermissionType.photos,
    icon: Icons.photo_library_outlined,
    titleEn: 'Gallery / Photos',
    titleGu: 'ગેલેરી / ફોટા',
    purposeEn:
        'Allows selecting a profile picture using the platform photo picker with minimal access.',
    purposeGu:
        'ફોનના સુરક્ષિત ફોટો પિકર દ્વારા પ્રોફાઇલ ફોટો પસંદ કરવા માટે.',
    featuresEn: 'Profile Photo Picker',
    featuresGu: 'પ્રોફાઇલ ફોટો પસંદગી',
    deniedAlternativeEn:
        'Your WAYVO profile uses clean monogram initials with zero functionality loss.',
    deniedAlternativeGu:
        'તમારી પ્રોફાઇલ ફોટા વગર પણ સંપૂર્ણ રીતે કાર્યરત રહેશે.',
  ),
  AppPermissionType.microphone: PermissionItemInfo(
    type: AppPermissionType.microphone,
    icon: Icons.mic_none_rounded,
    titleEn: 'Microphone',
    titleGu: 'માઇક્રોફોન',
    purposeEn:
        'Used strictly when you tap the voice assistant button for hands-free trip questions or commands.',
    purposeGu:
        'ફક્ત ત્યારે જ વપરાય છે જ્યારે તમે વૉઇસ આસિસ્ટન્ટ બટન દબાવો.',
    featuresEn: 'Optional Voice Trip Assistant',
    featuresGu: 'વૈકલ્પિક વૉઇસ ટ્રિપ આસિસ્ટન્ટ',
    deniedAlternativeEn:
        'Type your questions and destination searches using the keyboard at any time.',
    deniedAlternativeGu:
        'તમે કીબોર્ડ દ્વારા ટેક્સ્ટ ટાઇપ કરીને કોઈપણ સમયે આસિસ્ટન્ટ અને શોધ વાપરી શકો છો.',
  ),
  AppPermissionType.fileExport: PermissionItemInfo(
    type: AppPermissionType.fileExport,
    icon: Icons.picture_as_pdf_outlined,
    titleEn: 'File & PDF Export',
    titleGu: 'ફાઇલ અને PDF એક્સપોર્ટ',
    purposeEn:
        'Exports trip summaries and expense reports using the system share/save sheet without requesting broad device storage.',
    purposeGu:
        'વ્યાપક સ્ટોરેજ પરવાનગી વગર સિસ્ટમ શેર શીટ દ્વારા ટ્રિપ રિપોર્ટ સેવ અને શેર કરે છે.',
    featuresEn: 'Trip Summary & Itinerary Export',
    featuresGu: 'ટ્રિપ સારાંશ અને આઇટિનરરી એક્સપોર્ટ',
    deniedAlternativeEn:
        'Your complete itinerary and expense summary remain readable inside My Trips offline.',
    deniedAlternativeGu:
        'તમારો સંપૂર્ણ ટ્રિપ રિપોર્ટ એપની અંદર My Trips માં હંમેશા ઉપલબ્ધ રહેશે.',
    usesScopedPickerOnly: true,
  ),
  AppPermissionType.internet: PermissionItemInfo(
    type: AppPermissionType.internet,
    icon: Icons.wifi_rounded,
    titleEn: 'Internet Access',
    titleGu: 'ઇન્ટરનેટ કનેક્શન',
    purposeEn:
        'Required for OpenStreetMap tiles, OSRM road routing, live OpenWeatherMap data, and WAYVO cloud sync.',
    purposeGu:
        'OpenStreetMap નકશા, OSRM રૂટિંગ, લાઈવ હવામાન અને એકાઉન્ટ સિંક માટે જરૂરી છે.',
    featuresEn: 'Maps, Routing, Live Weather, Synced Trips',
    featuresGu: 'નકશા, રૂટિંગ, લાઈવ હવામાન, સિંક થયેલ ટ્રિપ્સ',
    deniedAlternativeEn:
        'Cached trip itineraries and sample destination guides remain available offline.',
    deniedAlternativeGu:
        'સેવ કરેલ ટ્રિપ આઇટિનરરી અને સ્થળની માહિતી ઓફલાઇન પણ જોઈ શકાશે.',
    isOptional: false,
  ),
};

/// Platform adapter abstracting native Android/iOS OS permission APIs so
/// both real devices and unit/widget tests behave deterministically.
abstract class PermissionPlatformAdapter {
  Future<AppPermissionStatus> checkStatus(
    AppPermissionType type, {
    bool hasRequestedBefore = false,
  });

  Future<AppPermissionStatus> request(AppPermissionType type);

  Future<bool> openDeviceSettings();
}

class DevicePermissionAdapter implements PermissionPlatformAdapter {
  const DevicePermissionAdapter();

  @override
  Future<AppPermissionStatus> checkStatus(
    AppPermissionType type, {
    bool hasRequestedBefore = false,
  }) async {
    if (type == AppPermissionType.fileExport) {
      // Android 13+/iOS scoped platform share/file sheet needs no broad storage runtime grant.
      return AppPermissionStatus.granted;
    }
    if (type == AppPermissionType.internet) {
      if (kIsWeb) return AppPermissionStatus.granted;
      try {
        final lookup = await InternetAddress.lookup('example.com')
            .timeout(const Duration(seconds: 2));
        return lookup.isNotEmpty
            ? AppPermissionStatus.granted
            : AppPermissionStatus.denied;
      } catch (_) {
        // Declared in AndroidManifest; network may simply be offline right now.
        return AppPermissionStatus.granted;
      }
    }

    if (kIsWeb) {
      return AppPermissionStatus.notRequested;
    }

    try {
      if (type == AppPermissionType.location) {
        final locPerm = await Geolocator.checkPermission();
        return switch (locPerm) {
          LocationPermission.always ||
          LocationPermission.whileInUse =>
            AppPermissionStatus.granted,
          LocationPermission.deniedForever =>
            AppPermissionStatus.permanentlyDenied,
          LocationPermission.unableToDetermine =>
            AppPermissionStatus.restricted,
          LocationPermission.denied => hasRequestedBefore
              ? AppPermissionStatus.denied
              : AppPermissionStatus.notRequested,
        };
      }

      final permission = _mapToHandler(type);
      if (permission == null) return AppPermissionStatus.notRequested;
      final status = await permission.status;
      return _normalizeStatus(status, hasRequestedBefore: hasRequestedBefore);
    } catch (_) {
      // Headless host / missing plugin in unit test: never fabricate Granted.
      return AppPermissionStatus.notRequested;
    }
  }

  @override
  Future<AppPermissionStatus> request(AppPermissionType type) async {
    if (type == AppPermissionType.fileExport ||
        type == AppPermissionType.internet) {
      return AppPermissionStatus.granted;
    }
    if (kIsWeb) return AppPermissionStatus.denied;

    try {
      if (type == AppPermissionType.location) {
        final result = await Geolocator.requestPermission();
        return switch (result) {
          LocationPermission.always ||
          LocationPermission.whileInUse =>
            AppPermissionStatus.granted,
          LocationPermission.deniedForever =>
            AppPermissionStatus.permanentlyDenied,
          LocationPermission.unableToDetermine =>
            AppPermissionStatus.restricted,
          LocationPermission.denied => AppPermissionStatus.denied,
        };
      }

      if (type == AppPermissionType.backgroundLocation) {
        // Always ensure foreground location is granted BEFORE requesting background location.
        final fg = await checkStatus(AppPermissionType.location);
        if (fg != AppPermissionStatus.granted) {
          final fgReq = await request(AppPermissionType.location);
          if (fgReq != AppPermissionStatus.granted) {
            return fgReq;
          }
        }
      }

      final permission = _mapToHandler(type);
      if (permission == null) return AppPermissionStatus.denied;
      final result = await permission.request();
      return _normalizeStatus(result, hasRequestedBefore: true);
    } catch (_) {
      return AppPermissionStatus.denied;
    }
  }

  @override
  Future<bool> openDeviceSettings() async {
    try {
      return await ph.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  ph.Permission? _mapToHandler(AppPermissionType type) {
    return switch (type) {
      AppPermissionType.location => ph.Permission.locationWhenInUse,
      AppPermissionType.backgroundLocation => ph.Permission.locationAlways,
      AppPermissionType.notifications => ph.Permission.notification,
      AppPermissionType.camera => ph.Permission.camera,
      AppPermissionType.photos => ph.Permission.photos,
      AppPermissionType.microphone => ph.Permission.microphone,
      AppPermissionType.fileExport => null,
      AppPermissionType.internet => null,
    };
  }

  AppPermissionStatus _normalizeStatus(
    ph.PermissionStatus status, {
    required bool hasRequestedBefore,
  }) {
    if (status.isGranted || status.isLimited || status.isProvisional) {
      return AppPermissionStatus.granted;
    }
    if (status.isPermanentlyDenied) {
      return AppPermissionStatus.permanentlyDenied;
    }
    if (status.isRestricted) {
      return AppPermissionStatus.restricted;
    }
    if (status.isDenied) {
      return hasRequestedBefore
          ? AppPermissionStatus.denied
          : AppPermissionStatus.notRequested;
    }
    return AppPermissionStatus.notRequested;
  }
}

class PermissionSnapshot {
  const PermissionSnapshot({
    this.statuses = const {},
    this.requestedOnce = const {},
    this.sessionDeclined = const {},
    this.recentlyRevoked = const {},
    this.lastRefreshedAt,
  });

  final Map<AppPermissionType, AppPermissionStatus> statuses;
  final Set<AppPermissionType> requestedOnce;
  final Set<AppPermissionType> sessionDeclined;
  final Set<AppPermissionType> recentlyRevoked;
  final DateTime? lastRefreshedAt;

  AppPermissionStatus statusOf(AppPermissionType type) =>
      statuses[type] ?? AppPermissionStatus.notRequested;

  bool isGranted(AppPermissionType type) =>
      statusOf(type) == AppPermissionStatus.granted;

  PermissionSnapshot copyWith({
    Map<AppPermissionType, AppPermissionStatus>? statuses,
    Set<AppPermissionType>? requestedOnce,
    Set<AppPermissionType>? sessionDeclined,
    Set<AppPermissionType>? recentlyRevoked,
    DateTime? lastRefreshedAt,
  }) {
    return PermissionSnapshot(
      statuses: statuses ?? this.statuses,
      requestedOnce: requestedOnce ?? this.requestedOnce,
      sessionDeclined: sessionDeclined ?? this.sessionDeclined,
      recentlyRevoked: recentlyRevoked ?? this.recentlyRevoked,
      lastRefreshedAt: lastRefreshedAt ?? this.lastRefreshedAt,
    );
  }
}

final permissionAdapterProvider = Provider<PermissionPlatformAdapter>(
  (ref) => const DevicePermissionAdapter(),
);

class PermissionController extends Notifier<PermissionSnapshot> {
  PermissionPlatformAdapter get _adapter => ref.read(permissionAdapterProvider);

  @override
  PermissionSnapshot build() {
    if (Zone.current[#test.declarer] == null) {
      Future.microtask(refreshAllStatuses);
    }
    return const PermissionSnapshot();
  }

  /// Re-checks every permission directly against the OS (call on boot & app resume).
  Future<void> refreshAllStatuses() async {
    final nextStatuses = <AppPermissionType, AppPermissionStatus>{
      ...state.statuses,
    };
    final revoked = <AppPermissionType>{...state.recentlyRevoked};

    for (final type in AppPermissionType.values) {
      final prev = state.statuses[type];
      final current = await _adapter.checkStatus(
        type,
        hasRequestedBefore: state.requestedOnce.contains(type),
      );
      if (!ref.mounted) return;
      nextStatuses[type] = current;

      if (prev == AppPermissionStatus.granted &&
          current != AppPermissionStatus.granted) {
        revoked.add(type);
      } else if (current == AppPermissionStatus.granted) {
        revoked.remove(type);
      }
    }

    state = state.copyWith(
      statuses: nextStatuses,
      recentlyRevoked: revoked,
      lastRefreshedAt: DateTime.now(),
    );
  }

  Future<AppPermissionStatus> checkSingle(AppPermissionType type) async {
    final prev = state.statuses[type];
    final current = await _adapter.checkStatus(
      type,
      hasRequestedBefore: state.requestedOnce.contains(type),
    );
    if (!ref.mounted) return current;
    final nextMap = {...state.statuses, type: current};
    final revoked = {...state.recentlyRevoked};
    if (prev == AppPermissionStatus.granted &&
        current != AppPermissionStatus.granted) {
      revoked.add(type);
    } else if (current == AppPermissionStatus.granted) {
      revoked.remove(type);
    }
    state = state.copyWith(
      statuses: nextMap,
      recentlyRevoked: revoked,
      lastRefreshedAt: DateTime.now(),
    );
    return current;
  }

  Future<bool> openDeviceSettings() async {
    return _adapter.openDeviceSettings();
  }

  void clearSessionDeclined() {
    state = state.copyWith(sessionDeclined: const {});
  }

  /// Smart contextual request:
  /// 1) Returns immediately if OS already grants the permission.
  /// 2) Shows Device Settings prompt if permanentlyDenied / restricted.
  /// 3) Avoids nagging if already declined during this session (unless explicit manage).
  /// 4) Shows a concise bilingual rationale BEFORE opening native OS permission dialog.
  Future<AppPermissionStatus> requestWithContext(
    BuildContext context,
    AppPermissionType type, {
    String lang = 'en',
    bool forcePromptIfPreviouslyDenied = false,
  }) async {
    final current = await checkSingle(type);
    if (!context.mounted) return current;

    if (current == AppPermissionStatus.granted) {
      return AppPermissionStatus.granted;
    }

    final info = kPermissionCatalog[type]!;

    // Permanently denied / restricted: explain fallback & offer Open Settings instead of futile loop
    if (current == AppPermissionStatus.permanentlyDenied ||
        current == AppPermissionStatus.restricted) {
      await _showPermanentlyDeniedDialog(context, info, current, lang: lang);
      return current;
    }

    // Avoid repeatedly nagging after explicit decline unless triggered from Settings/button explicitly
    if (!forcePromptIfPreviouslyDenied &&
        state.sessionDeclined.contains(type)) {
      return current;
    }

    // Background location MUST confirm foreground location first and show dedicated explanation
    if (type == AppPermissionType.backgroundLocation) {
      final fgStatus = await checkSingle(AppPermissionType.location);
      if (!context.mounted) return current;
      if (fgStatus != AppPermissionStatus.granted) {
        final fgRes = await requestWithContext(
          context,
          AppPermissionType.location,
          lang: lang,
          forcePromptIfPreviouslyDenied: forcePromptIfPreviouslyDenied,
        );
        if (!context.mounted || fgRes != AppPermissionStatus.granted) {
          return fgRes;
        }
      }
    }

    final proceed = await _showPrePermissionRationaleDialog(
      context,
      info,
      lang: lang,
    );
    if (!proceed) {
      state = state.copyWith(
        sessionDeclined: {...state.sessionDeclined, type},
      );
      return state.statusOf(type);
    }

    final requestedStatus = await _adapter.request(type);
    if (!ref.mounted) return requestedStatus;

    final nextDeclined = {...state.sessionDeclined};
    if (requestedStatus == AppPermissionStatus.denied ||
        requestedStatus == AppPermissionStatus.permanentlyDenied) {
      nextDeclined.add(type);
    } else if (requestedStatus == AppPermissionStatus.granted) {
      nextDeclined.remove(type);
    }

    state = state.copyWith(
      statuses: {...state.statuses, type: requestedStatus},
      requestedOnce: {...state.requestedOnce, type},
      sessionDeclined: nextDeclined,
      recentlyRevoked: requestedStatus == AppPermissionStatus.granted
          ? ({...state.recentlyRevoked}..remove(type))
          : state.recentlyRevoked,
      lastRefreshedAt: DateTime.now(),
    );
    return requestedStatus;
  }

  Future<bool> _showPrePermissionRationaleDialog(
    BuildContext context,
    PermissionItemInfo info, {
    required String lang,
  }) async {
    final isGu = lang == 'gu';
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(info.icon, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                info.title(lang),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(info.purpose(lang)),
            const SizedBox(height: 10),
            Text(
              isGu ? 'જ્યારે નકારવામાં આવે:' : 'If you skip:',
              style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
            ),
            const SizedBox(height: 2),
            Text(
              info.deniedAlternative(lang),
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isGu ? 'અત્યારે નહીં' : 'Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isGu ? 'આગળ વધો' : 'Allow Access'),
          ),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _showPermanentlyDeniedDialog(
    BuildContext context,
    PermissionItemInfo info,
    AppPermissionStatus status, {
    required String lang,
  }) async {
    final isGu = lang == 'gu';
    final isRestricted = status == AppPermissionStatus.restricted;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isRestricted
              ? (isGu
                  ? '${info.title(lang)} પ્રતિબંધિત છે'
                  : '${info.title(lang)} Restricted')
              : (isGu
                  ? '${info.title(lang)} બંધ છે'
                  : '${info.title(lang)} Turned Off'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isRestricted
                  ? (isGu
                      ? 'તમારા ઉપકરણની નીતિ દ્વારા આ પરવાનગી પ્રતિબંધિત છે.'
                      : 'This permission is restricted by your device policy or parental controls.')
                  : (isGu
                      ? 'તમે આ પરવાનગી કાયમી ધોરણે નકારી છે અથવા સેટિંગ્સમાંથી બંધ કરી છે. તેને ચાલુ કરવા માટે ફોનની સેટિંગ્સ ખોલો.'
                      : 'You previously denied this permission or revoked it in Settings. Open Device Settings to enable it.'),
            ),
            const SizedBox(height: 10),
            Text(
              info.deniedAlternative(lang),
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isGu ? 'વિકલ્પ સાથે ચાલુ રાખો' : 'Keep Alternative'),
          ),
          if (!isRestricted)
            FilledButton.icon(
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: Text(isGu ? 'સેટિંગ્સ ખોલો' : 'Open Settings'),
              onPressed: () async {
                Navigator.of(ctx).pop();
                await openDeviceSettings();
              },
            ),
        ],
      ),
    );
  }
}

final permissionProvider =
    NotifierProvider<PermissionController, PermissionSnapshot>(
  PermissionController.new,
);
