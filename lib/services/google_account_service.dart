import 'package:google_sign_in/google_sign_in.dart';

import 'cloud_storage.dart';

/// What the app needs from a Google account (a fake is used in tests).
abstract class GoogleAccount {
  @override
  Future<String?> signIn({bool forceChooser = true});
  @override
  Future<String?> signInSilently();
  @override
  Future<Map<String, String>> authHeaders();
  @override
  Future<void> signOut();
  @override
  Future<void> disconnect();
}

/// Google sign-in for the user's own account. The only permission requested
/// is `drive.appdata` (a hidden app folder) plus the e-mail address.
class GoogleAccountService implements GoogleAccount {
  GoogleAccountService({GoogleSignIn? signIn})
      : _signIn = signIn ??
            GoogleSignIn(
              scopes: const [
                'email',
                'https://www.googleapis.com/auth/drive.appdata',
              ],
            );

  final GoogleSignIn _signIn;

  /// Shows the Google account chooser. Returns the e-mail or null if cancelled.
  Future<String?> signIn({bool forceChooser = true}) async {
    try {
      if (forceChooser) await _signIn.signOut();
      final account = await _signIn.signIn();
      return account?.email;
    } catch (_) {
      throw const CloudException(
        'Google sign-in failed. Check your internet connection and that Google '
        'Play services are available.',
      );
    }
  }

  /// Signs in again without UI if the user connected earlier.
  Future<String?> signInSilently() async {
    try {
      final account = _signIn.currentUser ?? await _signIn.signInSilently();
      return account?.email;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>> authHeaders() async {
    try {
      final account = _signIn.currentUser ?? await _signIn.signInSilently();
      if (account == null) {
        throw const CloudException('Please connect your Google account again.');
      }
      return await account.authHeaders;
    } on CloudException {
      rethrow;
    } catch (_) {
      throw const CloudException('Could not get permission from Google.');
    }
  }

  Future<void> signOut() async {
    try {
      await _signIn.signOut();
    } catch (_) {}
  }

  /// Signs out and revokes this app's access to the account.
  Future<void> disconnect() async {
    try {
      await _signIn.disconnect();
    } catch (_) {
      await signOut();
    }
  }
}
