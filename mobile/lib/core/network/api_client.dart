import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum RefreshOutcome { refreshed, authFailed, networkError }

class RefreshResult {
  const RefreshResult({
    required this.outcome,
    this.userJson,
    this.message,
  });

  final RefreshOutcome outcome;
  final Map<String, dynamic>? userJson;
  final String? message;
}

/// Central API client connecting WAYVO Flutter to the Express + MySQL backend.
///
/// Stores access and refresh tokens strictly in [FlutterSecureStorage] with
/// single-flight refresh-token rotation and explicit-logout enforcement.
class ApiClient {
  ApiClient._internal() {
    dio = Dio(
      BaseOptions(
        baseUrl: defaultBaseUrl,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 10),
        headers: const {'Content-Type': 'application/json'},
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await readToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (err, handler) async {
          final path = err.requestOptions.path;
          final alreadyRetried =
              err.requestOptions.extra['__wayvo_retried'] == true;
          final isPublicAuthPath = path.contains('/auth/refresh') ||
              path.contains('/auth/login') ||
              path.contains('/auth/register') ||
              path.contains('/auth/logout') ||
              path.contains('/auth/forgot-password') ||
              path.contains('/auth/reset-password');

          if (err.response?.statusCode == 401 &&
              !isPublicAuthPath &&
              !alreadyRetried) {
            final result = await refreshAccessToken();
            if (result.outcome == RefreshOutcome.refreshed) {
              final nextTok = await readToken();
              if (nextTok != null && nextTok.isNotEmpty) {
                err.requestOptions.extra['__wayvo_retried'] = true;
                err.requestOptions.headers['Authorization'] = 'Bearer $nextTok';
                try {
                  final retried = await dio.fetch<dynamic>(err.requestOptions);
                  handler.resolve(retried);
                  return;
                } on DioException catch (retryErr) {
                  handler.next(retryErr);
                  return;
                }
              }
            } else if (result.outcome == RefreshOutcome.authFailed) {
              _unauthorizedController.add(
                result.message ?? 'Your session expired. Please log in again.',
              );
            }
          } else if (err.response?.statusCode == 401 &&
              !isPublicAuthPath &&
              alreadyRetried) {
            await clearSession(markExplicitLogout: false);
            _unauthorizedController.add(
              'Your session expired. Please log in again.',
            );
          }
          handler.next(err);
        },
      ),
    );
  }

  static final ApiClient instance = ApiClient._internal();

  static const _tokenKey = 'wayvo_access_token';
  static const _refreshKey = 'wayvo_refresh_token';
  static const _explicitLogoutKey = 'wayvo_explicit_logout';
  static const _baseUrlKey = 'wayvo_api_base_url';

  // Legacy TripMitra keys purged on logout/session clear so old state never lingers.
  static const _legacyTokenKey = 'tripmitra_jwt_token';
  static const _legacyRefreshKey = 'tripmitra_refresh_token';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final StreamController<String?> _unauthorizedController =
      StreamController<String?>.broadcast();

  Stream<String?> get onUnauthorized => _unauthorizedController.stream;

  String? _memoryToken;
  String? _memoryRefreshToken;
  final Map<String, String> _memoryFlags = <String, String>{};
  Future<RefreshResult>? _refreshInFlight;

  late final Dio dio;

  bool get _inTestZone => Zone.current[#test.declarer] != null;

  static String get defaultBaseUrl {
    const override = String.fromEnvironment('API_BASE_URL');
    if (override.isNotEmpty) return override;
    if (kIsWeb) return 'http://localhost:5000/api';
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Android emulator reaches host machine localhost via 10.0.2.2
      return 'http://10.0.2.2:5000/api';
    }
    return 'http://localhost:5000/api';
  }

  /// Allows server endpoint updates without reinstalling the app.
  Future<void> loadPersistedBaseUrl() async {
    const compileTimeOverride = String.fromEnvironment('API_BASE_URL');
    if (compileTimeOverride.isNotEmpty) {
      dio.options.baseUrl = compileTimeOverride;
      return;
    }
    final saved = await readSecureFlag(_baseUrlKey);
    if (saved != null && saved.trim().isNotEmpty) {
      dio.options.baseUrl = saved.trim();
    }
  }

  Future<void> setBaseUrl(String baseUrl) async {
    final normalized = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (normalized.isEmpty) return;
    dio.options.baseUrl = normalized;
    await writeSecureFlag(_baseUrlKey, normalized);
  }

  Future<void> saveSession({
    required String accessToken,
    String? refreshToken,
  }) async {
    await saveToken(accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await saveRefreshToken(refreshToken);
    }
    await writeSecureFlag(_explicitLogoutKey, '0');
  }

  Future<void> saveToken(String token) async {
    _memoryToken = token;
    if (_inTestZone) return;
    try {
      await _storage.write(key: _tokenKey, value: token);
    } catch (_) {}
  }

  Future<void> saveRefreshToken(String token) async {
    _memoryRefreshToken = token;
    if (_inTestZone) return;
    try {
      await _storage.write(key: _refreshKey, value: token);
    } catch (_) {}
  }

  Future<String?> readRefreshToken() async {
    if (_memoryRefreshToken != null) return _memoryRefreshToken;
    if (_inTestZone) return null;
    try {
      _memoryRefreshToken = await _storage.read(key: _refreshKey);
      return _memoryRefreshToken;
    } catch (_) {
      return _memoryRefreshToken;
    }
  }

  Future<String?> readToken() async {
    if (_memoryToken != null) return _memoryToken;
    if (_inTestZone) return null;
    try {
      _memoryToken = await _storage.read(key: _tokenKey);
      return _memoryToken;
    } catch (_) {
      return _memoryToken;
    }
  }

  Future<bool> hasExplicitlyLoggedOut() async {
    final flag = await readSecureFlag(_explicitLogoutKey);
    return flag == '1';
  }

  Future<void> clearSession({bool markExplicitLogout = true}) async {
    _memoryToken = null;
    _memoryRefreshToken = null;
    if (markExplicitLogout) {
      _memoryFlags[_explicitLogoutKey] = '1';
    } else {
      _memoryFlags.remove(_explicitLogoutKey);
    }
    if (_inTestZone) return;
    try {
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _refreshKey);
      await _storage.delete(key: _legacyTokenKey);
      await _storage.delete(key: _legacyRefreshKey);
      if (markExplicitLogout) {
        await _storage.write(key: _explicitLogoutKey, value: '1');
      } else {
        await _storage.delete(key: _explicitLogoutKey);
      }
    } catch (_) {}
  }

  Future<void> clearToken() async {
    _memoryToken = null;
    if (_inTestZone) return;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
  }

  /// Single-flight refresh so concurrent 401 responses share one rotation call.
  Future<RefreshResult> refreshAccessToken() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;

    final future = _executeRefresh();
    _refreshInFlight = future;
    future.whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    });
    return future;
  }

  Future<RefreshResult> _executeRefresh() async {
    final rt = await readRefreshToken();
    if (rt == null || rt.isEmpty) {
      await clearSession(markExplicitLogout: false);
      return const RefreshResult(
        outcome: RefreshOutcome.authFailed,
        message: 'Your session expired. Please log in again.',
      );
    }

    try {
      final refreshDio = Dio(
        BaseOptions(
          baseUrl: dio.options.baseUrl,
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 10),
          headers: const {'Content-Type': 'application/json'},
        ),
      );
      final res = await refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': rt},
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      final nextToken = data?['token']?.toString();
      final nextRefresh = data?['refreshToken']?.toString();
      final userJson = data?['user'] as Map<String, dynamic>?;

      if (nextToken != null && nextToken.isNotEmpty) {
        await saveSession(
          accessToken: nextToken,
          refreshToken: nextRefresh,
        );
        return RefreshResult(
          outcome: RefreshOutcome.refreshed,
          userJson: userJson,
        );
      }
      await clearSession(markExplicitLogout: false);
      return const RefreshResult(
        outcome: RefreshOutcome.authFailed,
        message: 'Your session expired. Please log in again.',
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 400 || code == 401 || code == 403) {
        await clearSession(markExplicitLogout: false);
        final msg = (e.response?.data is Map)
            ? e.response?.data['message']?.toString()
            : null;
        return RefreshResult(
          outcome: RefreshOutcome.authFailed,
          message: msg ?? 'Your session expired. Please log in again.',
        );
      }
      // Network timeout / offline / 5xx — keep tokens intact so user can retry.
      return const RefreshResult(
        outcome: RefreshOutcome.networkError,
        message: 'Unable to reach WAYVO servers. Check your connection.',
      );
    } catch (_) {
      return const RefreshResult(
        outcome: RefreshOutcome.networkError,
        message: 'Unable to reach WAYVO servers. Check your connection.',
      );
    }
  }

  Future<void> writeSecureFlag(String key, String value) async {
    _memoryFlags[key] = value;
    if (_inTestZone) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  Future<String?> readSecureFlag(String key) async {
    if (_memoryFlags.containsKey(key)) return _memoryFlags[key];
    if (_inTestZone) return null;
    try {
      final val = await _storage.read(key: key);
      if (val != null) _memoryFlags[key] = val;
      return val;
    } catch (_) {
      return _memoryFlags[key];
    }
  }

  @visibleForTesting
  void resetMemoryForTests() {
    _memoryToken = null;
    _memoryRefreshToken = null;
    _memoryFlags.clear();
    _refreshInFlight = null;
  }
}
