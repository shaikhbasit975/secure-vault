import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/validators.dart';
import '../../providers/auth_controller.dart';
import '../../widgets/common.dart';
import '../cloud/restore_from_google_screen.dart';
import 'pin_entry_view.dart';

class CreatePinScreen extends StatefulWidget {
  const CreatePinScreen({super.key});

  @override
  State<CreatePinScreen> createState() => _CreatePinScreenState();
}

class _CreatePinScreenState extends State<CreatePinScreen> {
  String? _firstPin;
  String? _error;

  Future<void> _onCompleted(String pin) async {
    final auth = context.read<AuthController>();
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
    final ok = await auth.createPin(pin);
    if (!ok && mounted) {
      setState(() {
        _firstPin = null;
        _error = auth.errorMessage ?? 'Something went wrong. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirming = _firstPin != null;
    return Scaffold(
      body: PinEntryView(
        key: ValueKey(confirming),
        header: const AppLogo(size: 72),
        title: confirming ? 'Confirm your PIN' : 'Create master PIN',
        subtitle: confirming
            ? 'Enter the same 6-digit PIN again.'
            : 'This 6-digit PIN protects your vault. It cannot be recovered if you forget it.',
        errorText: _error,
        allowReveal: true,
        footer: confirming
            ? null
            : TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const RestoreFromGoogleScreen()),
                ),
                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                label: const Text('Restore from Google account'),
              ),
        onCompleted: _onCompleted,
      ),
    );
  }
}
