class AppSettings {
  const AppSettings({
    this.autoLockSeconds = 60,
    this.clipboardClearSeconds = 30,
    this.biometricEnabled = false,
  });

  /// 0 means "lock immediately when the app goes to the background".
  static const autoLockOptions = [0, 30, 60, 300, 900];
  static const clipboardOptions = [15, 30, 60, 120];

  final int autoLockSeconds;
  final int clipboardClearSeconds;
  final bool biometricEnabled;

  AppSettings copyWith({
    int? autoLockSeconds,
    int? clipboardClearSeconds,
    bool? biometricEnabled,
  }) {
    return AppSettings(
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      clipboardClearSeconds: clipboardClearSeconds ?? this.clipboardClearSeconds,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'autoLockSeconds': autoLockSeconds,
        'clipboardClearSeconds': clipboardClearSeconds,
        'biometricEnabled': biometricEnabled,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    const defaults = AppSettings();
    final lock = json['autoLockSeconds'];
    final clip = json['clipboardClearSeconds'];
    return AppSettings(
      autoLockSeconds: lock is int && autoLockOptions.contains(lock)
          ? lock
          : defaults.autoLockSeconds,
      clipboardClearSeconds: clip is int && clipboardOptions.contains(clip)
          ? clip
          : defaults.clipboardClearSeconds,
      biometricEnabled: json['biometricEnabled'] == true,
    );
  }
}
