import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/images_controller.dart';
import '../images/expiring_list_screen.dart';
import '../images/images_screen.dart';
import '../password_vault/password_vault_screen.dart';
import '../settings/settings_screen.dart';
import 'dashboard_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Shows one alert per unlock when documents are expired or expiring.
  void _maybeShowExpiryAlert(ImagesController images) {
    if (!images.alertPending) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !images.consumeAlert()) return;
      final alerts = images.expiryAlerts;
      if (alerts.isEmpty) return;
      final expired = images.expiredCount;
      final soon = alerts.length - expired;
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          icon: const Icon(Icons.event_busy_rounded, color: AppColors.danger, size: 32),
          title: const Text('Documents need attention', style: AppText.h2),
          content: Text(
            [
              if (expired > 0) '$expired document${expired == 1 ? '' : 's'} expired.',
              if (soon > 0) '$soon document${soon == 1 ? '' : 's'} expiring soon.',
            ].join('\n'),
            style: AppText.body,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Later')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Review')),
          ],
        ),
      );
      if (open == true && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ExpiringListScreen()),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final images = context.watch<ImagesController>();
    _maybeShowExpiryAlert(images);
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          const DashboardScreen(),
          ImagesScreen(active: _index == 1),
          const PasswordVaultScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.primarySoft,
        height: 68,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.sticky_note_2_outlined),
            selectedIcon: Icon(Icons.sticky_note_2_rounded, color: AppColors.primary),
            label: 'Notes',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: images.expiryAlerts.isNotEmpty,
              child: const Icon(Icons.photo_library_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: images.expiryAlerts.isNotEmpty,
              child: const Icon(Icons.photo_library_rounded, color: AppColors.primary),
            ),
            label: 'Images',
          ),
          const NavigationDestination(
            icon: Icon(Icons.key_outlined),
            selectedIcon: Icon(Icons.key_rounded, color: AppColors.primary),
            label: 'Passwords',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded, color: AppColors.primary),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
