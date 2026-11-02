class Credential {
  const Credential({
    required this.id,
    required this.name,
    required this.username,
    required this.password,
    required this.url,
    required this.description,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String username;
  final String password;
  final String url;
  final String description;
  final DateTime createdAt;
  final DateTime updatedAt;

  Credential copyWith({
    String? name,
    String? username,
    String? password,
    String? url,
    String? description,
    DateTime? updatedAt,
  }) {
    return Credential(
      id: id,
      name: name ?? this.name,
      username: username ?? this.username,
      password: password ?? this.password,
      url: url ?? this.url,
      description: description ?? this.description,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'username': username,
        'password': password,
        'url': url,
        'description': description,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory Credential.fromJson(Map<String, dynamic> json) => Credential(
        id: json['id'] as String,
        name: json['name'] as String,
        username: (json['username'] as String?) ?? '',
        password: json['password'] as String,
        url: (json['url'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int),
      );
}
