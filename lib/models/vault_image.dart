enum ExpiryStatus { none, ok, soon, expired }

class VaultImage {
  const VaultImage({
    required this.id,
    required this.folderId,
    required this.name,
    required this.mime,
    required this.sizeBytes,
    required this.createdAt,
    required this.updatedAt,
    this.expiresOn,
    this.alertDays = defaultAlertDays,
  });

  static const defaultAlertDays = 30;
  static const alertOptions = [7, 14, 30, 60, 90];

  final String id;

  /// Null for images at the top level.
  final String? folderId;
  final String name;
  final String mime;
  final int sizeBytes;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Expiry date of the document shown in the picture (date only), if set.
  final DateTime? expiresOn;

  /// How many days before [expiresOn] the alert starts.
  final int alertDays;

  VaultImage copyWith({
    String? name,
    String? folderId,
    bool moveToRoot = false,
    DateTime? expiresOn,
    bool clearExpiry = false,
    int? alertDays,
    DateTime? updatedAt,
  }) {
    return VaultImage(
      id: id,
      folderId: moveToRoot ? null : (folderId ?? this.folderId),
      name: name ?? this.name,
      mime: mime,
      sizeBytes: sizeBytes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      expiresOn: clearExpiry ? null : (expiresOn ?? this.expiresOn),
      alertDays: alertDays ?? this.alertDays,
    );
  }

  /// Whole days from today until expiry (negative when already expired).
  int? daysLeft(DateTime now) {
    final expiry = expiresOn;
    if (expiry == null) return null;
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(expiry.year, expiry.month, expiry.day);
    return day.difference(today).inDays;
  }

  ExpiryStatus statusAt(DateTime now) {
    final left = daysLeft(now);
    if (left == null) return ExpiryStatus.none;
    if (left < 0) return ExpiryStatus.expired;
    if (left <= alertDays) return ExpiryStatus.soon;
    return ExpiryStatus.ok;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'folderId': folderId,
        'name': name,
        'mime': mime,
        'sizeBytes': sizeBytes,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
        'expiresOn': expiresOn?.millisecondsSinceEpoch,
        'alertDays': alertDays,
      };

  factory VaultImage.fromJson(Map<String, dynamic> json) {
    final expiry = json['expiresOn'] as int?;
    return VaultImage(
      id: json['id'] as String,
      folderId: json['folderId'] as String?,
      name: json['name'] as String,
      mime: (json['mime'] as String?) ?? 'image/*',
      sizeBytes: (json['sizeBytes'] as int?) ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int),
      expiresOn: expiry == null ? null : DateTime.fromMillisecondsSinceEpoch(expiry),
      alertDays: (json['alertDays'] as int?) ?? defaultAlertDays,
    );
  }
}
