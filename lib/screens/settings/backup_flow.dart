import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../providers/credentials_controller.dart';
import '../../providers/notes_controller.dart';
import '../../services/backup_service.dart';
import '../../services/file_channel_service.dart';
import '../../widgets/common.dart';

/// Asks for a backup password (twice when [confirm] is true).
class PasswordPromptDialog extends StatefulWidget {
  const PasswordPromptDialog({
    super.key,
    required this.title,
    required this.message,
    required this.actionLabel,
    this.confirm = false,
  });

  final String title;
  final String message;
  final String actionLabel;
  final bool confirm;

  @override
  State<PasswordPromptDialog> createState() => _PasswordPromptDialogState();
}

class _PasswordPromptDialogState extends State<PasswordPromptDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.pop(context, _password.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(widget.title, style: AppText.h2),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.message, style: AppText.caption.copyWith(fontSize: 13.5)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                autocorrect: false,
                enableSuggestions: false,
                decoration: appInput(
                  label: 'Backup password',
                  suffix: IconButton(
                    icon: Icon(
                      _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: widget.confirm
                    ? Validators.backupPassword
                    : (v) => Validators.requiredText(v, message: 'Enter the password'),
              ),
              if (widget.confirm) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirm,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: appInput(label: 'Confirm password'),
                  validator: (v) =>
                      v == _password.text ? null : 'Passwords do not match',
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: Text(widget.actionLabel)),
      ],
    );
  }
}

Future<void> exportBackupFlow(BuildContext context) async {
  final notes = context.read<NotesController>();
  final credentials = context.read<CredentialsController>();
  final backup = context.read<BackupService>();
  final files = context.read<FileChannelService>();

  final password = await showDialog<String>(
    context: context,
    builder: (_) => const PasswordPromptDialog(
      title: 'Protect your backup',
      message: 'This file contains notes and passwords only. Pictures are backed '
          'up with Google backup. Choose a password for the file: you need it to '
          'restore, and if you forget it the backup cannot be opened.',
      actionLabel: 'Export',
      confirm: true,
    ),
  );
  if (password == null || !context.mounted) return;

  try {
    final content = await runWithProgress(
      context,
      'Encrypting backup\u2026',
      () => backup.export(
        password: password,
        notes: notes.all,
        credentials: credentials.all,
      ),
    );
    final saved = await files.saveText(
      suggestedName: 'secure-vault-${backupStamp(DateTime.now())}.svault',
      text: content,
    );
    if (context.mounted) {
      showSnack(context, saved ? 'Encrypted backup saved.' : 'Export cancelled.');
    }
  } catch (_) {
    if (context.mounted) showSnack(context, 'Could not create the backup.');
  }
}

enum _ImportChoice { merge, replace }

Future<void> importBackupFlow(BuildContext context) async {
  final notes = context.read<NotesController>();
  final credentials = context.read<CredentialsController>();
  final backup = context.read<BackupService>();
  final files = context.read<FileChannelService>();

  String? content;
  try {
    content = await files.openText();
  } catch (_) {
    if (context.mounted) showSnack(context, 'Could not open the selected file.');
    return;
  }
  if (content == null || !context.mounted) return;
  final fileContent = content;

  final password = await showDialog<String>(
    context: context,
    builder: (_) => const PasswordPromptDialog(
      title: 'Backup password',
      message: 'Enter the password you chose when this backup was exported.',
      actionLabel: 'Open',
    ),
  );
  if (password == null || !context.mounted) return;

  final BackupPayload payload;
  try {
    payload = await runWithProgress(
      context,
      'Verifying backup\u2026',
      () => backup.import(password: password, fileContent: fileContent),
    );
  } on BackupException catch (e) {
    if (context.mounted) showSnack(context, e.message);
    return;
  } catch (_) {
    if (context.mounted) showSnack(context, 'Could not read the backup.');
    return;
  }
  if (!context.mounted) return;

  final choice = await showDialog<_ImportChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Backup verified', style: AppText.h2),
      content: Text(
        'This backup contains ${payload.notes.length} note(s) and '
        '${payload.credentials.length} password(s).\n\n'
        'Merge keeps everything you have now and adds items that are not '
        'already here. Replace deletes your current data first.',
        style: AppText.body,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, _ImportChoice.replace),
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: const Text('Replace'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, _ImportChoice.merge),
          child: const Text('Merge'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;

  final replace = choice == _ImportChoice.replace;
  if (replace) {
    final sure = await showConfirmDialog(
      context,
      title: 'Replace all data?',
      message: 'Your current notes and passwords will be permanently deleted '
          'and replaced by the backup.',
      confirmLabel: 'Replace',
      destructive: true,
    );
    if (!sure || !context.mounted) return;
  }

  try {
    await runWithProgress(context, 'Importing\u2026', () async {
      await notes.importAll(payload.notes, replace: replace);
      await credentials.importAll(payload.credentials, replace: replace);
    });
    if (context.mounted) showSnack(context, 'Backup imported.');
  } catch (_) {
    if (context.mounted) showSnack(context, 'Import failed. Your data was not changed.');
  }
}
