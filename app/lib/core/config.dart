import 'package:flutter/foundation.dart';
class Config {
  /// Base URL of the Go API, e.g. https://host/api/v1. Empty = mock backend.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// OAuth *web/server* client ID; the audience the Go API checks.
  static const googleServerClientId =
      String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  /// Set to "admin" to try the admin tools against the mock backend.
  static const mockRole =
      String.fromEnvironment('MOCK_ROLE', defaultValue: 'student');
  /// Signs in through the API's test login instead of Google. Debug builds only.
  static const devSignIn =
      kDebugMode && bool.fromEnvironment('DEV_SIGN_IN') && apiBaseUrl != '';
  static bool get useMock => apiBaseUrl.isEmpty;
}
