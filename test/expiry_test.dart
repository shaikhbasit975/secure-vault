import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/models/vault_image.dart';
import 'package:secure_vault/services/expiry_date_parser.dart';
import 'package:secure_vault/services/expiry_notifier.dart';

VaultImage _image({DateTime? expiry, int alertDays = 30}) {
  final t = DateTime(2026, 1, 1);
  return VaultImage(
    id: 'i',
    folderId: null,
    name: 'passport',
    mime: 'image/jpeg',
    sizeBytes: 10,
    createdAt: t,
    updatedAt: t,
    expiresOn: expiry,
    alertDays: alertDays,
  );
}

void main() {
  group('ExpiryDateParser', () {
    test('reads the date after "Date of Expiry"', () {
      const text = 'PAKISTAN\nDate of Birth 01.01.1990\nDate of Issue 12.05.2019\n'
          'Date of Expiry 12.05.2029';
      expect(ExpiryDateParser.bestExpiry(text), DateTime(2029, 5, 12));
    });

    test('without a keyword the latest date wins', () {
      expect(
        ExpiryDateParser.bestExpiry('Born 5/3/1985  Issued 14 Mar 2020  14 Mar 2030'),
        DateTime(2030, 3, 14),
      );
    });

    test('understands several formats', () {
      expect(ExpiryDateParser.bestExpiry('Expires 2031-08-09'), DateTime(2031, 8, 9));
      expect(ExpiryDateParser.bestExpiry('EXPIRES: MAY 12, 2029'), DateTime(2029, 5, 12));
      expect(ExpiryDateParser.bestExpiry('Valid until 3rd June 2027'), DateTime(2027, 6, 3));
      expect(ExpiryDateParser.bestExpiry('exp 25/12/2030'), DateTime(2030, 12, 25));
    });

    test('swaps month and day when the month cannot be right', () {
      expect(ExpiryDateParser.bestExpiry('Expiry 12/25/2030'), DateTime(2030, 12, 25));
    });

    test('ignores impossible or incomplete dates', () {
      expect(ExpiryDateParser.bestExpiry('Expiry 31.02.2029'), isNull);
      expect(ExpiryDateParser.bestExpiry('Exp 09/28'), isNull);
      expect(ExpiryDateParser.bestExpiry('no dates here'), isNull);
    });

    test('findDates returns sorted unique dates', () {
      final dates = ExpiryDateParser.findDates('12.05.2029 and 01.01.1990 and 12.05.2029');
      expect(dates, [DateTime(1990, 1, 1), DateTime(2029, 5, 12)]);
    });
  });

  group('VaultImage expiry status', () {
    final now = DateTime(2026, 6, 1, 15);

    test('no expiry date', () {
      expect(_image().statusAt(now), ExpiryStatus.none);
      expect(_image().daysLeft(now), isNull);
    });

    test('ok, soon, today and expired', () {
      expect(_image(expiry: DateTime(2026, 12, 1)).statusAt(now), ExpiryStatus.ok);
      expect(_image(expiry: DateTime(2026, 6, 20)).statusAt(now), ExpiryStatus.soon);
      expect(_image(expiry: DateTime(2026, 6, 1)).statusAt(now), ExpiryStatus.soon);
      expect(_image(expiry: DateTime(2026, 6, 1)).daysLeft(now), 0);
      expect(_image(expiry: DateTime(2026, 5, 31)).statusAt(now), ExpiryStatus.expired);
    });

    test('the alert window follows alertDays', () {
      final expiry = DateTime(2026, 7, 20);
      expect(_image(expiry: expiry, alertDays: 30).statusAt(now), ExpiryStatus.ok);
      expect(_image(expiry: expiry, alertDays: 60).statusAt(now), ExpiryStatus.soon);
    });

    test('json round trip keeps the expiry date', () {
      final image = _image(expiry: DateTime(2029, 5, 12), alertDays: 14);
      final copy = VaultImage.fromJson(image.toJson());
      expect(copy.expiresOn, DateTime(2029, 5, 12));
      expect(copy.alertDays, 14);
      expect(VaultImage.fromJson(_image().toJson()).expiresOn, isNull);
    });
  });

  group('ExpiryNotifier.alertTimes', () {
    final image = _image(expiry: DateTime(2026, 3, 1), alertDays: 30);

    test('schedules the alert start and the expiry day at 09:00', () {
      final times = ExpiryNotifier.alertTimes(image, DateTime(2026, 1, 1));
      expect(times, [DateTime(2026, 1, 30, 9), DateTime(2026, 3, 1, 9)]);
    });

    test('only future times are scheduled', () {
      expect(
        ExpiryNotifier.alertTimes(image, DateTime(2026, 2, 10)),
        [DateTime(2026, 3, 1, 9)],
      );
      expect(ExpiryNotifier.alertTimes(image, DateTime(2026, 4, 1)), isEmpty);
    });

    test('no expiry means no alerts', () {
      expect(ExpiryNotifier.alertTimes(_image(), DateTime(2026, 1, 1)), isEmpty);
    });
  });
}
