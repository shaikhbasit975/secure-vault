import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/security/auto_lock_guard.dart';
import 'cloud_storage.dart';

/// What the app needs from a Google account (a fake is used in tests).
abstract class GoogleAccount {
  Future<String?> signIn({bool forceChooser = true});
  Future<String?> signInSilently();
  Future<Map<String, String>> authHeaders();
  Future<void> signOut();
  Future<void> disconnect();
}

/// Turns a raw Google sign-in error into a message the user can act on.
/// Returns null when the user simply cancelled.
String? explainSignInError(PlatformException e) {
  final raw = '${e.code} ${e.message ?? ''} ${e.details ?? ''}';
  // The status code follows the (possibly renamed) exception class: "h6: 10:".
  final codeMatch = RegExp(r'\w+:\s*(\d{1,5})\s*:').firstMatch(raw);
  final code = codeMatch == null ? null : int.parse(codeMatch.group(1)!);
  if (e.code == 'sign_in_canceled' || code == 12501 || raw.contains('12501')) return null;
  if (code == 10 || raw.contains('ApiException: 10') || raw.contains('DEVELOPER_ERROR')) {
    return 'Google sign-in is not set up for this build (error 10). The signing '
        'key (SHA-1) of this app is not registered in Google Cloud. Open '
        'Settings > Troubleshooting, copy the SHA-1 and add it to your Android '
        'OAuth client.';
  }
  if (code == 12500 || raw.contains('12500')) {
    return 'Google sign-in failed (error 12500). In Google Cloud finish the OAuth '
        'consent screen (app name and support e-mail) and add your Google '
        'account as a test user.';
  }
  if (e.code == 'network_error' || code == 7 || raw.contains('ApiException: 7')) {
    return 'No internet connection.';
  }
  if (code == 12502 || raw.contains('12502')) {
    return 'Another Google sign-in is already running. Wait a moment and try again.';
  }
  var detail = raw.trim();
  if (detail.length > 160) detail = '${detail.substring(0, 160)}...';
  return 'Google sign-in failed ($detail).';
}

/// Google sign-in for the user's own account. The only permission requested
/// is `drive.appdata` (a hidden app folder) plus the e-mail address.
class GoogleAccountService implements GoogleAccount {
  GoogleAccountService(this._guard, {GoogleSignIn? signIn})
      : _signIn = signIn ??
            GoogleSignIn(
              scopes: const [
                'email',
                'https://www.googleapis.com/auth/drive.appdata',
              ],
            );

  final AutoLockGuard _guard;
  final GoogleSignIn _signIn;

  /// Shows the Google account chooser. Returns the e-mail or null if cancelled.
  /// Auto-lock is paused meanwhile: the Google screen sends the app to the
  /// background, which must not lock the vault in the middle of a backup.
  @override
  Future<String?> signIn({bool forceChooser = true}) {
    return _guard.runSuspended(() async {
      if (forceChooser) {
        try {
          await _signIn.signOut();
        } catch (_) {}
      }
      try {
        final account = await _signIn.signIn();
        return account?.email;
      } on PlatformException catch (e) {
        final message = explainSignInError(e);
        if (message == null) return null;
        throw CloudException(message);
      } catch (_) {
        throw const CloudException(
          'Google sign-in failed. Check your internet connection and that Google '
          'Play services are available.',
        );
      }
    });
  }

  /// Signs in again without UI if the user connected earlier.
  @override
  Future<String?> signInSilently() async {
    try {
      final account = _signIn.currentUser ?? await _signIn.signInSilently();
      return account?.email;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Map<String, String>> authHeaders() async {
    try {
      final account = _signIn.currentUser ?? await _signIn.signInSilently();
      if (account == null) {
        throw const CloudException('Please connect your Google account again.');
      }
      return await account.authHeaders;
    } on CloudException {
      rethrow;
    } on PlatformException catch (e) {
      throw CloudException(
        explainSignInError(e) ?? 'Google sign-in was cancelled.',
      );
    } catch (_) {
      throw const CloudException('Could not get permission from Google.');
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _signIn.signOut();
    } catch (_) {}
  }

  /// Signs out and revokes this app's access to the account.
  @override
  Future<void> disconnect() async {
    try {
      await _signIn.disconnect();
    } catch (_) {
      await signOut();
    }
  }
}
