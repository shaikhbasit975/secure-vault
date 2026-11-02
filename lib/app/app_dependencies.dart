import '../core/database/app_database.dart';
import '../core/security/auth_service.dart';
import '../core/security/auto_lock_guard.dart';
import '../core/security/biometric_gate.dart';
import '../core/security/crypto_service.dart';
import '../core/security/secure_store.dart';
import '../core/security/vault_session.dart';
import '../providers/auth_controller.dart';
import '../providers/credentials_controller.dart';
import '../providers/notes_controller.dart';
import '../providers/settings_controller.dart';
import '../repositories/vault_repositories.dart';
import '../services/backup_service.dart';
import '../services/clipboard_service.dart';
import '../services/data_wiper.dart';
import '../services/file_channel_service.dart';

/// Composition root: builds every service once at start-up.
class AppDependencies {
  AppDependencies._({
    required this.auth,
    required this.settings,
    required this.notes,
    required this.credentials,
    required this.backup,
    required this.clipboard,
    required this.files,
    required this.wiper,
    required this.autoLockGuard,
  });

  final AuthController auth;
  final SettingsController settings;
  final NotesController notes;
  final CredentialsController credentials;
  final BackupService backup;
  final ClipboardService clipboard;
  final FileChannelService files;
  final DataWiper wiper;
  final AutoLockGuard autoLockGuard;

  static Future<AppDependencies> create() async {
    final store = FlutterSecureStore();
    final crypto = CryptoService();
    final session = VaultSession();
    final guard = AutoLockGuard();
    final database = await AppDatabase.open();

    final notesRepo = createNotesRepository(
      db: database.db,
      crypto: crypto,
      session: session,
    );
    final credentialsRepo = createCredentialsRepository(
      db: database.db,
      crypto: crypto,
      session: session,
    );

    final settings = SettingsController(store);
    await settings.load();

    final auth = AuthController(
      auth: AuthService(store: store, crypto: crypto),
      session: session,
      biometric: LocalAuthBiometricGate(guard),
      settings: settings,
    );

    return AppDependencies._(
      auth: auth,
      settings: settings,
      notes: NotesController(notesRepo),
      credentials: CredentialsController(credentialsRepo),
      backup: BackupService(crypto),
      clipboard: ClipboardService(),
      files: FileChannelService(guard),
      wiper: DataWiper([notesRepo, credentialsRepo]),
      autoLockGuard: guard,
    );
  }
}
