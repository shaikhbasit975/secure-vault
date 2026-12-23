import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/cloud_controller.dart';
import '../../widgets/common.dart';
import '../settings/backup_flow.dart';
import '../settings/diagnostics_screen.dart';

class CloudSettingsScreen extends StatelessWidget {
  const CloudSettingsScreen({super.key});

  Future<void> _connect(BuildContext context) async {
    final error = await context.read<CloudController>().connect();
    if (error != null && context.mounted) showSnack(context, error);
  }

  Future<void> _setUp(BuildContext context) async {
    final cloud = context.read<CloudController>();
    final passphrase = await showDialog<String>(
      context: context,
      builder: (_) => const PasswordPromptDialog(
        title: 'Create backup passphrase',
        message: 'This passphrase protects your cloud backup. It is never stored '
            'anywhere. You need it to restore on a new phone. If you forget it, '
            'the cloud backup cannot be opened by anyone.',
        actionLabel: 'Continue',
        confirm: true,
      ),
    );
    if (passphrase == null || !context.mounted) return;
    final error = await runWithProgress(
      context,
      'Setting up and backing up\u2026',
      () => cloud.enableProtection(passphrase),
    );
    if (!context.mounted) return;
    showSnack(context, error ?? 'Google backup and PIN recovery are on.');
  }

  Future<void> _backupNow(BuildContext context) async {
    final cloud = context.read<CloudController>();
    final error = await runWithProgress(context, 'Backing up\u2026', cloud.backupNow);
    if (!context.mounted) return;
    showSnack(context, error ?? 'Backup complete.');
  }

  Future<void> _toggleRecovery(BuildContext context, bool value) async {
    final cloud = context.read<CloudController>();
    final error = value ? await cloud.enableRecovery() : await cloud.disableRecovery();
    if (error != null && context.mounted) showSnack(context, error);
  }

  Future<void> _disconnect(BuildContext context) async {
    final cloud = context.read<CloudController>();
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Disconnect Google account?', style: AppText.h2),
        content: const Text(
          'PIN recovery will stop working. You can keep the encrypted backup in '
          'your Google account, or delete it.',
          style: AppText.body,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'keep'),
            child: const Text('Keep backup'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'delete'),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Delete backup'),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    final warning = await runWithProgress(
      context,
      'Disconnecting\u2026',
      () => cloud.disconnect(deleteCloudData: choice == 'delete'),
    );
    if (context.mounted && warning != null) showSnack(context, warning);
  }

  @override
  Widget build(BuildContext context) {
    final cloud = context.watch<CloudController>();
    final s = cloud.settings;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.navy,
        title: const Text('Google backup & recovery', style: AppText.title),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.cloud_done_outlined, color: AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.connected ? 'Connected' : 'Not connected',
                              style: AppText.title,
                            ),
                            Text(
                              s.email ?? 'Optional. The app works fully offline without it.',
                              style: AppText.caption,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Only encrypted data is uploaded, to a hidden folder that only this '
                    'app can open. Google cannot read your notes, passwords or pictures.',
                    style: AppText.caption,
                  ),
                  const SizedBox(height: 14),
                  if (!s.connected)
                    PrimaryButton(
                      label: 'Connect Google account',
                      icon: Icons.login_rounded,
                      busy: cloud.busy,
                      onPressed: () => _connect(context),
                    )
                  else if (!s.protectionReady)
                    PrimaryButton(
                      label: 'Set up backup & PIN recovery',
                      icon: Icons.shield_outlined,
                      onPressed: () => _setUp(context),
                    ),
                ],
              ),
            ),
            if (s.connected && s.protectionReady) ...[
              const SizedBox(height: 16),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      title: const Text('Reset PIN with Google', style: AppText.title),
                      subtitle: const Text(
                        'If you forget your PIN, sign in to this Google account to '
                        'choose a new one. No data is lost.',
                        style: AppText.caption,
                      ),
                      value: s.recoveryEnabled,
                      onChanged: cloud.busy ? null : (v) => _toggleRecovery(context, v),
                    ),
                    const Divider(height: 1, color: AppColors.border),
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      title: const Text('Automatic backup', style: AppText.title),
                      subtitle: const Text(
                        'Back up shortly after you change something.',
                        style: AppText.caption,
                      ),
                      value: s.autoBackup,
                      onChanged: cloud.busy ? null : cloud.setAutoBackup,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.lastBackup == null
                          ? 'No backup yet'
                          : 'Last backup: ${formatDate(s.lastBackup!)}',
                      style: AppText.title,
                    ),
                    if (cloud.lastError != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        cloud.lastError!,
                        style: const TextStyle(color: AppColors.danger, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: 'Back up now',
                      icon: Icons.cloud_upload_outlined,
                      busy: cloud.busy,
                      onPressed: () => _backupNow(context),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'New phone? Install the app and choose "Restore from Google account" '
                      'on the first screen. You will need your backup passphrase.',
                      style: AppText.caption,
                    ),
                  ],
                ),
              ),
            ],
            if (s.connected) ...[
              const SizedBox(height: 16),
              SecondaryButton(
                label: 'Disconnect Google account',
                onPressed: cloud.busy ? null : () => _disconnect(context),
              ),
            ],
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const DiagnosticsScreen()),
              ),
              icon: const Icon(Icons.build_circle_outlined, size: 18),
              label: const Text('Problems? Open Troubleshooting'),
            ),
          ],
        ),
      ),
    );
  }
}
