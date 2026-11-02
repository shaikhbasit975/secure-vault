import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/security/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../providers/auth_controller.dart';
import '../../widgets/common.dart';
import '../authentication/pin_entry_view.dart';

enum _Step { current, fresh, confirm }

class ChangePinScreen extends StatefulWidget {
  const ChangePinScreen({super.key});

  @override
  State<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends State<ChangePinScreen> {
  _Step _step = _Step.current;
  String? _oldPin;
  String? _newPin;
  String? _error;

  void _restart(String error) {
    setState(() {
      _step = _Step.current;
      _oldPin = null;
      _newPin = null;
      _error = error;
    });
  }

  Future<void> _onCompleted(String pin) async {
    switch (_step) {
      case _Step.current:
        setState(() {
          _oldPin = pin;
          _step = _Step.fresh;
          _error = null;
        });
      case _Step.fresh:
        if (Validators.isWeakPin(pin)) {
          setState(() => _error = 'That PIN is too easy to guess. Choose another.');
          return;
        }
        if (pin == _oldPin) {
          setState(() => _error = 'The new PIN must be different from the current one.');
          return;
        }
        setState(() {
          _newPin = pin;
          _step = _Step.confirm;
          _error = null;
        });
      case _Step.confirm:
        if (pin != _newPin) {
          setState(() {
            _step = _Step.fresh;
            _newPin = null;
            _error = 'The PINs did not match. Enter the new PIN again.';
          });
          return;
        }
        await _submit(pin);
    }
  }

  Future<void> _submit(String newPin) async {
    final auth = context.read<AuthController>();
    final navigator = Navigator.of(context);
    final oldPin = _oldPin ?? '';
    try {
      final result = await auth.changePin(oldPin: oldPin, newPin: newPin);
      if (!mounted) return;
      switch (result.status) {
        case UnlockStatus.success:
          navigator.pop();
          showSnack(navigator.context, 'PIN changed successfully.');
        case UnlockStatus.wrongPin:
          _restart('Your current PIN was incorrect (${result.attemptsLeft} attempts left).');
        case UnlockStatus.lockedOut:
          _restart('Too many attempts. Try again in ${formatDuration(result.lockRemaining)}.');
      }
    } catch (_) {
      if (mounted) _restart('Could not change the PIN. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = switch (_step) {
      _Step.current => ('Current PIN', 'Enter your current 6-digit PIN.'),
      _Step.fresh => ('New PIN', 'Choose a new 6-digit PIN.'),
      _Step.confirm => ('Confirm new PIN', 'Enter the new PIN once more.'),
    };
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.navy,
        title: const Text('Change master PIN', style: AppText.title),
      ),
      body: PinEntryView(
        key: ValueKey(_step),
        title: title,
        subtitle: subtitle,
        errorText: _error,
        allowReveal: true,
        onCompleted: _onCompleted,
      ),
    );
  }
}
