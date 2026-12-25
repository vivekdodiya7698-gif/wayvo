import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../data/auth_session_service.dart';

enum AuthStatus {
  checking,
  authenticated,
  unauthenticated,
  guest,
  networkError,
}

class UserProfile {
  const UserProfile({
    required this.name,
    required this.email,
    this.id,
    this.mobileNumber = '',
    this.role = 'user',
    this.localAvatarPath,
    this.alertsEnabled = true,
    this.severeOnlyForIndoor = true,
    this.useFahrenheit = false,
    this.useMiles = false,
  });

  final int? id;
  final String name;
  final String email;
  final String mobileNumber;
  final String role;
  final String? localAvatarPath;
  final bool alertsEnabled;
  final bool severeOnlyForIndoor;
  final bool useFahrenheit;
  final bool useMiles;

  bool get isAdmin => role.toLowerCase() == 'admin';

  UserProfile copyWith({
    int? id,
    String? name,
    String? email,
    String? mobileNumber,
    String? role,
    String? localAvatarPath,
    bool clearAvatar = false,
    bool? alertsEnabled,
    bool? severeOnlyForIndoor,
    bool? useFahrenheit,
    bool? useMiles,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      role: role ?? this.role,
      localAvatarPath:
          clearAvatar ? null : (localAvatarPath ?? this.localAvatarPath),
      alertsEnabled: alertsEnabled ?? this.alertsEnabled,
      severeOnlyForIndoor: severeOnlyForIndoor ?? this.severeOnlyForIndoor,
      useFahrenheit: useFahrenheit ?? this.useFahrenheit,
      useMiles: useMiles ?? this.useMiles,
    );
  }

  factory UserProfile.fromApiJson(Map<String, dynamic> json) {
    return UserProfile(
      id: (json['id'] as num?)?.toInt(),
      name: json['name']?.toString() ?? 'Traveller',
      email: json['email']?.toString() ?? '',
      mobileNumber: json['mobileNumber']?.toString() ?? '',
      role: json['role']?.toString() ?? 'user',
      alertsEnabled: json['alertsEnabled'] != false,
    );
  }
}

class AuthState {
  const AuthState({
    required this.status,
    required this.isAuthenticated,
    required this.isGuest,
    required this.user,
    this.isBackendSynced = false,
    this.sessionEpoch = 0,
    this.errorMessage,
    this.isNetworkError = false,
  });

  final AuthStatus status;
  final bool isAuthenticated;
  final bool isGuest;
  final UserProfile user;
  final bool isBackendSynced;
  final int sessionEpoch;
  final String? errorMessage;
  final bool isNetworkError;

