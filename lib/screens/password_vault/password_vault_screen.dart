import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/credential.dart';
import '../../providers/credentials_controller.dart';
import '../../providers/settings_controller.dart';
import '../../services/clipboard_service.dart';
import '../../widgets/common.dart';
import 'credential_editor_screen.dart';
import 'password_generator_sheet.dart';

class PasswordVaultScreen extends StatelessWidget {
  const PasswordVaultScreen({super.key});

  void _openEditor(BuildContext context, [Credential? item]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CredentialEditorScreen(credential: item)),
    );
  }

  Future<void> _copy(BuildContext context, String text, String what) async {
    final seconds = context.read<SettingsController>().clipboardClearSeconds;
    await context.read<ClipboardService>().copy(text, clearAfterSeconds: seconds);
    if (context.mounted) {
      showSnack(context, '$what copied. Clipboard clears in $seconds seconds.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<CredentialsController>();
    final items = controller.visible;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add password', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: Text('Password vault', style: AppText.h1)),
                        IconButton.filledTonal(
                          tooltip: 'Password generator',
                          onPressed: () => showPasswordGenerator(context),
                          icon: const Icon(Icons.auto_awesome_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${controller.total} saved credential${controller.total == 1 ? '' : 's'}',
                      style: AppText.caption.copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      onChanged: controller.setQuery,
                      decoration: appInput(
                        hint: 'Search passwords',
                        icon: Icons.search_rounded,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            if (controller.loadError != null)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Something went wrong',
                  message: controller.loadError!,
                ),
              )
            else if (items.isEmpty)
              SliverToBoxAdapter(
                child: controller.query.trim().isNotEmpty
                    ? const EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matching passwords',
                        message: 'Try a different search.',
                      )
                    : const EmptyState(
                        icon: Icons.key_rounded,
                        title: 'No passwords yet',
                        message: 'Save logins here. Everything is encrypted on this device.',
                      ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = items[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _CredentialTile(
                          item: item,
                          onTap: () => _openEditor(context, item),
                          onCopyUsername: item.username.isEmpty
                              ? null
                              : () => _copy(context, item.username, 'Username'),
                          onCopyPassword: () => _copy(context, item.password, 'Password'),
                        ),
                      );
                    },
                    childCount: items.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CredentialTile extends StatelessWidget {
  const _CredentialTile({
    required this.item,
    required this.onTap,
    required this.onCopyUsername,
    required this.onCopyPassword,
  });

  final Credential item;
  final VoidCallback onTap;
  final VoidCallback? onCopyUsername;
  final VoidCallback onCopyPassword;

  @override
  Widget build(BuildContext context) {
    final initial = item.name.trim().isEmpty ? '?' : item.name.trim()[0].toUpperCase();
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              initial,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.title,
                ),
                const SizedBox(height: 3),
                Text(
                  item.username.isEmpty ? '\u2022\u2022\u2022\u2022\u2022\u2022\u2022\u2022' : item.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy username',
            onPressed: onCopyUsername,
            icon: const Icon(Icons.person_outline_rounded),
            color: AppColors.muted,
          ),
          IconButton(
            tooltip: 'Copy password',
            onPressed: onCopyPassword,
            icon: const Icon(Icons.key_rounded),
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }
}
