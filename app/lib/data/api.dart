import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config.dart';
import 'models.dart';

/// A failure with a message that is safe to show to the student.
class ApiException implements Exception {
  ApiException(this.message, {this.status, this.offline = false});
  final String message;
  final int? status;
  final bool offline;
  @override
  String toString() => message;
}

abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? refreshToken);
}

/// Keeps the refresh token in the Android Keystore / iOS Keychain.
class SecureTokenStore implements TokenStore {
  static const _key = 'refresh_token';
  final _storage = const FlutterSecureStorage();
  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null; // Unreadable (e.g. restored from a backup): sign in again.
    }
  }

  @override
  Future<void> write(String? t) =>
      t == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: t);
}

/// Client for the ForkCast Go API. Holds the short-lived access token in
/// memory, refreshes it once on a 401, and falls back to the last saved copy of
/// a GET when the phone is offline.
class Api {
  Api({required this.dio, required this.tokens, required this.prefs});

  final Dio dio;
  final TokenStore tokens;
  final SharedPreferences prefs;

  /// Called when the refresh token is rejected and the student must sign in.
  void Function()? onSessionExpired;

  /// Called after each request with whether the phone could reach the server.
  void Function(bool offline)? onConnectivity;

  static const _cachePrefix = 'cache:';
  String? _access;
  Future<bool>? _refreshing;

  Future<dynamic> get(String path) async {
    try {
      final data = await _send('GET', path);
      await prefs.setString('$_cachePrefix$path', jsonEncode(data));
      return data;
    } on ApiException catch (e) {
      final saved = e.offline ? prefs.getString('$_cachePrefix$path') : null;
      if (saved == null) rethrow;
      return jsonDecode(saved);
    }
  }

  Future<dynamic> post(String path, [Json? body]) => _send('POST', path, body);
  Future<dynamic> put(String path, Json body) => _send('PUT', path, body);
  Future<dynamic> patch(String path, Json body) => _send('PATCH', path, body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<void> signIn(String googleIdToken) async {
    await _storeTokens(Config.devSignIn
        ? await _request('POST', '/auth/dev', {})
        : await _request('POST', '/auth/google', {'id_token': googleIdToken}));
  }

  /// True when a session from an earlier launch may still be usable.
  Future<bool> hasSession() async => await tokens.read() != null;

  Future<void> signOut() async {
    final t = await tokens.read();
    try {
      if (t != null) await _send('POST', '/auth/logout', {'refresh_token': t});
    } on ApiException catch (_) {
      // Still sign out on this phone; the token expires by itself.
    }
    await clearSession();
  }

  Future<void> clearSession() async {
    _access = null;
    await tokens.write(null);
    for (final k in prefs.getKeys().where((k) => k.startsWith(_cachePrefix)).toList()) {
      await prefs.remove(k);
    }
  }

  Future<dynamic> _send(String method, String path, [Json? body]) async {
    if (_access == null) await _refresh();
    try {
      return await _request(method, path, body);
    } on ApiException catch (e) {
      if (e.status != 401 || !await _refresh()) rethrow;
      return _request(method, path, body);
    }
  }

  /// Refresh tokens rotate, so parallel callers must share one refresh.
  Future<bool> _refresh() =>
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh() async {
    final t = await tokens.read();
    if (t == null) return false;
    try {
      await _storeTokens(await _request('POST', '/auth/refresh', {'refresh_token': t}));
      return true;
    } on ApiException catch (e) {
      if (e.status == 401) {
        await clearSession();
        onSessionExpired?.call();
      }
      if (e.offline) rethrow;
      return false;
    }
  }

  Future<void> _storeTokens(dynamic data) async {
    _access = data['access_token'] as String;
    await tokens.write(data['refresh_token'] as String);
  }

  Future<dynamic> _request(String method, String path, [Json? body]) async {
    final auth = !path.startsWith('/auth/google') && !path.startsWith('/auth/refresh');
    try {
      final r = await dio.request<dynamic>(path,
          data: body,
          options: Options(method: method, headers: {
            if (auth && _access != null) 'Authorization': 'Bearer $_access',
          }));
      onConnectivity?.call(false);
      return r.data;
    } on DioException catch (e) {
      final res = e.response;
      if (res == null) {
        onConnectivity?.call(true);
        throw ApiException("I can't reach the internet right now.", offline: true);
      }
      onConnectivity?.call(false);
      final data = res.data;
      throw ApiException(
        res.statusCode! < 500 && data is Map && data['message'] is String
            ? data['message'] as String
            : 'Something went wrong on my side. Try again in a bit.',
        status: res.statusCode,
      );
    }
  }
}
