import '../core/database/encrypted_repository.dart';

/// Deletes every stored record (used by "Delete all vault data").
class DataWiper {
  DataWiper(this._repositories);

  final List<EncryptedRepository<dynamic>> _repositories;

  Future<void> deleteAll() async {
    for (final repository in _repositories) {
      await repository.deleteAll();
    }
  }
}
