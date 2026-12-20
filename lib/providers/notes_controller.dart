import 'package:flutter/foundation.dart';

import '../core/database/encrypted_repository.dart';
import '../models/note.dart';

class NotesController extends ChangeNotifier {
  NotesController(this._repository, {this.onChanged});

  /// Called after every change (used to trigger the optional cloud backup).
  final VoidCallback? onChanged;

  final EncryptedRepository<Note> _repository;
  List<Note> _notes = const [];
  String _query = '';
  String? _category;
  bool _favoritesOnly = false;
  String? _loadError;

  List<Note> get all => _notes;
  int get total => _notes.length;
  String? get category => _category;
  bool get favoritesOnly => _favoritesOnly;
  String get query => _query;
  String? get loadError => _loadError;

  /// Built-in categories first, then any custom ones in use.
  List<String> get categories {
    final custom = _notes
        .map((n) => n.category)
        .where((c) => !NoteCategory.isBuiltIn(c))
        .toSet()
        .toList()
      ..sort();
    return [...NoteCategory.builtIn, ...custom];
  }

  /// Notes after search / category / favorites filters, newest first.
  List<Note> get visible {
    final q = _query.trim().toLowerCase();
    return _notes.where((n) {
      if (_favoritesOnly && !n.favorite) return false;
      if (_category != null && n.category != _category) return false;
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) ||
          n.content.toLowerCase().contains(q) ||
          n.category.toLowerCase().contains(q);
    }).toList();
  }

  bool get hasActiveFilter =>
      _query.trim().isNotEmpty || _category != null || _favoritesOnly;

  Future<void> load() async {
    try {
      _notes = await _repository.all();
      _loadError = null;
    } catch (_) {
      _notes = const [];
      _loadError = 'Could not load notes.';
    }
    notifyListeners();
  }

  Future<void> save(Note note) async {
    await _repository.upsert(note);
    final next = [..._notes.where((n) => n.id != note.id), note]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _notes = next;
    notifyListeners();
    onChanged?.call();
  }

  Future<void> toggleFavorite(Note note) {
    return save(note.copyWith(favorite: !note.favorite));
  }

  Future<void> delete(String id) async {
    await _repository.delete(id);
    _notes = _notes.where((n) => n.id != id).toList();
    notifyListeners();
    onChanged?.call();
  }

  Future<void> importAll(List<Note> notes, {required bool replace}) async {
    await _repository.importAll(notes, replace: replace);
    await load();
    onChanged?.call();
  }

  void setQuery(String value) {
    _query = value;
    notifyListeners();
  }

  void setCategory(String? value) {
    _category = value;
    if (value != null) _favoritesOnly = false;
    notifyListeners();
  }

  void setFavoritesOnly(bool value) {
    _favoritesOnly = value;
    if (value) _category = null;
    notifyListeners();
  }

  /// Drops every decrypted note from memory (called when the vault locks).
  void clear() {
    _notes = const [];
    _query = '';
    _category = null;
    _favoritesOnly = false;
    _loadError = null;
    notifyListeners();
  }
}
