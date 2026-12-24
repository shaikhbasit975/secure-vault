# Passcode & Secure Notes Vault (Flutter, Android)

Offline-first, encrypted notes, passwords and image vault. Light mode only, no
ads, no analytics. Works fully offline; the Google backup / PIN reset is
**optional** and the network is used only after you connect a Google account.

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
sh tools/size_report.sh          # arm64 + armv7 release APKs -> APK_SIZE_REPORT.md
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

**Image vault.** Pictures are stored as AES-256-GCM encrypted files in the
app's private folder (plus an encrypted thumbnail); folder names, picture names
and expiry dates live inside encrypted database rows. Folders can be nested.
**Expiry alerts.** Each picture can have an expiry date and an alert period
(7-90 days). Alerts show as a banner, a badge on the Images tab, a dialog after
unlock, and phone notifications (generic text, never file names). "Read from
picture" runs ML Kit OCR on the device and suggests a date that you confirm.
**Document scanning.** *Images -> Add / Scan -> Scan document* opens Google's
ML Kit Document Scanner (Play services): camera, automatic edge detection,
crop, filters, up to 10 pages. Pages are encrypted into the current folder as
`Scan <date> pN.jpg`, the temporary scan files are overwritten and deleted, and
the app offers to read the expiry date from the scan. Select pages and tap the
PDF icon to export them as a PDF (unencrypted file, page size follows the
picture; JPEG pages are embedded as they are, so the PDF is not larger).
Needs Google Play services; on other phones use "Choose from gallery".
**Google (optional).** See section 9.

**Screenshots.** `FLAG_SECURE` is set for the whole activity (also hides the
recent-apps preview).

**Backups.** Exported with a *separate backup password* (min. 8 chars):
PBKDF2 -> AES-256-GCM, header bound as authenticated data. Import verifies the
GCM tag first, shows counts, and requires an explicit Merge / Replace choice
(Replace asks again). Files are saved/opened via the system file picker (no
storage permission).

## 5. Known limitations (honest list)

* **Not verified here:** like the first version, none of this was compiled or
  run (no Flutter/Android SDK in the authoring environment). The Google, ML Kit
  and notification plugins in particular must be tried on a real phone.
* **Document scanner:** uses `play-services-mlkit-document-scanner:16.0.0-beta1`
  directly from Kotlin (no Flutter plugin). If Gradle cannot resolve it, change
  the version in `tools/patch_gradle.py`.
* **Google plugin versions are pinned to their stable APIs**
  (`google_sign_in ^6`, `flutter_local_notifications ^19`); newer major
  versions have different APIs and are intentionally excluded.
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

Image vault (encrypted files, folders, move/delete, tamper detection), expiry
dates and alert times, date-from-text parser, database migration v1 to v2,
Google backup/restore/PIN reset flow (with fakes), PIN creation/verification, wrong PIN + lock-out, PIN change, encryption/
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

## 8. Keeping the APK small

* Install **`app-arm64-v8a-release.apk`** (all modern phones). Do not use a
  universal APK: it contains three CPU architectures.
* Already enabled: R8 code shrinking, resource shrinking, obfuscation,
  icon-font tree shaking, compressed native libraries (`useLegacyPackaging`),
  no image/font assets, only 6 runtime packages.
* For the Play Store upload an **AAB** (`flutter build appbundle --release`);
  Google then delivers a per-device APK of roughly the arm64 size.
* To see what is big: `flutter build apk --release --target-platform android-arm64 --analyze-size`.

## 9. Google account: backup, restore and PIN reset

Everything is optional and off until you connect an account in
*Settings -> Google account -> Backup & PIN recovery*.

* **What is uploaded:** only ciphertext (database rows and encrypted picture
  files), in the hidden Drive *appDataFolder* (scope `drive.appdata`, which is
  not a "sensitive" Google scope).
* **Backup passphrase:** you choose it when setting up. It wraps the vault key
  in `keyfile.json` and is never stored. New phone: *Restore from Google
  account* on the first screen -> sign in -> passphrase -> new PIN.
