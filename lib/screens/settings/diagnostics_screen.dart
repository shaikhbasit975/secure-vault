import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_info.dart';
import '../../core/utils/formatters.dart';
import '../../providers/cloud_controller.dart';
import '../../services/file_channel_service.dart';
import '../../widgets/common.dart';

/// Checks everything that Google backup, PIN reset, document scanning and
/// text reading depend on, and shows (and copies) a plain report.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  Map<String, String>? _native;
  SigningInfo? _signing;
  String? _drive;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run();
    });
  }

  Future<void> _run() async {
    final files = context.read<FileChannelService>();
    final cloud = context.read<CloudController>();
    setState(() => _running = true);
    final native = await files.diagnose();
    final signing = await files.signingInfo();
    final drive = cloud.connected ? await cloud.testDriveAccess() : null;
    if (!mounted) return;
    setState(() {
      _native = native;
      _signing = signing;
      _drive = drive;
      _running = false;
    });
  }

  String _report() {
    final cloud = context.read<CloudController>();
    final s = cloud.settings;
    final n = _native ?? const <String, String>{};
    return [
      'Secure Vault ${AppInfo.version} (${AppInfo.build})',
      'Device: ${n['device'] ?? '?'}',
      'Google Play services: ${n['playServices'] ?? '?'}',
      'Document scanner: ${n['scanner'] ?? '?'}',
      'Text reading (OCR): ${n['ocr'] ?? '?'}',
      'Package: ${_signing?.packageName ?? '?'}',
      'SHA-1: ${_signing?.sha1 ?? '?'} (${_signing?.sha1 == AppInfo.bundledKeySha1 ? 'permanent key' : 'other key'})',
      'Google account: ${s.email ?? 'not connected'}',
      'Backup set up: ${s.protectionReady}, PIN reset on: ${s.recoveryEnabled}, '
          'last backup: ${s.lastBackup == null ? 'never' : formatDate(s.lastBackup!)}',
      'Last cloud error: ${cloud.lastError ?? 'none'}',
      'Drive access: ${_drive ?? 'not tested'}',
      if (n['error'] != null) 'Check error: ${n['error']}',
    ].join('\n');
  }

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showSnack(context, '$what copied.');
  }

  @override
  Widget build(BuildContext context) {
    final cloud = context.watch<CloudController>();
    final s = cloud.settings;
    final n = _native;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.navy,
        title: const Text('Troubleshooting', style: AppText.title),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(
              'Checks what Google backup, PIN reset, document scanning and text '
              'reading need. If something fails, tap "Copy report" and send it.',
              style: AppText.caption.copyWith(fontSize: 13.5),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: 'Run checks',
                    icon: Icons.fact_check_outlined,
                    busy: _running,
                    onPressed: _run,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SecondaryButton(
                    label: 'Copy report',
                    onPressed: n == null ? null : () => _copy(_report(), 'Report'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _CheckCard(
              title: 'Google Play services',
              value: n?['playServices'],
              hint: 'Document scanning, text reading and Google sign-in all need '
                  'Google Play services (not available on some phones, e.g. '
                  'Huawei, or emulators without Google).',
            ),
            _CheckCard(
              title: 'Document scanner',
              value: n?['scanner'],
              hint: 'The scanner module is downloaded by Google Play services the '
                  'first time. Turn on internet, wait a minute and run the checks again.',
            ),
            _CheckCard(
              title: 'Text reading (expiry dates)',
              value: n?['ocr'],
              hint: 'The text-reading module downloads after install. If it says '
                  'FAILED, keep internet on, wait a few minutes and run again.',
            ),
            _CheckCard(
              title: 'Signing key',
              value: _signing == null || _signing!.sha1.isEmpty
                  ? null
                  : (_signing!.sha1 == AppInfo.bundledKeySha1
                      ? 'OK: permanent key (the SHA-1 to register in Google Cloud)'
                      : 'FAILED: this build is signed with a different key '
                          '(${_signing!.sha1}). Google sign-in only works if exactly '
                          'this SHA-1 is registered.'),
              hint: 'Builds made by this project use the permanent key. A different '
                  'SHA-1 means a temporary or older key.',
            ),
            _CheckCard(
              title: 'Google account',
              value: s.connected
                  ? 'OK: ${s.email}\n'
                      'Backup: ${s.protectionReady ? 'set up' : 'not set up'} · '
                      'PIN reset: ${s.recoveryEnabled ? 'on' : 'off'}'
                  : 'Not connected',
              neutralWhenNotOk: true,
            ),
            _CheckCard(
              title: 'Google Drive access',
              value: _drive ?? (s.connected ? 'Running\u2026' : 'Connect a Google account first'),
              neutralWhenNotOk: !s.connected,
              hint: 'If this says the Drive API is not enabled, or sign-in error 10 '
                  '/ 12500, follow the Google Cloud steps below.',
            ),
            if (cloud.lastError != null)
              _CheckCard(title: 'Last Google error', value: 'FAILED: ${cloud.lastError}'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('This app\'s signing key', style: AppText.title),
                  const SizedBox(height: 4),
                  const Text(
                    'Google sign-in only works if this exact package name and SHA-1 '
                    'are registered in Google Cloud.',
                    style: AppText.caption,
                  ),
                  const SizedBox(height: 10),
                  _CopyRow(
                    label: 'Package name',
                    value: _signing?.packageName ?? '\u2026',
                    onCopy: () => _copy(_signing?.packageName ?? '', 'Package name'),
                  ),
                  _CopyRow(
                    label: 'SHA-1',
                    value: (_signing?.sha1.isEmpty ?? true) ? '\u2026' : _signing!.sha1,
                    onCopy: () => _copy(_signing?.sha1 ?? '', 'SHA-1'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'If the SHA-1 is different after every new build, the app is '
                    'signed with a temporary key. Create the permanent signing key '
                    '(README, section 9) so it stays the same.',
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                title: const Text('Google Cloud setup steps', style: AppText.title),
                childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    '1. console.cloud.google.com: create a project.\n'
                    '2. APIs & Services > Library: enable "Google Drive API".\n'
                    '3. OAuth consent screen: External, fill app name and support '
                    'e-mail, add the Drive scope ".../auth/drive.appdata", add your '
                    'Google account under Test users, then press Publish app.\n'
                    '4. Credentials > Create credentials > OAuth client ID > Android: '
                    'enter the package name and SHA-1 shown above.\n'
                    '5. In the app: Settings > Google account > Connect.',
                    style: AppText.body,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckCard extends StatelessWidget {
  const _CheckCard({
    required this.title,
    required this.value,
    this.hint,
    this.neutralWhenNotOk = false,
  });

  final String title;
  final String? value;
  final String? hint;
  final bool neutralWhenNotOk;

  @override
  Widget build(BuildContext context) {
    final text = value;
    final ok = text != null && text.startsWith('OK');
    final failed = text != null && (text.startsWith('FAILED') || text.startsWith('PROBLEM'));
    final color = ok
        ? AppColors.success
        : failed
            ? AppColors.danger
            : AppColors.muted;
    final icon = ok
        ? Icons.check_circle_rounded
        : failed
            ? Icons.error_rounded
            : (neutralWhenNotOk ? Icons.info_outline_rounded : Icons.hourglass_empty_rounded);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.title),
                  const SizedBox(height: 2),
                  SelectableText(
                    text ?? 'Checking\u2026',
                    style: TextStyle(fontSize: 13.5, color: color, height: 1.35),
                  ),
                  if (failed && hint != null) ...[
                    const SizedBox(height: 6),
                    Text(hint!, style: AppText.caption),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({required this.label, required this.value, required this.onCopy});

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.label),
                SelectableText(
                  value,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: AppColors.navy),
                ),
              ],
            ),
          ),
          IconButton(tooltip: 'Copy $label', onPressed: onCopy, icon: const Icon(Icons.copy_rounded, size: 20)),
        ],
      ),
    );
  }
}
