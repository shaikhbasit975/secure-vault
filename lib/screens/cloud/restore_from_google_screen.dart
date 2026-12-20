import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../providers/auth_controller.dart';
import '../../providers/cloud_controller.dart';
import '../../services/cloud_storage.dart';
import '../../widgets/common.dart';
import '../authentication/pin_entry_view.dart';

enum _Step { signIn, passphrase, pin }

/// New phone / reinstall: sign in, enter the backup passphrase, choose a PIN,
/// and everything is restored from the encrypted Google backup.
class RestoreFromGoogleScreen extends StatefulWidget {
  const RestoreFromGoogleScreen({super.key});

  @override
  State<RestoreFromGoogleScreen> createState() => _RestoreFromGoogleScreenState();
}

class _RestoreFromGoogleScreenState extends State<RestoreFromGoogleScreen> {
  _Step _step = _Step.signIn;
  String? _email;
  Uint8List? _dek;
  String? _firstPin;
  String? _pinError;
  bool _obscure = true;
  final _passphrase = TextEditingController();

  @override
  void dispose() {
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final cloud = context.read<CloudController>();
    try {
      final email = await runWithProgress(context, 'Checking your Google account\u2026', cloud.signInForRestore);
      if (mounted) {
        setState(() {
          _email = email;
          _step = _Step.passphrase;
        });
      }
    } on CloudException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not check the account. Please try again.');
    }
  }

  Future<void> _openKey() async {
    final cloud = context.read<CloudController>();
    final pass = _passphrase.text;
    if (pass.isEmpty) {
      showSnack(context, 'Enter your backup passphrase.');
      return;
    }
    try {
      final dek = await runWithProgress(context, 'Checking passphrase\u2026', () => cloud.openBackupKey(pass));
      if (mounted) {
        setState(() {
          _dek = dek;
          _step = _Step.pin;
        });
      }
    } on CloudException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not open the backup. Please try again.');
    }
  }

  Future<void> _onPin(String pin) async {
    final dek = _dek;
    final email = _email;
    if (dek == null || email == null) return;
    if (_firstPin == null) {
      if (Validators.isWeakPin(pin)) {
        setState(() => _pinError = 'That PIN is too easy to guess. Choose another.');
        return;
      }
      setState(() {
        _firstPin = pin;
        _pinError = null;
      });
      return;
    }
    if (pin != _firstPin) {
      setState(() {
        _firstPin = null;
        _pinError = 'The PINs did not match. Please start again.';
      });
      return;
    }

    final cloud = context.read<CloudController>();
    final auth = context.read<AuthController>();
    final navigator = Navigator.of(context);
    try {
      final stats = await runWithProgress(
        context,
        'Restoring from Google\u2026',
        () => cloud.restoreData(email: email),
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Restore complete', style: AppText.h2),
          content: Text(
            '${stats.notes} notes, ${stats.credentials} passwords, '
            '${stats.folders} folders and ${stats.images} images were restored.'
            '${stats.skippedImages > 0 ? '\n${stats.skippedImages} image(s) were missing in the backup.' : ''}',
            style: AppText.body,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Open vault')),
          ],
        ),
      );
      final ok = await auth.installRecoveredVault(dek: dek, newPin: pin);
      if (ok) {
        navigator.popUntil((route) => route.isFirst);
      } else if (mounted) {
        setState(() {
          _firstPin = null;
          _pinError = auth.errorMessage;
        });
      }
    } on CloudException catch (e) {
      if (mounted) {
        showSnack(context, e.message);
        setState(() => _firstPin = null);
      }
    } catch (_) {
      if (mounted) {
        showSnack(context, 'Restore failed. Please try again.');
        setState(() => _firstPin = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appBar = AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      foregroundColor: AppColors.navy,
      title: const Text('Restore from Google', style: AppText.title),
    );

    switch (_step) {
      case _Step.signIn:
        return Scaffold(
          appBar: appBar,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Spacer(),
                  const Icon(Icons.cloud_download_outlined, size: 64, color: AppColors.primary),
                  const SizedBox(height: 20),
                  const Text('Restore your vault', style: AppText.h1, textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  Text(
                    'Sign in to the Google account you used for backup. You will need '
                    'your backup passphrase.',
                    style: AppText.caption.copyWith(fontSize: 14.5),
                    textAlign: TextAlign.center,
                  ),
                  const Spacer(),
                  PrimaryButton(
                    label: 'Sign in with Google',
                    icon: Icons.login_rounded,
                    onPressed: _signIn,
                  ),
                ],
              ),
            ),
          ),
        );
      case _Step.passphrase:
        return Scaffold(
          appBar: appBar,
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('Backup found for ${_email ?? ''}', style: AppText.h2),
                const SizedBox(height: 8),
                Text(
                  'Enter the backup passphrase you created when you turned on Google backup.',
                  style: AppText.caption.copyWith(fontSize: 14),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _passphrase,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: appInput(
                    label: 'Backup passphrase',
                    suffix: IconButton(
                      icon: Icon(
                        _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                PrimaryButton(label: 'Continue', onPressed: _openKey),
              ],
            ),
          ),
        );
      case _Step.pin:
        return Scaffold(
          appBar: appBar,
          body: PinEntryView(
            key: ValueKey(_firstPin != null),
            title: _firstPin == null ? 'Create master PIN' : 'Confirm your PIN',
            subtitle: _firstPin == null
                ? 'Choose a 6-digit PIN for this phone.'
                : 'Enter the same PIN again to start restoring.',
            errorText: _pinError,
            allowReveal: true,
            onCompleted: _onPin,
          ),
        );
    }
  }
}