* **Forgot PIN:** *Forgot PIN? -> Reset with Google account*. You sign in to
  the connected account and choose a new PIN. Nothing is e-mailed: a mailed PIN
  would sit in the mailbox as plain text and needs the restricted Gmail send
  scope. How it works: a random recovery key is stored only in your Google
  account, the phone keeps the vault key wrapped with it. Neither half opens the
  vault alone.
* **Trade-off:** anyone who has your Google account *and* your phone can reset
  the PIN. Use a strong Google password and 2-step verification, or leave PIN
  recovery off (the backup keeps working).

### One-time Google Cloud setup (needed for sign-in to work)

1. console.cloud.google.com -> create a project -> **APIs & Services ->
   Library -> Google Drive API -> Enable**.
2. **OAuth consent screen:** External, add your e-mail as a test user, add the
   scope `.../auth/drive.appdata`. Click **Publish app** (no review needed for
   this scope) so sign-in does not expire every 7 days.
3. **Credentials -> Create credentials -> OAuth client ID -> Android**:
   package name `com.securevault.secure_vault`, SHA-1 = the certificate of the
   **stable keystore** below.

### Signing key
**Nothing to do:** this project already contains a permanent signing key
(`android_overlay/app/vault-release.p12`), so every build has the same
SHA-1: `38:02:7C:50:6D:41:D5:E3:E3:75:65:4E:C5:2A:DA:5F:B3:61:07:F7`.
Keep the GitHub repository **private** (the key and its password are in it).
The options below are only for people who want the key kept out of the repo.

### Optional: let GitHub create a different signing key for you

1. GitHub repo -> **Actions** -> **Create signing key (run once)** -> **Run workflow**.
2. Open that run's **Summary** page. It lists the 4 secrets (`KEY_ALIAS`,
   `KEYSTORE_PASSWORD`, `KEY_PASSWORD`, `KEYSTORE_BASE64`) and the **SHA-1**.
3. Add the 4 secrets (Settings -> Secrets and variables -> Actions), put the
   SHA-1 into your Android OAuth client in Google Cloud, then **delete that run**.
4. Push again so the app is built with the permanent key.

### Stable signing key by hand (same result)

```sh
keytool -genkey -v -keystore vault.jks -alias vault -keyalg RSA -keysize 2048 -validity 10000
keytool -list -v -keystore vault.jks -alias vault        # copy the SHA1 into Google Cloud
base64 -w0 vault.jks                                      # (macOS: base64 -i vault.jks)
```

GitHub repo -> Settings -> Secrets and variables -> Actions -> add
`KEYSTORE_BASE64` (the base64 text), `KEYSTORE_PASSWORD`, `KEY_ALIAS` (`vault`),
`KEY_PASSWORD`. **Back up vault.jks somewhere safe and never commit it**: if you
lose it you cannot update the installed app. Without these secrets the workflow
still builds, but with the debug key and Google sign-in will fail.

## 10. APK size (target: 20 MB or less)

Install the **arm64** APK (`app-arm64-v8a-release.apk`). What keeps it small:

* **OCR is not bundled.** "Read from picture" uses ML Kit's *unbundled* text
  recognition: the model is a Google Play services module (downloaded by
  Play services after install), so it adds almost nothing to the APK. The
  bundled plugin version added roughly 10 MB.
* The document scanner is also a Play services module (about 0.5 MB).
* R8 code shrinking, resource shrinking, obfuscation, icon tree-shaking,
  compressed native libraries, no image/font assets.
* One APK per CPU type (no universal APK).

The workflow prints every APK's size, warns above 20 MB and lists the biggest
files inside the APK (Actions -> run -> Summary, or the "Size, permissions and
checksums" step). If a build had to use the *fallback without shrinking* (see
section 11) it will be larger.

## 11. If the GitHub build fails

