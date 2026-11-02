import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/security/password_generator.dart';
import 'package:secure_vault/core/utils/app_info.dart';
import 'package:secure_vault/core/utils/formatters.dart';
import 'package:secure_vault/core/utils/validators.dart';

void main() {
  group('PasswordGenerator', () {
    final generator = PasswordGenerator();

    test('respects length and includes every selected character type', () {
      for (var i = 0; i < 50; i++) {
        final p = generator.generate(length: 12);
        expect(p.length, 12);
        expect(RegExp(r'[A-Z]').hasMatch(p), isTrue);
        expect(RegExp(r'[a-z]').hasMatch(p), isTrue);
        expect(RegExp(r'[0-9]').hasMatch(p), isTrue);
        expect(RegExp(r'[^A-Za-z0-9]').hasMatch(p), isTrue);
      }
    });

    test('only digits when only digits are selected', () {
      final p = generator.generate(
        length: 20,
        upper: false,
        lower: false,
        symbols: false,
      );
      expect(RegExp(r'^[0-9]{20}$').hasMatch(p), isTrue);
    });

    test('rejects invalid options', () {
      expect(
        () => generator.generate(upper: false, lower: false, digits: false, symbols: false),
        throwsArgumentError,
      );
      expect(() => generator.generate(length: 2), throwsArgumentError);
    });

    test('two passwords differ', () {
      expect(generator.generate(length: 24), isNot(generator.generate(length: 24)));
    });
  });

  group('Validators', () {
    test('PIN format', () {
      expect(Validators.isValidPin('123456'), isTrue);
      expect(Validators.isValidPin('12345'), isFalse);
      expect(Validators.isValidPin('12345a'), isFalse);
    });

    test('weak PINs are flagged', () {
      expect(Validators.isWeakPin('111111'), isTrue);
      expect(Validators.isWeakPin('123456'), isTrue);
      expect(Validators.isWeakPin('654321'), isTrue);
      expect(Validators.isWeakPin('482913'), isFalse);
    });
  });

  group('Formatters', () {
    final now = DateTime(2026, 11, 2, 15);
    test('dates', () {
      expect(formatDate(DateTime(2026, 11, 2, 9, 5), now: now), 'Today, 09:05');
      expect(formatDate(DateTime(2026, 11, 1, 18, 0), now: now), 'Yesterday, 18:00');
      expect(formatDate(DateTime(2026, 3, 4), now: now), '4 Mar 2026');
    });
  });

  test('AppInfo matches the pubspec version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*(\S+)\+(\d+)', multiLine: true).firstMatch(pubspec);
    expect(match, isNotNull);
    expect(AppInfo.version, match!.group(1));
    expect(AppInfo.build, match.group(2));
  });
}
