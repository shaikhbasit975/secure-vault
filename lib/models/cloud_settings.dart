class CloudSettings {
  const CloudSettings({
    this.email,
    this.recoveryEnabled = false,
    this.autoBackup = false,
    this.lastBackupMs,
    this.protectionReady = false,
  });

  /// Google account the user connected (null when not connected).
  final String? email;

  /// PIN reset through the Google account is set up.
  final bool recoveryEnabled;
  final bool autoBackup;
  final int? lastBackupMs;

  /// The backup passphrase has been created and its key file uploaded.
  final bool protectionReady;

  bool get connected => email != null;

  DateTime? get lastBackup =>
      lastBackupMs == null ? null : DateTime.fromMillisecondsSinceEpoch(lastBackupMs!);

  CloudSettings copyWith({
    String? email,
    bool clearEmail = false,
    bool? recoveryEnabled,
    bool? autoBackup,
    int? lastBackupMs,
    bool? protectionReady,
  }) {
    return CloudSettings(
      email: clearEmail ? null : (email ?? this.email),
      recoveryEnabled: recoveryEnabled ?? this.recoveryEnabled,
      autoBackup: autoBackup ?? this.autoBackup,
      lastBackupMs: lastBackupMs ?? this.lastBackupMs,
      protectionReady: protectionReady ?? this.protectionReady,
    );
  }

  Map<String, dynamic> toJson() => {
        'email': email,
        'recoveryEnabled': recoveryEnabled,
        'autoBackup': autoBackup,
        'lastBackupMs': lastBackupMs,
        'protectionReady': protectionReady,
      };

  factory CloudSettings.fromJson(Map<String, dynamic> json) => CloudSettings(
        email: json['email'] as String?,
        recoveryEnabled: json['recoveryEnabled'] == true,
        autoBackup: json['autoBackup'] == true,
        lastBackupMs: json['lastBackupMs'] as int?,
        protectionReady: json['protectionReady'] == true,
      );
}
