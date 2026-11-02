import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/validators.dart';
import '../../models/credential.dart';
import '../../providers/credentials_controller.dart';
import '../../providers/settings_controller.dart';
import '../../services/clipboard_service.dart';
import '../../widgets/common.dart';
import 'password_generator_sheet.dart';

class CredentialEditorScreen extends StatefulWidget {
  const CredentialEditorScreen({super.key, this.credential});

  /// Null when adding a new credential.
  final Credential? credential;

  @override
  State<CredentialEditorScreen> createState() => _CredentialEditorScreenState();
}

class _CredentialEditorScreenState extends State<CredentialEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _url;
  late final TextEditingController _description;
  bool _obscure = true;
  bool _dirty = false;
  bool _saving = false;

  bool get _isNew => widget.credential == null;

  @override
  void initState() {
    super.initState();
    final c = widget.credential;
    _name = TextEditingController(text: c?.name ?? '');
    _username = TextEditingController(text: c?.username ?? '');
    _password = TextEditingController(text: c?.password ?? '');
    _url = TextEditingController(text: c?.url ?? '');
    _description = TextEditingController(text: c?.description ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _url.dispose();
    _description.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final controller = context.read<CredentialsController>();
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.credential;
    final item = existing == null
        ? Credential(
            id: newId(),
            name: _name.text.trim(),
            username: _username.text.trim(),
            password: _password.text,
            url: _url.text.trim(),
            description: _description.text.trim(),
            createdAt: now,
            updatedAt: now,
          )
        : existing.copyWith(
            name: _name.text.trim(),
            username: _username.text.trim(),
            password: _password.text,
            url: _url.text.trim(),
            description: _description.text.trim(),
            updatedAt: now,
          );
    try {
      await controller.save(item);
      if (mounted) navigator.pop();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, 'Could not save. Please try again.');
      }
    }
  }

  Future<void> _delete() async {
    final existing = widget.credential;
    if (existing == null) return;
    final controller = context.read<CredentialsController>();
    final navigator = Navigator.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete credential?',
      message: 'This saved login will be permanently deleted.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    await controller.delete(existing.id);
    if (mounted) navigator.pop();
  }

  Future<void> _copy(String text, String what) async {
    if (text.isEmpty) return;
    final seconds = context.read<SettingsController>().clipboardClearSeconds;
    await context.read<ClipboardService>().copy(text, clearAfterSeconds: seconds);
    if (mounted) showSnack(context, '$what copied. Clipboard clears in $seconds seconds.');
  }

  Future<void> _generate() async {
    final generated = await showPasswordGenerator(context, pick: true);
    if (generated == null || !mounted) return;
    setState(() {
      _password.text = generated;
      _obscure = false;
    });
    _markDirty();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final discard = await showConfirmDialog(
          context,
          title: 'Discard changes?',
          message: 'Your unsaved changes will be lost.',
          confirmLabel: 'Discard',
          destructive: true,
        );
        if (discard) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: AppColors.navy,
          title: Text(_isNew ? 'New password' : 'Edit password', style: AppText.title),
          actions: [
            if (!_isNew)
              IconButton(
                tooltip: 'Delete',
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
              ),
          ],
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            onChanged: _markDirty,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: appInput(label: 'Website / App name', icon: Icons.apps_rounded),
                  validator: (v) =>
                      Validators.requiredText(v, message: 'Please enter a name') ??
                      Validators.maxLength(v, 80),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _username,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  decoration: appInput(
                    label: 'Username / Email',
                    icon: Icons.person_outline_rounded,
                    suffix: IconButton(
                      tooltip: 'Copy username',
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () => _copy(_username.text, 'Username'),
                    ),
                  ),
                  validator: (v) => Validators.maxLength(v, 200),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.next,
                  decoration: appInput(
                    label: 'Password',
                    icon: Icons.lock_outline_rounded,
                    suffix: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: _obscure ? 'Show password' : 'Hide password',
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 20,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                        IconButton(
                          tooltip: 'Copy password',
                          icon: const Icon(Icons.copy_rounded, size: 20),
                          onPressed: () => _copy(_password.text, 'Password'),
                        ),
                      ],
                    ),
                  ),
                  validator: (v) =>
                      Validators.requiredText(v, message: 'Please enter a password') ??
                      Validators.maxLength(v, 256),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _generate,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Generate strong password'),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  decoration: appInput(label: 'Website URL', icon: Icons.link_rounded),
                  validator: (v) {
                    final value = v?.trim() ?? '';
                    if (value.contains(' ')) return 'The URL cannot contain spaces';
                    return Validators.maxLength(value, 300);
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  minLines: 2,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: appInput(
                    label: 'Description (optional)',
                    icon: Icons.notes_rounded,
                  ),
                  validator: (v) => Validators.maxLength(v, 500),
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  label: _isNew ? 'Save password' : 'Save changes',
                  icon: Icons.check_rounded,
                  busy: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
