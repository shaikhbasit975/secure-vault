import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_info.dart';
import '../../models/app_settings.dart';
import '../../providers/auth_controller.dart';
import '../../providers/credentials_controller.dart';
import '../../providers/notes_controller.dart';
import '../../providers/settings_controller.dart';
import '../../services/data_wiper.dart';
import '../../widgets/common.dart';
import '../../providers/cloud_controller.dart';
import '../cloud/cloud_settings_screen.dart';
import 'backup_flow.dart';
import 'change_pin_screen.dart';
import 'diagnostics_screen.dart';
import 'info_pages.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static String _lockLabel(int seconds) {
    switch (seconds) {
      case 0:
        return 'Immediately';
      case 30:
        return 'After 30 seconds';
      case 60:
        return 'After 1 minute';
      case 300:
        return 'After 5 minutes';
      default:
        return 'After ${seconds ~/ 60} minutes';
    }
  }

  static String _clipLabel(int seconds) =>
      seconds >= 60 ? '${seconds ~/ 60} min' : '$seconds sec';

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _toggleBiometric(BuildContext context, bool enable) async {
    final auth = context.read<AuthController>();
    if (enable) {
      final ok = await auth.enableBiometric();
      if (!ok && context.mounted) {
        showSnack(context, 'Biometric unlock could not be enabled on this device.');
      }
    } else {
      await auth.disableBiometric();
    }
  }

  Future<void> _pickAutoLock(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final picked = await pickChoice<int>(
      context,
      title: 'Auto-lock',
      current: settings.autoLockSeconds,
      choices: [
        for (final s in AppSettings.autoLockOptions) Choice(s, _lockLabel(s)),
      ],
    );
    if (picked != null) await settings.setAutoLockSeconds(picked);
  }

  Future<void> _pickClipboard(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final picked = await pickChoice<int>(
      context,
      title: 'Clear clipboard after',
      current: settings.clipboardClearSeconds,
      choices: [
        for (final s in AppSettings.clipboardOptions) Choice(s, _clipLabel(s)),
      ],
    );
    if (picked != null) await settings.setClipboardClearSeconds(picked);
  }

  Future<void> _deleteAll(BuildContext context) async {
    final auth = context.read<AuthController>();
    final wiper = context.read<DataWiper>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _TypeToConfirmDialog(),
    );
    if (confirmed == true) await auth.wipeVault(wiper.deleteAll);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final auth = context.watch<AuthController>();
    final notes = context.watch<NotesController>();
    final credentials = context.watch<CredentialsController>();
    final cloud = context.watch<CloudController>();

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            const Text('Settings', style: AppText.h1),
            const SizedBox(height: 20),
            const Text('SECURITY', style: AppText.label),
            const SizedBox(height: 8),
            _Group(children: [
              _Tile(
                icon: Icons.pin_outlined,
                title: 'Change master PIN',
                subtitle: 'Update your 6-digit PIN',
                onTap: () => _push(context, const ChangePinScreen()),
              ),
              _Tile(
                icon: Icons.fingerprint_rounded,
                title: 'Biometric unlock',
                subtitle: auth.biometricAvailable
                    ? 'Fingerprint or face unlock'
                    : 'Not available on this device',
                trailing: Switch(
                  value: settings.biometricEnabled,
                  onChanged: auth.biometricAvailable
                      ? (v) => _toggleBiometric(context, v)
                      : null,
                ),
              ),
              _Tile(
                icon: Icons.timer_outlined,
                title: 'Auto-lock',
                subtitle: _lockLabel(settings.autoLockSeconds),
                onTap: () => _pickAutoLock(context),
              ),
              _Tile(
                icon: Icons.content_paste_off_outlined,
                title: 'Clipboard auto-clear',
                subtitle: _clipLabel(settings.clipboardClearSeconds),
                onTap: () => _pickClipboard(context),
              ),
            ]),
            const SizedBox(height: 24),
            const Text('SCANNING', style: AppText.label),
            const SizedBox(height: 8),
            _Group(children: [
              _Tile(
                icon: Icons.auto_fix_high_rounded,
                title: 'Enhance scans',
                subtitle: settings.scanEnhance
                    ? 'On: filters and stain removal'
                    : 'Off: keeps the original colours',
                trailing: Switch(
                  value: settings.scanEnhance,
                  onChanged: settings.setScanEnhance,
                ),
              ),
            ]),
            const SizedBox(height: 24),
            const Text('GOOGLE ACCOUNT', style: AppText.label),
            const SizedBox(height: 8),
            _Group(children: [
              _Tile(
                icon: Icons.cloud_sync_outlined,
                title: 'Backup & PIN recovery',
                subtitle: cloud.connected
                    ? '${cloud.email} \u00b7 ${cloud.settings.protectionReady ? 'active' : 'set up needed'}'
                    : 'Not connected (optional)',
                onTap: () => _push(context, const CloudSettingsScreen()),
              ),
            ]),
            const SizedBox(height: 24),
            const Text('DATA', style: AppText.label),
            const SizedBox(height: 8),
            _Group(children: [
              _Tile(
                icon: Icons.upload_file_rounded,
                title: 'Export encrypted backup',
                subtitle: '${notes.total} notes, ${credentials.total} passwords (no images)',
                onTap: () => exportBackupFlow(context),
              ),
              _Tile(
                icon: Icons.download_rounded,
                title: 'Import encrypted backup',
                subtitle: 'Restore from a backup file',
                onTap: () => importBackupFlow(context),
              ),
              _Tile(
                icon: Icons.delete_forever_outlined,
                title: 'Delete all vault data',
                subtitle: 'Permanently erase everything',
                destructive: true,
                onTap: () => _deleteAll(context),
              ),
            ]),
            const SizedBox(height: 24),
            const Text('ABOUT', style: AppText.label),
            const SizedBox(height: 8),
            _Group(children: [
              _Tile(
                icon: Icons.shield_outlined,
                title: 'Security information',
                subtitle: 'How your data is protected',
                onTap: () => _push(context, InfoPage.security),
              ),
              _Tile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy policy',
                subtitle: 'What the app does with your data',
                onTap: () => _push(context, InfoPage.privacy),
              ),
              _Tile(
                icon: Icons.build_circle_outlined,
                title: 'Troubleshooting',
                subtitle: 'Check Google backup, scanner and text reading',
                onTap: () => _push(context, const DiagnosticsScreen()),
              ),
              const _Tile(
                icon: Icons.info_outline_rounded,
                title: 'App version',
                subtitle: '${AppInfo.version} (${AppInfo.build})',
              ),
            ]),
            const SizedBox(height: 24),
            SecondaryButton(
              label: 'Lock vault now',
              onPressed: context.read<AuthController>().lock,
            ),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              const Divider(height: 1, indent: 68, color: AppColors.border),
          ],
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.danger : AppColors.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: destructive ? AppColors.dangerSoft : AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.title.copyWith(
                      fontSize: 15,
                      color: destructive ? AppColors.danger : AppColors.navy,
                    ),
                  ),
                  if (subtitle != null)
                    Text(subtitle!, style: AppText.caption),
                ],
              ),
            ),
            trailing ??
                (onTap != null
                    ? const Icon(Icons.chevron_right_rounded, color: AppColors.muted)
                    : const SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}

class _TypeToConfirmDialog extends StatefulWidget {
  const _TypeToConfirmDialog();

  @override
  State<_TypeToConfirmDialog> createState() => _TypeToConfirmDialogState();
}

class _TypeToConfirmDialogState extends State<_TypeToConfirmDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller.text.trim() == 'DELETE';
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Delete all vault data?', style: AppText.h2),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'All notes, passwords, your PIN and settings will be permanently '
            'erased from this device. This cannot be undone.',
            style: AppText.body,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: appInput(label: 'Type DELETE to confirm'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: ready ? () => Navigator.pop(context, true) : null,
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: const Text('Delete everything'),
        ),
      ],
    );
  }
}
