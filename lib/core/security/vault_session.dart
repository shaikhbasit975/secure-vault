import 'dart:typed_data';

class VaultLockedException implements Exception {
  const VaultLockedException();

  @override
  String toString() => 'The vault is locked.';
}

/// Holds the decrypted vault key in memory only while the vault is unlocked.
class VaultSession {
  Uint8List? _key;

  bool get isUnlocked => _key != null;

  Uint8List get key {
    final current = _key;
    if (current == null) throw const VaultLockedException();
    return current;
  }

  void attach(Uint8List key) {
    if (identical(_key, key)) return;
    lock();
    _key = key;
  }

  /// Zero-fills the key bytes and forgets them.
  void lock() {
    final current = _key;
    if (current != null) {
      current.fillRange(0, current.length, 0);
    }
    _key = null;
  }
}