  AuthState copyWith({
    AuthStatus? status,
    bool? isAuthenticated,
    bool? isGuest,
    UserProfile? user,
    bool? isBackendSynced,
    int? sessionEpoch,
    String? errorMessage,
    bool clearError = false,
    bool? isNetworkError,
  }) {
    return AuthState(
      status: status ?? this.status,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isGuest: isGuest ?? this.isGuest,
      user: user ?? this.user,
      isBackendSynced: isBackendSynced ?? this.isBackendSynced,
      sessionEpoch: sessionEpoch ?? this.sessionEpoch,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isNetworkError: isNetworkError ?? this.isNetworkError,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  StreamSubscription<String?>? _unauthSub;
  Future<void>? _restoreInFlight;

  @override
  AuthState build() {
    _unauthSub?.cancel();
    _unauthSub = ApiClient.instance.onUnauthorized.listen((reason) {
      if (state.isAuthenticated || state.status == AuthStatus.checking) {
        unawaited(
          _handleSessionExpired(
            reason ?? 'Your session expired. Please log in again.',
          ),
        );
      }
    });
    ref.onDispose(() => _unauthSub?.cancel());
    return const AuthState(
      status: AuthStatus.checking,
      isAuthenticated: false,
      isGuest: false,
      user: UserProfile(name: 'Traveller', email: ''),
    );
  }

  /// Validates any persisted session with the Node.js backend on app launch.
  /// Runs once concurrently; subsequent calls await the same check.
  Future<void> restoreSession({bool force = false}) {
    if (!force && _restoreInFlight != null) return _restoreInFlight!;
    if (!force &&
        (state.status == AuthStatus.authenticated ||
            state.status == AuthStatus.guest)) {
      return Future.value();
    }

    final future = _executeRestore();
    _restoreInFlight = future;
    future.whenComplete(() {
      if (identical(_restoreInFlight, future)) {
        _restoreInFlight = null;
      }
    });
    return future;
  }

  Future<void> _executeRestore() async {
    state = state.copyWith(
      status: AuthStatus.checking,
      clearError: true,
      isNetworkError: false,
    );

    final result =
        await ref.read(authSessionServiceProvider).restoreAndValidateSession();
    if (!ref.mounted) return;

    switch (result.kind) {
      case SessionRestoreKind.authenticated:
        final userJson = result.userJson;
        if (userJson != null) {
          state = state.copyWith(
            status: AuthStatus.authenticated,
            isAuthenticated: true,
            isGuest: false,
            isBackendSynced: true,
            sessionEpoch: state.sessionEpoch + 1,
            user: UserProfile.fromApiJson(userJson),
            clearError: true,
            isNetworkError: false,
          );
          return;
        }
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          isAuthenticated: false,
          isGuest: false,
          isBackendSynced: false,
          user: const UserProfile(name: 'Traveller', email: ''),
          errorMessage: result.message,
          isNetworkError: false,
        );
      case SessionRestoreKind.unauthenticated:
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          isAuthenticated: false,
          isGuest: false,
          isBackendSynced: false,
          user: const UserProfile(name: 'Traveller', email: ''),
          errorMessage: result.message,
          clearError: result.message == null,
          isNetworkError: false,
        );
      case SessionRestoreKind.networkError:
        state = state.copyWith(
          status: AuthStatus.networkError,
          isAuthenticated: false,
          isGuest: false,
          isBackendSynced: false,
          errorMessage: result.message,
          isNetworkError: true,
        );
    }
  }

