/// Keep in sync with `version:` in pubspec.yaml (a unit test enforces this).
class AppInfo {
  AppInfo._();
  static const name = 'Secure Vault';
  static const version = '1.1.1';
  static const build = '3';

  /// SHA-1 of the permanent signing key bundled with this project
  /// (android_overlay/app/vault-release.p12). Register this one in Google Cloud.
  static const bundledKeySha1 =
      '38:02:7C:50:6D:41:D5:E3:E3:75:65:4E:C5:2A:DA:5F:B3:61:07:F7';
}