The workflow already protects the build: lint cannot abort it, Gradle memory is
limited for GitHub's runners, R8 ignores missing optional classes, and if the
shrinking build still fails it **retries without shrinking** so you get an APK.
To see why something failed, open the run -> step **"Error summary"** (only the
error lines) or download the **build-logs** artifact. The lines to look for are
`What went wrong`, `e: ` (Kotlin), `Error:` (Dart) and `Missing class`.
Also expand the **Analyze** step: it lists Dart errors even though it does not
stop the build.

### Where the APK is
The workflow publishes the APKs as a **GitHub Release** (repository -> *Releases*,
tag `build-<number>`), not as an Actions artifact, so the free artifact storage
quota ("Artifact storage quota has been hit") cannot block it. Only the 3 newest
builds are kept. If the quota message still appears for the optional log
artifact, it is harmless; clear space under Actions -> the run -> delete artifacts.
When a build fails, copy the block that starts with
`WHY THE BUILD FAILED` (end of the failing step, also on the run's Summary page).

## 12. Troubleshooting inside the app

*Settings -> About -> **Troubleshooting*** runs every check that Google backup,
PIN reset, document scanning and expiry-date reading depend on: Google Play
services, the scanner module, the text-reading module, the Google account, real
access to the Drive folder, and this build's package name + SHA-1 (with copy
buttons). "Copy report" puts all of it in one text you can send. Typical results:

* **Sign-in error 10:** the SHA-1 is not registered in Google Cloud (or the app is
  signed with a temporary key: do the signing-key steps in section 9).
* **Sign-in error 12500:** finish the OAuth consent screen and add your account
  as a test user.
* **"Drive API is not turned on":** enable *Google Drive API* in Google Cloud.
* **Scanner or text reading FAILED:** the phone has no Google Play services, or
  the module is still downloading (keep internet on, wait a minute).

### Scanner / text reading show "NullPointerException" in Troubleshooting
That was R8 (code shrinking) renaming internals of the ML Kit and Play services
libraries. `android_overlay/app/proguard-rules.pro` now keeps them untouched. To
test whether shrinking is to blame, run the workflow by hand
(Actions -> Build APK -> Run workflow) and untick **Code shrinking**: that build
is bigger but never touches those classes.

### Two APKs per build
Every build produces **SecureVault-arm64.apk** (small, code shrinking on) and
**SecureVault-arm64-noshrink.apk** (bigger, shrinking off). If scanner, text
reading or Google sign-in fail in the small one but work in the noshrink one,
code shrinking is the cause. The Troubleshooting report starts with the app
version and build number so you can tell which build is installed.

## 13. Google setup checklist (about 5 minutes, only you can do it)

Package name: `com.securevault.secure_vault`
SHA-1: `38:02:7C:50:6D:41:D5:E3:E3:75:65:4E:C5:2A:DA:5F:B3:61:07:F7`

1. https://console.cloud.google.com -> project selector -> **New project** (any name).
2. **APIs & Services -> Library** -> search *Google Drive API* -> **Enable**.
3. **APIs & Services -> OAuth consent screen** (Google Auth platform): User type
   **External**, app name `Secure Vault`, your e-mail as support and developer
   e-mail. **Data access / Scopes:** add `.../auth/drive.appdata`. **Audience /
   Test users:** add your Google account. Press **Publish app** (no review is
   needed for this scope).
4. **Credentials -> Create credentials -> OAuth client ID -> Android**: package
   name and SHA-1 from above. (No JSON file is needed.)
5. Install the new build. *Settings -> About -> Troubleshooting* must show
   **Signing key: OK**. Then *Settings -> Google account -> Connect*.

A new phone or an app update signed with the same key keeps working. Because
every build now uses the same key, a new build installs **over** the old one
without uninstalling (the very first switch from a build with a different key
needs one uninstall).

## 14. Scanning

*Images -> Add / Scan -> Scan document*: first choose **Enhance scan** (off by
default = original colours, crop and rotate only; the choice is remembered and
can also be changed in Settings -> Scanning). After scanning, the **Review scan**
screen lets you remove pages, name the document, pick the folder (or put the
pages in a new folder), accept the expiry date read from the scan, and save a
PDF copy. Nothing is stored until you press Save.
