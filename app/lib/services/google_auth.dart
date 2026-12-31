import 'package:google_sign_in/google_sign_in.dart';

import '../core/config.dart';
import '../data/api.dart';

/// Gets a Google ID token for the Go API to verify. Against the mock backend
/// Google is not contacted at all.
class GoogleAuth {
  Future<void>? _ready;

  /// Null when the student closes the Google sheet.
  Future<String?> idToken() async {
    if (Config.useMock || Config.devSignIn) return 'no-google-token';
    final google = GoogleSignIn.instance;
    try {
      await (_ready ??= google.initialize(
          serverClientId: Config.googleServerClientId.isEmpty
              ? null
              : Config.googleServerClientId));
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw ApiException("Google didn't confirm who you are. Try again.");
      return token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw ApiException("Google sign-in didn't work. Try again.");
    }
  }

  Future<void> signOut() async {
    if (!Config.useMock && _ready != null) await GoogleSignIn.instance.signOut();
  }
}
