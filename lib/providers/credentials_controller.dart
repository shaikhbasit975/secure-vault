import 'package:flutter/foundation.dart';

import '../core/database/encrypted_repository.dart';
import '../models/credential.dart';

class CredentialsController extends ChangeNotifier {
  CredentialsController(this._repository, {this.onChanged});

  /// Called after every change (used to trigger the optional cloud backup).
  final VoidCallback? onChanged;

  final EncryptedRepository<Credential> _repository;
  List<Credential> _items = const [];
  String _query = '';
  String? _loadError;

  List<Credential> get all => _items;
  int get total => _items.length;
  String get query => _query;
  String? get loadError => _loadError;

  List<Credential> get visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return _items.where((c) {
      return c.name.toLowerCase().contains(q) ||
          c.username.toLowerCase().contains(q) ||
          c.url.toLowerCase().contains(q) ||
          c.description.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> load() async {
    try {
      _items = await _repository.all();
      _loadError = null;
    } catch (_) {
      _items = const [];
      _loadError = 'Could not load saved passwords.';
    }
    notifyListeners();
  }

  Future<void> save(Credential item) async {
    await _repository.upsert(item);
    final next = [..._items.where((c) => c.id != item.id), item]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _items = next;
    notifyListeners();
    onChanged?.call();
  }

  Future<void> delete(String id) async {
    await _repository.delete(id);
    _items = _items.where((c) => c.id != id).toList();
    notifyListeners();
    onChanged?.call();
  }

  Future<void> importAll(List<Credential> items, {required bool replace}) async {
    await _repository.importAll(items, replace: replace);
    await load();
    onChanged?.call();
  }

  void setQuery(String value) {
    _query = value;
    notifyListeners();
  }

  void clear() {
    _items = const [];
    _query = '';
    _loadError = null;
    notifyListeners();
  }
}
