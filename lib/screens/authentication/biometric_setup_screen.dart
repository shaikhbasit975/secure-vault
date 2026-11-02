import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/auth_controller.dart';
import '../../widgets/common.dart';

class BiometricSetupScreen extends StatefulWidget {
  const BiometricSetupScreen({super.key});

  @override
  State<BiometricSetupScreen> createState() => _BiometricSetupScreenState();
}

class _BiometricSetupScreenState extends State<BiometricSetupScreen> {
  bool _busy = false;

  Future<void> _enable() async {
    final auth = context.read<AuthController>();
    setState(() => _busy = true);
    await auth.finishBiometricOffer(enable: true);
    if (mounted && auth.status == AuthStatus.offerBiometric) {
      setState(() => _busy = false);
      showSnack(context, 'Biometric unlock was not enabled. You can retry or skip.');
    }
  }

  Future<void> _skip() {
    return context.read<AuthController>().finishBiometricOffer(enable: false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.fingerprint_rounded,
                  size: 54,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'Unlock with biometrics?',
                style: AppText.h1,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Use your fingerprint or face to open the vault faster. '
                'Your PIN always remains available as a fallback.',
                style: AppText.caption.copyWith(fontSize: 14.5),
                textAlign: TextAlign.center,
              ),
              const Spacer(),
              PrimaryButton(
                label: 'Enable biometric unlock',
                icon: Icons.fingerprint_rounded,
                busy: _busy,
                onPressed: _enable,
              ),
              const SizedBox(height: 12),
              SecondaryButton(label: 'Skip for now', onPressed: _busy ? null : _skip),
            ],
          ),
        ),
      ),
    );
  }
}
