import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_controller.dart';
import '../../providers/cloud_controller.dart';
import '../../providers/settings_controller.dart';
import '../../services/data_wiper.dart';
import '../../widgets/common.dart';
import '../cloud/google_pin_reset_screen.dart';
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
    final recovery = context.read<CloudController>().recoveryEnabled;
    final navigator = Navigator.of(context);

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Forgot your PIN?', style: AppText.h2),
            ),
            if (recovery)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.lock_reset_rounded, color: AppColors.primary),
                title: const Text('Reset with Google account', style: AppText.title),
                subtitle: const Text(
                  'Sign in, then choose a new PIN. Your data is kept.',
                  style: AppText.caption,
                ),
                onTap: () => Navigator.pop(ctx, 'google'),
              )
            else
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'PIN reset with Google was not set up, so your data cannot be '
                  'recovered without the PIN.',
                  style: AppText.caption,
                ),
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.delete_forever_outlined, color: AppColors.danger),
              title: const Text(
                'Erase vault and start over',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.danger),
              ),
              onTap: () => Navigator.pop(ctx, 'erase'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;

    if (choice == 'google') {
      await navigator.push(
        MaterialPageRoute<void>(builder: (_) => const GooglePinResetScreen()),
      );
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: 'Erase the vault?',
      message: 'All notes, passwords and images will be permanently deleted from '
          'this phone. A Google backup (if any) is not touched.',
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
