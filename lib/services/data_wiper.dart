import '../core/database/encrypted_repository.dart';
import 'expiry_notifier.dart';
import 'image_file_store.dart';

/// Deletes every stored record, encrypted picture file and scheduled alert
/// (used by "Delete all vault data" and "Forgot PIN -> erase vault").
class DataWiper {
  DataWiper(this._repositories, {this.files, this.notifier});

  final List<EncryptedRepository<dynamic>> _repositories;
  final ImageFileStore? files;
  final ExpiryNotifier? notifier;

  Future<void> deleteAll() async {
    for (final repository in _repositories) {
      await repository.deleteAll();
    }
    await files?.deleteAll();
    await notifier?.cancelAll();
  }
}
