# Passcode & Secure Notes Vault (Flutter, Android)

Offline, encrypted notes and password vault. Light mode only, no account, no
cloud, no INTERNET permission, no ads, no analytics.

> **Verification status — please read.**
> This source was written in an environment that had **no Flutter SDK, no
> Android SDK and no network**. `flutter analyze`, `flutter test`, and the
> release build have **not been run**, so nothing here is verified yet, there is
> **no APK** and **no APK size report**. The steps below produce them on your
> machine. Send me any analyzer, test or build errors and I will fix them.

## 1. Requirements

* Flutter stable **3.24 or newer** (current stable recommended), Android SDK, JDK 17+.
* To run the database tests on a desktop: SQLite available to the host
  (Linux: `sudo apt install libsqlite3-dev`; Windows: `sqlite3.dll` on PATH).

## 2. Set up

```sh
# in an empty folder: create the Android scaffolding that matches YOUR Flutter version
flutter create --org com.securevault --project-name secure_vault --platforms android .

# copy this project's files over it
#   lib/  test/  pubspec.yaml  analysis_options.yaml  tools/  android_overlay/  README.md

sh tools/apply_android_overlay.sh      # (Linux/macOS Git-Bash; GNU sed) manifest, MainActivity, theme, icon, minSdk 23, R8 shrinking
flutter pub get
```

The application id must stay `com.securevault.secure_vault` because
`MainActivity.kt` uses that package name.

## 3. Check, test, build

```sh
flutter analyze
flutter test
flutter run                      # on a real device (biometrics, FLAG_SECURE)
sh tools/size_report.sh          # universal + per-ABI release APKs -> APK_SIZE_REPORT.md
```

Outputs are in `build/app/outputs/flutter-apk/`. Release builds are signed
with the debug key until you add your own keystore.

## 4. Architecture

| Layer | Purpose |
|-------|---------|
| `core/security` | AES-256-GCM + PBKDF2 (`CryptoService`), PIN/key management (`AuthService`), in-memory key (`VaultSession`), auto-lock policy, biometrics, password generator |
| `core/database` | SQLite (`sqflite`) with a generic encrypted-record repository |
| `repositories`, `services` | Notes/credential repositories, encrypted backup, clipboard auto-clear, file channel, data wipe |
| `providers` | State (`provider`): auth, settings, notes, credentials |
| `screens`, `widgets`, `core/theme` | UI |

**Keys.** A random 256-bit vault key encrypts every record (AES-256-GCM, fresh
nonce per record, record id as authenticated data). The vault key is wrapped by
a key derived from the PIN (PBKDF2-HMAC-SHA256, 300,000 iterations, random
salt, count stored per record). The PIN is never stored; successful
authenticated unwrapping is the verifier. The wrapped key and settings live in
Android Keystore-backed `flutter_secure_storage`.

**Database.** Rows hold only `id`, `updated_at` and one encrypted blob. Title,
content, category, favorite flag, username, password and URL are all inside
the blob, so nothing readable sits in tables or indexes. Search runs on
decrypted records in memory. `PRAGMA secure_delete` is on, migrations are
step-based (`AppDatabase._migrations`).

**Brute force.** 5 free attempts, then 30 s, 60 s, 120 s ... up to 1 hour.

**Auto-lock.** Immediately / 30 s / 1 / 5 / 15 min after the app goes to the
background. Locking zero-fills the key, clears decrypted lists, pops open
screens and clears a pending clipboard copy. Android backup/device transfer is
disabled for app data.

**Screenshots.** `FLAG_SECURE` is set for the whole activity (also hides the
recent-apps preview).

**Backups.** Exported with a *separate backup password* (min. 8 chars):
PBKDF2 -> AES-256-GCM, header bound as authenticated data. Import verifies the
GCM tag first, shows counts, and requires an explicit Merge / Replace choice
(Replace asks again). Files are saved/opened via the system file picker (no
storage permission).

## 5. Known limitations (honest list)

* **Biometrics** use `local_auth`: a successful system prompt releases the
  vault key from Keystore-backed storage. This is *not* a Keystore key bound
  to `BiometricPrompt` `CryptoObject` (that needs native code beyond
  `local_auth`). A stronger version is a good follow-up.
* **PBKDF2** was chosen over Argon2id because pure-Dart Argon2id is slow on
  phones. PBKDF2 runs in a background isolate; first unlock/creation may take
  1-2 s on low-end devices.
* The **clipboard timer** lives in the app process; if Android kills the app
  before it fires, the copied text stays until overwritten. Locking clears it.
* A **forgotten PIN is unrecoverable** by design ("Forgot PIN?" erases the vault).
* Package versions use caret ranges and could not be resolved offline here;
  if `flutter pub get` reports a conflict, tell me and I will adjust.

## 6. Test coverage (`flutter test`)

PIN creation/verification, wrong PIN + lock-out, PIN change, encryption/
decryption/tamper detection, note create/edit/delete, credential storage,
plaintext-not-in-database, persistence across reopen, backup export/import/
wrong password/tampering, auto-lock policy, controller lock clears key,
biometric flow, password generator, validators, version consistency.

## 7. Manual release checklist

1. Fresh install -> splash -> create PIN -> optional biometrics.
2. Wrong PIN x5 -> lock-out timer.
3. Add notes/passwords, kill app, reopen -> data persists after unlock.
4. Background app (with each auto-lock setting) -> locked on return.
5. Try a screenshot / check recent-apps preview -> blocked.
6. Export backup -> delete all data -> import backup (merge and replace).
7. Upgrade install over a previous build -> data still opens.
8. Compare APK sizes in `APK_SIZE_REPORT.md`.
