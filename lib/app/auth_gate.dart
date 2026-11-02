import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_controller.dart';
import '../screens/authentication/biometric_setup_screen.dart';
import '../screens/authentication/create_pin_screen.dart';
import '../screens/authentication/unlock_screen.dart';
import '../screens/dashboard/home_shell.dart';
import '../screens/splash/splash_screen.dart';

/// Shows the right screen for the current authentication state. Vault
/// screens exist in the widget tree only while the vault is unlocked.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.select<AuthController, AuthStatus>((a) => a.status);
    final Widget page = switch (status) {
      AuthStatus.loading => const SplashScreen(),
      AuthStatus.setupRequired => const CreatePinScreen(),
      AuthStatus.offerBiometric => const BiometricSetupScreen(),
      AuthStatus.locked => const UnlockScreen(),
      AuthStatus.unlocked => const HomeShell(),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: KeyedSubtree(key: ValueKey(status), child: page),
    );
  }
}
