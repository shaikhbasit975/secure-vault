import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_controller.dart';
import '../../providers/settings_controller.dart';
import '../../services/data_wiper.dart';
import '../../widgets/common.dart';
import 'pin_entry_view.dart';

class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key});

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AuthController>().unlockWithBiometric();
    });
  }

  Future<void> _forgotPin() async {
    final auth = context.read<AuthController>();
    final wiper = context.read<DataWiper>();
    final confirmed = await showConfirmDialog(
      context,
      title: 'Forgot your PIN?',
      message: 'Your data is encrypted with your PIN and cannot be recovered '
          'without it. You can erase the vault and start fresh. '
          'All notes and passwords will be permanently deleted.',
      confirmLabel: 'Erase vault',
      destructive: true,
    );
    if (confirmed) await auth.wipeVault(wiper.deleteAll);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final settings = context.watch<SettingsController>();
    final showBiometric = settings.biometricEnabled && auth.biometricAvailable;
    final lockedOut = auth.lockoutRemaining > Duration.zero;

    return Scaffold(
      body: PinEntryView(
        header: const AppLogo(size: 72),
        title: 'Welcome back',
        subtitle: lockedOut
            ? 'Too many incorrect attempts'
            : 'Enter your 6-digit PIN to unlock',
        errorText: lockedOut
            ? 'Try again in ${formatDuration(auth.lockoutRemaining)}'
            : auth.errorMessage,
        enabled: !lockedOut && !auth.busy,
        allowReveal: true,
        bottomLeft: showBiometric
            ? IconButton(
                tooltip: 'Unlock with biometrics',
                onPressed: auth.unlockWithBiometric,
                icon: const Icon(Icons.fingerprint_rounded, size: 36),
                color: AppColors.primary,
              )
            : null,
        footer: TextButton(
          onPressed: _forgotPin,
          child: const Text('Forgot PIN?'),
        ),
        onCompleted: (pin) async {
          await auth.unlockWithPin(pin);
        },
      ),
    );
  }
}
