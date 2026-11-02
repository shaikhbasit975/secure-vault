import 'dart:math';

class PasswordGenerator {
  PasswordGenerator({Random? random}) : _random = random ?? Random.secure();

  static const _upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const _lower = 'abcdefghijklmnopqrstuvwxyz';
  static const _digits = '0123456789';
  static const _symbols = r'!@#$%^&*()-_=+[]{};:,.?';

  static const minLength = 8;
  static const maxLength = 64;

  final Random _random;

  String generate({
    int length = 16,
    bool upper = true,
    bool lower = true,
    bool digits = true,
    bool symbols = true,
  }) {
    final pools = <String>[
      if (upper) _upper,
      if (lower) _lower,
      if (digits) _digits,
      if (symbols) _symbols,
    ];
    if (pools.isEmpty) {
      throw ArgumentError('Select at least one character type');
    }
    if (length < pools.length || length > 128) {
      throw ArgumentError('Invalid password length');
    }
    final all = pools.join();
    final chars = <String>[
      for (final pool in pools) pool[_random.nextInt(pool.length)],
      for (var i = pools.length; i < length; i++) all[_random.nextInt(all.length)],
    ];
    for (var i = chars.length - 1; i > 0; i--) {
      final j = _random.nextInt(i + 1);
      final tmp = chars[i];
      chars[i] = chars[j];
      chars[j] = tmp;
    }
    return chars.join();
  }
}
