import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/services/cloud_storage.dart';
import 'package:secure_vault/services/google_account_service.dart';

Uint8List _body(Object json) => Uint8List.fromList(utf8.encode(jsonEncode(json)));

void main() {
  group('explainSignInError', () {
    test('error 10 explains the SHA-1 problem', () {
      final message = explainSignInError(PlatformException(
        code: 'sign_in_failed',
        message: 'com.google.android.gms.common.api.ApiException: 10: ',
      ));
      expect(message, contains('SHA-1'));
      expect(message, contains('Troubleshooting'));
    });

    test('error 10 is recognised even when R8 renamed the exception class', () {
      final message = explainSignInError(
        PlatformException(code: 'sign_in_failed', message: 'h6: 10:'),
      );
      expect(message, contains('SHA-1'));
    });

    test('error 12500 points to the consent screen', () {
      final message = explainSignInError(PlatformException(
        code: 'sign_in_failed',
        message: 'com.google.android.gms.common.api.ApiException: 12500: ',
      ));
      expect(message, contains('consent screen'));
      expect(message, contains('test user'));
    });

    test('cancelling is not an error', () {
      expect(explainSignInError(PlatformException(code: 'sign_in_canceled')), isNull);
      expect(
        explainSignInError(PlatformException(
          code: 'sign_in_failed',
          message: 'ApiException: 12501: ',
        )),
        isNull,
      );
    });

    test('network problems', () {
      expect(
        explainSignInError(PlatformException(code: 'network_error')),
        contains('internet'),
      );
    });

    test('unknown errors keep their details', () {
      final message = explainSignInError(PlatformException(code: 'weird', message: 'boom'))!;
      expect(message, contains('weird'));
      expect(message, contains('boom'));
    });
  });

  group('driveErrorMessage', () {
    test('Drive API not enabled', () {
      final message = driveErrorMessage(
        403,
        _body({
          'error': {
            'code': 403,
            'message': 'Google Drive API has not been used in project 123 before or it is disabled.',
            'errors': [
              {'reason': 'accessNotConfigured'},
            ],
            'status': 'PERMISSION_DENIED',
          },
        }),
      );
      expect(message, contains('Google Drive API'));
      expect(message, contains('Enable'));
    });

    test('missing permission', () {
      final message = driveErrorMessage(
        403,
        _body({
          'error': {
            'errors': [
              {'reason': 'insufficientPermissions'},
            ],
          },
        }),
      );
      expect(message, contains('access'));
    });

    test('expired session and full storage', () {
      expect(driveErrorMessage(401, Uint8List(0)), contains('expired'));
      expect(
        driveErrorMessage(
          403,
          _body({
            'error': {
              'errors': [
                {'reason': 'storageQuotaExceeded'},
              ],
            },
          }),
        ),
        contains('full'),
      );
    });

    test('unreadable bodies still give a useful message', () {
      expect(
        driveErrorMessage(500, Uint8List.fromList(utf8.encode('<html>oops</html>'))),
        'Google Drive error (500).',
      );
    });
  });
}
