import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/database/app_database.dart';
import '../core/database/encrypted_repository.dart';
import '../core/security/auth_service.dart';
import '../core/security/auto_lock_guard.dart';
import '../core/security/biometric_gate.dart';
import '../core/security/crypto_service.dart';
import '../core/security/secure_store.dart';
import '../core/security/vault_session.dart';
import '../providers/auth_controller.dart';
import '../providers/cloud_controller.dart';
import '../providers/credentials_controller.dart';
import '../providers/images_controller.dart';
import '../providers/notes_controller.dart';
import '../providers/settings_controller.dart';
import '../repositories/vault_repositories.dart';
import '../services/backup_service.dart';
import '../services/clipboard_service.dart';
import '../services/cloud_storage.dart';
import '../services/cloud_sync_service.dart';
import '../services/data_wiper.dart';
import '../services/expiry_notifier.dart';
import '../services/expiry_scanner.dart';
import '../services/file_channel_service.dart';
import '../services/google_account_service.dart';
import '../services/image_file_store.dart';

/// Composition root: builds every service once at start-up.
class AppDependencies {
  AppDependencies._({
    required this.auth,
    required this.settings,
    required this.notes,
    required this.credentials,
    required this.images,
    required this.cloud,
    required this.backup,
    required this.clipboard,
    required this.files,
    required this.wiper,
    required this.autoLockGuard,
    required this.expiryNotifier,
    required this.expiryScanner,
  });

  final AuthController auth;
  final SettingsController settings;
  final NotesController notes;
  final CredentialsController credentials;
  final ImagesController images;
  final CloudController cloud;
  final BackupService backup;
  final ClipboardService clipboard;
  final FileChannelService files;
  final DataWiper wiper;
  final AutoLockGuard autoLockGuard;
  final ExpiryNotifier expiryNotifier;
  final ExpiryScanner expiryScanner;

  static Future<AppDependencies> create() async {
    final store = FlutterSecureStore();
    final crypto = CryptoService();
    final session = VaultSession();
    final guard = AutoLockGuard();
    final database = await AppDatabase.open();

    final notesRepo = createNotesRepository(db: database.db, crypto: crypto, session: session);
    final credentialsRepo =
        createCredentialsRepository(db: database.db, crypto: crypto, session: session);
    final foldersRepo = createFoldersRepository(db: database.db, crypto: crypto, session: session);
    final imagesRepo = createImagesRepository(db: database.db, crypto: crypto, session: session);

    final supportDir = await getApplicationSupportDirectory();
    final fileStore = ImageFileStore(
      crypto: crypto,
      session: session,
      directory: Directory('${supportDir.path}/vault_files'),
    );

    final notifier = ExpiryNotifier();
    await notifier.init();

    final settings = SettingsController(store);
    await settings.load();

    final authService = AuthService(store: store, crypto: crypto);
    final google = GoogleAccountService(guard);
    final sync = CloudSyncService(
      storage: DriveAppDataStorage(google.authHeaders),
      crypto: crypto,
      files: fileStore,
      repositories: <String, EncryptedRepository<dynamic>>{
        AppDatabase.notesTable: notesRepo,
        AppDatabase.credentialsTable: credentialsRepo,
        AppDatabase.foldersTable: foldersRepo,
        AppDatabase.imagesTable: imagesRepo,
      },
    );
    final cloud = CloudController(
      store: store,
      google: google,
      sync: sync,
      auth: authService,
      session: session,
    );
    await cloud.load();

    final auth = AuthController(
      auth: authService,
      session: session,
      biometric: LocalAuthBiometricGate(guard),
      settings: settings,
    );

    return AppDependencies._(
      auth: auth,
      settings: settings,
      notes: NotesController(notesRepo, onChanged: cloud.requestAutoBackup),
      credentials: CredentialsController(credentialsRepo, onChanged: cloud.requestAutoBackup),
      images: ImagesController(
        images: imagesRepo,
        folders: foldersRepo,
        files: fileStore,
        notifier: notifier,
        onChanged: cloud.requestAutoBackup,
      ),
      cloud: cloud,
      backup: BackupService(crypto),
      clipboard: ClipboardService(),
      files: FileChannelService(guard),
      wiper: DataWiper(
        [notesRepo, credentialsRepo, foldersRepo, imagesRepo],
        files: fileStore,
        notifier: notifier,
      ),
      autoLockGuard: guard,
      expiryNotifier: notifier,
      expiryScanner: ExpiryScanner(),
    );
  }
}
