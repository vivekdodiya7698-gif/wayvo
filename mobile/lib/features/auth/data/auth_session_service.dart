import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/notification_service.dart';

enum SessionRestoreKind {
  authenticated,
  unauthenticated,
  networkError,
}

class SessionRestoreResult {
  const SessionRestoreResult({
    required this.kind,
    this.userJson,
    this.message,
  });

  final SessionRestoreKind kind;
  final Map<String, dynamic>? userJson;
  final String? message;
}

class AuthActionResult {
  const AuthActionResult({
    required this.success,
    this.userJson,
    this.errorMessage,
    this.isNetworkError = false,
  });

  final bool success;
  final Map<String, dynamic>? userJson;
  final String? errorMessage;
  final bool isNetworkError;
}

/// Centralized authentication and persistent session service for WAYVO.
///
/// Validates saved tokens strictly against the Node.js backend, rotates
/// refresh tokens on expiration, and enforces explicit logout so users are
/// never silently signed back in.
class AuthSessionService {
  AuthSessionService({ApiClient? apiClient})
      : _api = apiClient ?? ApiClient.instance;

  final ApiClient _api;

  /// Restores and validates a persisted session on app launch.
  Future<SessionRestoreResult> restoreAndValidateSession() async {
    await _api.loadPersistedBaseUrl();

    if (await _api.hasExplicitlyLoggedOut()) {
      return const SessionRestoreResult(
        kind: SessionRestoreKind.unauthenticated,
      );
    }

    final accessToken = await _api.readToken();
    final refreshToken = await _api.readRefreshToken();

    final hasAccess = accessToken != null && accessToken.isNotEmpty;
    final hasRefresh = refreshToken != null && refreshToken.isNotEmpty;

    if (!hasAccess && !hasRefresh) {
      return const SessionRestoreResult(
        kind: SessionRestoreKind.unauthenticated,
      );
    }

    // If only refresh token is present, exchange it directly for a fresh pair.
    if (!hasAccess && hasRefresh) {
      return _restoreViaRefresh();
    }

    try {
      final res = await _api.dio.get<Map<String, dynamic>>(
        '/auth/profile',
        options: Options(extra: const {'__wayvo_retried': true}),
      );
      final userJson = res.data?['data'] as Map<String, dynamic>?;
      if (userJson != null) {
        return SessionRestoreResult(
          kind: SessionRestoreKind.authenticated,
          userJson: userJson,
        );
      }
      return const SessionRestoreResult(
        kind: SessionRestoreKind.unauthenticated,
        message: 'Could not verify your account. Please log in again.',
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401 || status == 403) {
        if (hasRefresh) {
          return _restoreViaRefresh();
        }
        await _api.clearSession(markExplicitLogout: false);
        return const SessionRestoreResult(
          kind: SessionRestoreKind.unauthenticated,
          message: 'Your session expired. Please log in again.',
        );
      }
      return const SessionRestoreResult(
        kind: SessionRestoreKind.networkError,
        message:
            'No connection to WAYVO servers. Check your internet and retry.',
      );
    } catch (_) {
      return const SessionRestoreResult(
        kind: SessionRestoreKind.networkError,
        message:
            'No connection to WAYVO servers. Check your internet and retry.',
      );
    }
  }

  Future<SessionRestoreResult> _restoreViaRefresh() async {
    final refreshed = await _api.refreshAccessToken();
    switch (refreshed.outcome) {
      case RefreshOutcome.refreshed:
        if (refreshed.userJson != null) {
          return SessionRestoreResult(
            kind: SessionRestoreKind.authenticated,
            userJson: refreshed.userJson,
          );
        }
        // Fetch fresh profile with the newly rotated access token.
        try {
          final res = await _api.dio.get<Map<String, dynamic>>(
            '/auth/profile',
            options: Options(extra: const {'__wayvo_retried': true}),
          );
          final userJson = res.data?['data'] as Map<String, dynamic>?;
          if (userJson != null) {
            return SessionRestoreResult(
              kind: SessionRestoreKind.authenticated,
              userJson: userJson,
            );
          }
        } on DioException catch (e) {
          if (e.response == null) {
            return const SessionRestoreResult(
              kind: SessionRestoreKind.networkError,
              message:
                  'No connection to WAYVO servers. Check your internet and retry.',
            );
          }
        } catch (_) {}
        return const SessionRestoreResult(
          kind: SessionRestoreKind.unauthenticated,
          message: 'Your session expired. Please log in again.',
        );
      case RefreshOutcome.authFailed:
        return SessionRestoreResult(
          kind: SessionRestoreKind.unauthenticated,
          message:
              refreshed.message ?? 'Your session expired. Please log in again.',
        );
      case RefreshOutcome.networkError:
        return SessionRestoreResult(
          kind: SessionRestoreKind.networkError,
          message: refreshed.message ??
              'No connection to WAYVO servers. Check your internet and retry.',
        );
    }
  }

