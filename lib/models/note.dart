import 'package:flutter/material.dart';

class NoteCategory {
  NoteCategory._();
  static const personal = 'Personal';
  static const passwords = 'Passwords';
  static const banking = 'Banking';
  static const work = 'Work';
  static const important = 'Important';
  static const builtIn = [personal, passwords, banking, work, important];
  static const defaultCategory = personal;
  static const maxCustomLength = 24;

  static bool isBuiltIn(String category) => builtIn.contains(category);

  static IconData iconFor(String category) {
    switch (category) {
      case personal:
        return Icons.person_outline_rounded;
      case passwords:
        return Icons.key_rounded;
      case banking:
        return Icons.account_balance_outlined;
      case work:
        return Icons.work_outline_rounded;
      case important:
        return Icons.priority_high_rounded;
      default:
        return Icons.label_outline_rounded;
    }
  }
}

class Note {
  const Note({
    required this.id,
    required this.title,
    required this.content,
    required this.category,
    required this.favorite,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String content;
  final String category;
  final bool favorite;
  final DateTime createdAt;
  final DateTime updatedAt;

  Note copyWith({
    String? title,
    String? content,
    String? category,
    bool? favorite,
    DateTime? updatedAt,
  }) {
    return Note(
      id: id,
      title: title ?? this.title,
      content: content ?? this.content,
      category: category ?? this.category,
      favorite: favorite ?? this.favorite,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'category': category,
        'favorite': favorite,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory Note.fromJson(Map<String, dynamic> json) => Note(
        id: json['id'] as String,
        title: json['title'] as String,
        content: json['content'] as String,
        category: (json['category'] as String?) ?? NoteCategory.defaultCategory,
        favorite: (json['favorite'] as bool?) ?? false,
        createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int),
      );
}
