import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class InfoSection {
  const InfoSection(this.heading, this.body);
  final String heading;
  final String body;
}

class InfoPage extends StatelessWidget {
  const InfoPage({super.key, required this.title, required this.sections});

  final String title;
  final List<InfoSection> sections;

  static const security = InfoPage(
    title: 'Security information',
    sections: [
      InfoSection(
        'Encryption',
        'Every note and saved password is encrypted with AES-256-GCM before it '
            'is written to the database. Each record uses a fresh random nonce '
            'and is bound to its own id, so tampered or swapped data is rejected.',
      ),
      InfoSection(
        'Your PIN',
        'Your PIN is never stored. It is stretched with PBKDF2-HMAC-SHA256 '
            '(300,000 iterations, random salt) into a key that protects the '
            'random vault key. Entering the PIN correctly is the only way to '
            'unlock that key.',
      ),
      InfoSection(
        'Device protection',
        'The protected vault key and your settings are kept in Android '
            'Keystore-backed encrypted storage. Screenshots and screen '
            'recording of the app are blocked, and the app is hidden in the '
            'recent-apps preview.',
      ),
      InfoSection(
        'Brute-force protection',
        'After 5 wrong PIN attempts the vault locks temporarily. The wait '
            'grows with every further wrong attempt.',
      ),
      InfoSection(
        'Auto-lock and clipboard',
        'The vault locks when the app goes to the background (after the delay '
            'you choose) and the decrypted data is dropped from memory. '
            'Copied passwords are cleared from the clipboard automatically.',
      ),
      InfoSection(
        'Biometric unlock',
        'If enabled, a successful fingerprint or face check releases the same '
            'Keystore-protected vault key. Your PIN always remains available.',
      ),
      InfoSection(
        'Backups',
        'Encrypted backups are protected by a separate backup password you '
            'choose. If you lose that password or your PIN, the data cannot be '
            'recovered by anyone.',
      ),
    ],
  );

  static const privacy = InfoPage(
    title: 'Privacy policy',
    sections: [
      InfoSection(
        'Your data stays on your device',
        'Secure Vault works fully offline. It has no accounts, no servers and '
            'no cloud sync. Your notes and passwords are stored only on this '
            'device, in encrypted form.',
      ),
      InfoSection(
        'What we collect',
        'Nothing. The app contains no analytics, no advertising and no '
            'tracking, and it does not request internet access.',
      ),
      InfoSection(
        'Permissions',
        'The app only uses the system biometric prompt (optional). Backup '
            'files are saved and opened through the system file picker that '
            'you control.',
      ),
      InfoSection(
        'Your control',
        'You can export an encrypted backup, import it again, or erase all '
            'vault data at any time from Settings. Uninstalling the app also '
            'removes its data.',
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.navy,
        title: Text(title, style: AppText.title),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            for (final section in sections) ...[
              Text(section.heading, style: AppText.title),
              const SizedBox(height: 6),
              Text(section.body, style: AppText.body.copyWith(color: AppColors.muted)),
              const SizedBox(height: 20),
            ],
          ],
        ),
      ),
    );
  }
}