  Future<AuthActionResult> login({
    required String email,
    required String password,
  }) async {
    await _api.loadPersistedBaseUrl();
    try {
      final res = await _api.dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {
          'email': email.trim(),
          'password': password,
          'deviceInfo': 'WAYVO Mobile App',
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      final token = data?['token']?.toString();
      final refreshToken = data?['refreshToken']?.toString();
      final userJson = data?['user'] as Map<String, dynamic>?;

      if (token != null && token.isNotEmpty && userJson != null) {
        await _api.saveSession(
          accessToken: token,
          refreshToken: refreshToken,
        );
        return AuthActionResult(success: true, userJson: userJson);
      }
      return const AuthActionResult(
        success: false,
        errorMessage: 'Invalid response received from server.',
      );
    } on DioException catch (e) {
      if (e.response == null) {
        return const AuthActionResult(
          success: false,
          isNetworkError: true,
          errorMessage:
              'Unable to connect to WAYVO servers. Check your internet connection and try again.',
        );
      }
      final msg = (e.response?.data is Map)
          ? (e.response?.data['message']?.toString() ??
              'Invalid email or password')
          : 'Invalid email or password';
      return AuthActionResult(success: false, errorMessage: msg);
    } catch (_) {
      return const AuthActionResult(
        success: false,
        isNetworkError: true,
        errorMessage: 'Something went wrong while signing in. Please try again.',
      );
    }
  }

  Future<AuthActionResult> register({
    required String name,
    required String email,
    required String mobileNumber,
    required String password,
  }) async {
    await _api.loadPersistedBaseUrl();
    try {
      final res = await _api.dio.post<Map<String, dynamic>>(
        '/auth/register',
        data: {
          'name': name.trim(),
          'email': email.trim(),
          'mobileNumber': mobileNumber.trim(),
          'password': password,
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      final token = data?['token']?.toString();
      final refreshToken = data?['refreshToken']?.toString();
      final userJson = data?['user'] as Map<String, dynamic>?;

      if (token != null && token.isNotEmpty && userJson != null) {
        await _api.saveSession(
          accessToken: token,
          refreshToken: refreshToken,
        );
        return AuthActionResult(success: true, userJson: userJson);
      }
      return const AuthActionResult(
        success: false,
        errorMessage: 'Invalid response received from server.',
      );
    } on DioException catch (e) {
      if (e.response == null) {
        return const AuthActionResult(
          success: false,
          isNetworkError: true,
          errorMessage:
              'Unable to connect to WAYVO servers. Check your internet connection and try again.',
        );
      }
      final msg = (e.response?.data is Map)
          ? (e.response?.data['message']?.toString() ?? 'Registration failed')
          : 'Registration failed';
      return AuthActionResult(success: false, errorMessage: msg);
    } catch (_) {
      return const AuthActionResult(
        success: false,
        isNetworkError: true,
        errorMessage:
            'Something went wrong while creating your account. Please try again.',
      );
    }
  }

  Future<void> logout({bool revokeRemote = true}) async {
    final rt = await _api.readRefreshToken();
    if (revokeRemote && rt != null && rt.isNotEmpty) {
      try {
        await _api.dio.post<void>(
          '/auth/logout',
          data: {'refreshToken': rt},
        );
      } catch (_) {}
    }
    await _api.clearSession(markExplicitLogout: true);
    NotificationService.instance.clearSessionHistory();
  }

  Future<void> updateProfile({
    String? name,
    String? mobileNumber,
    bool? alertsEnabled,
  }) async {
    try {
      await _api.dio.put<void>(
        '/auth/profile',
        data: {
          'name': ?name,
          'mobileNumber': ?mobileNumber,
          'alertsEnabled': ?alertsEnabled,
        },
      );
    } catch (_) {}
  }

  Future<String?> requestPasswordResetOtp(String email) async {
    try {
      final res = await _api.dio.post<Map<String, dynamic>>(
        '/auth/forgot-password',
        data: {'email': email.trim()},
      );
      return res.data?['data']?['devOtp']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<bool> resetPasswordWithOtp({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    try {
      await _api.dio.post<void>(
        '/auth/reset-password',
        data: {
          'email': email.trim(),
          'otp': otp.trim(),
          'newPassword': newPassword,
        },
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> deactivateAccount() async {
    try {
      await _api.dio.post<void>('/auth/deactivate');
    } catch (_) {}
  }
}

final authSessionServiceProvider = Provider<AuthSessionService>(
  (ref) => AuthSessionService(),
);
