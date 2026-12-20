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

/// Forgot PIN: prove ownership by signing in to the connected Google account,
/// then choose a new PIN. The vault data is kept.
class GooglePinResetScreen extends StatefulWidget {
  const GooglePinResetScreen({super.key});

  @override
  State<GooglePinResetScreen> createState() => _GooglePinResetScreenState();
}

class _GooglePinResetScreenState extends State<GooglePinResetScreen> {
  Uint8List? _dek;
  String? _firstPin;
  String? _error;

  Future<void> _signIn() async {
    final cloud = context.read<CloudController>();
    try {
      final dek = await runWithProgress(context, 'Verifying with Google\u2026', cloud.recoverVaultKey);
      if (mounted) setState(() => _dek = dek);
    } on CloudException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not verify. Please try again.');
    }
  }

  Future<void> _onPin(String pin) async {
    final dek = _dek;
    if (dek == null) return;
    final auth = context.read<AuthController>();
    final navigator = Navigator.of(context);
    if (_firstPin == null) {
      if (Validators.isWeakPin(pin)) {
        setState(() => _error = 'That PIN is too easy to guess. Choose another.');
        return;
      }
      setState(() {
        _firstPin = pin;
        _error = null;
      });
      return;
    }
    if (pin != _firstPin) {
      setState(() {
        _firstPin = null;
        _error = 'The PINs did not match. Please start again.';
      });
      return;
    }
    final ok = await auth.installRecoveredVault(dek: dek, newPin: pin);
    if (ok) {
      navigator.popUntil((route) => route.isFirst);
    } else if (mounted) {
      setState(() {
        _firstPin = null;
        _error = auth.errorMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appBar = AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      foregroundColor: AppColors.navy,
    );
    if (_dek == null) {
      final email = context.watch<CloudController>().email;
      return Scaffold(
        appBar: appBar,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 88,
                  height: 88,
                  decoration: const BoxDecoration(
                    color: AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_reset_rounded, size: 46, color: AppColors.primary),
                ),
                const SizedBox(height: 24),
                const Text('Reset your PIN', style: AppText.h1, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                Text(
                  'Sign in with ${email ?? 'your Google account'} to prove it is you. '
                  'Then you choose a new PIN. Your notes, passwords and pictures stay safe.',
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
    }
    return Scaffold(
      appBar: appBar,
      body: PinEntryView(
        key: ValueKey(_firstPin != null),
        title: _firstPin == null ? 'Choose a new PIN' : 'Confirm new PIN',
        subtitle: _firstPin == null
            ? 'Enter a new 6-digit PIN.'
            : 'Enter the same PIN again.',
        errorText: _error,
        allowReveal: true,
        onCompleted: _onPin,
      ),
    );
  }
}