  Future<void> _handleSessionExpired(String message) async {
    await ref.read(authSessionServiceProvider).logout(revokeRemote: false);
    if (!ref.mounted) return;
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      isAuthenticated: false,
      isGuest: false,
      isBackendSynced: false,
      sessionEpoch: state.sessionEpoch + 1,
      user: const UserProfile(name: 'Traveller', email: ''),
      errorMessage: message,
      isNetworkError: false,
    );
  }

  Future<bool> loginWithBackend({
    required String email,
    required String password,
  }) async {
    final result = await ref
        .read(authSessionServiceProvider)
        .login(email: email, password: password);
    if (!ref.mounted) return false;

    if (result.success && result.userJson != null) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        isAuthenticated: true,
        isGuest: false,
        isBackendSynced: true,
        sessionEpoch: state.sessionEpoch + 1,
        user: UserProfile.fromApiJson(result.userJson!),
        clearError: true,
        isNetworkError: false,
      );
      return true;
    }

    state = state.copyWith(
      errorMessage: result.errorMessage ?? 'Invalid email or password',
      isNetworkError: result.isNetworkError,
    );
    return false;
  }

  Future<bool> registerWithBackend({
    required String name,
    required String email,
    required String mobileNumber,
    required String password,
  }) async {
    final result = await ref.read(authSessionServiceProvider).register(
          name: name,
          email: email,
          mobileNumber: mobileNumber,
          password: password,
        );
    if (!ref.mounted) return false;

    if (result.success && result.userJson != null) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        isAuthenticated: true,
        isGuest: false,
        isBackendSynced: true,
        sessionEpoch: state.sessionEpoch + 1,
        user: UserProfile.fromApiJson(result.userJson!),
        clearError: true,
        isNetworkError: false,
      );
      return true;
    }

    state = state.copyWith(
      errorMessage: result.errorMessage ?? 'Registration failed',
      isNetworkError: result.isNetworkError,
    );
    return false;
  }

  void clearError() {
    if (state.errorMessage != null || state.isNetworkError) {
      state = state.copyWith(clearError: true, isNetworkError: false);
    }
  }

  /// Explicit local login helper used by unit tests and offline demos only.
  void login({required String email, String? name, String? mobileNumber}) {
    final resolvedName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : _nameFromEmail(email);
    state = state.copyWith(
      status: AuthStatus.authenticated,
      isAuthenticated: true,
      isGuest: false,
      sessionEpoch: state.sessionEpoch + 1,
      user: UserProfile(
        name: resolvedName,
        email: email.trim(),
        mobileNumber: mobileNumber ?? '',
      ),
      clearError: true,
      isNetworkError: false,
    );
  }

  void continueAsGuest() {
    state = state.copyWith(
      status: AuthStatus.guest,
      isAuthenticated: false,
      isGuest: true,
      isBackendSynced: false,
      sessionEpoch: state.sessionEpoch + 1,
      user: const UserProfile(
        name: 'Guest Traveller',
        email: 'guest@wayvo.app',
      ),
      clearError: true,
      isNetworkError: false,
    );
  }

  void loginWithGoogle() {
    state = state.copyWith(
      status: AuthStatus.authenticated,
      isAuthenticated: true,
      isGuest: false,
      sessionEpoch: state.sessionEpoch + 1,
      user: const UserProfile(
        name: 'WAYVO Traveller',
        email: 'traveller@wayvo.app',
      ),
      clearError: true,
      isNetworkError: false,
    );
  }

  Future<void> updateProfile({
    String? name,
    String? mobileNumber,
    String? localAvatarPath,
    bool clearAvatar = false,
    bool? alertsEnabled,
    bool? severeOnlyForIndoor,
    bool? useFahrenheit,
    bool? useMiles,
  }) async {
    state = state.copyWith(
      user: state.user.copyWith(
        name: name,
        mobileNumber: mobileNumber,
        localAvatarPath: localAvatarPath,
        clearAvatar: clearAvatar,
        alertsEnabled: alertsEnabled,
        severeOnlyForIndoor: severeOnlyForIndoor,
        useFahrenheit: useFahrenheit,
        useMiles: useMiles,
      ),
    );
    if (state.isBackendSynced) {
      await ref.read(authSessionServiceProvider).updateProfile(
            name: name,
            mobileNumber: mobileNumber,
            alertsEnabled: alertsEnabled,
          );
    }
  }

  Future<String?> requestPasswordResetOtp(String email) {
    return ref.read(authSessionServiceProvider).requestPasswordResetOtp(email);
  }

  Future<bool> resetPasswordWithOtp({
    required String email,
    required String otp,
    required String newPassword,
  }) {
    return ref.read(authSessionServiceProvider).resetPasswordWithOtp(
          email: email,
          otp: otp,
          newPassword: newPassword,
        );
  }

  Future<void> deactivateAccount() async {
    if (state.isBackendSynced) {
      await ref.read(authSessionServiceProvider).deactivateAccount();
    }
    await logout();
  }

  /// Explicitly logs the user out, revokes refresh tokens, clears secure storage,
  /// marks explicit logout so next launch requires login, and bumps sessionEpoch
  /// so every user-scoped provider wipes private cached state immediately.
  Future<void> logout() async {
    await ref.read(authSessionServiceProvider).logout();
    if (!ref.mounted) return;
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      isAuthenticated: false,
      isGuest: false,
      isBackendSynced: false,
      sessionEpoch: state.sessionEpoch + 1,
      user: const UserProfile(name: 'Traveller', email: ''),
      clearError: true,
      isNetworkError: false,
    );
  }

  static String _nameFromEmail(String email) {
    final prefix = email.split('@').first.trim();
    if (prefix.isEmpty) return 'Traveller';
    return prefix
        .split(RegExp(r'[._-]'))
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
