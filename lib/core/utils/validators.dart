class Validators {
  Validators._();

  static const pinLength = 6;
  static final RegExp _pinPattern = RegExp(r'^\d{6}$');

  static bool isValidPin(String pin) => _pinPattern.hasMatch(pin);

  /// Rejects the most predictable PINs (all same digit, simple sequences).
  static bool isWeakPin(String pin) {
    if (!isValidPin(pin)) return true;
    if (pin.split('').toSet().length == 1) return true;
    const ascending = '0123456789';
    const descending = '9876543210';
    return ascending.contains(pin) || descending.contains(pin);
  }

  static String? requiredText(String? value, {String message = 'This field is required'}) {
    if (value == null || value.trim().isEmpty) return message;
    return null;
  }

  static String? maxLength(String? value, int max) {
    if (value != null && value.length > max) return 'Use at most $max characters';
    return null;
  }

  static String? backupPassword(String? value) {
    if (value == null || value.length < 8) return 'Use at least 8 characters';
    return null;
  }
}
