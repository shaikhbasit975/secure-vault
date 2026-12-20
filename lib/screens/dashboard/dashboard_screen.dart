import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/note.dart';
import '../../providers/credentials_controller.dart';
import '../../providers/notes_controller.dart';
import '../../providers/settings_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/note_card.dart';
import '../../widgets/expiry_widgets.dart';
import '../notes/note_editor_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _openEditor(BuildContext context, [Note? note]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => NoteEditorScreen(note: note)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notes = context.watch<NotesController>();
    final credentials = context.watch<CredentialsController>();
    final settings = context.watch<SettingsController>();
    final visible = notes.visible;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Add New Note',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_greeting(), style: AppText.caption.copyWith(fontSize: 14)),
                              const SizedBox(height: 2),
                              const Text('Secure Vault', style: AppText.h1),
                            ],
                          ),
                        ),
                        const AppLogo(size: 46),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SecurityStatus(biometric: settings.biometricEnabled),
                    const SizedBox(height: 16),
                    const ExpiryAlertCard(),
                    Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            icon: Icons.sticky_note_2_rounded,
                            value: notes.total,
                            label: 'Secure notes',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _StatCard(
                            icon: Icons.key_rounded,
                            value: credentials.total,
                            label: 'Saved passwords',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      onChanged: notes.setQuery,
                      textInputAction: TextInputAction.search,
                      decoration: appInput(
                        hint: 'Search notes',
                        icon: Icons.search_rounded,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _FilterChips(notes: notes),
                    const SizedBox(height: 18),
                    SectionTitle(notes.hasActiveFilter ? 'Results' : 'Recently updated'),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            ),
            if (notes.loadError != null)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Something went wrong',
                  message: notes.loadError!,
                ),
              )
            else if (visible.isEmpty)
              SliverToBoxAdapter(
                child: notes.hasActiveFilter
                    ? const EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matching notes',
                        message: 'Try a different search or filter.',
                      )
                    : const EmptyState(
                        icon: Icons.lock_outline_rounded,
                        title: 'Your vault is empty',
                        message: 'Tap "Add New Note" to store your first encrypted note.',
                      ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final note = visible[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: NoteCard(
                          note: note,
                          onTap: () => _openEditor(context, note),
                          onToggleFavorite: () => notes.toggleFavorite(note),
                        ),
                      );
                    },
                    childCount: visible.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SecurityStatus extends StatelessWidget {
  const _SecurityStatus({required this.biometric});
  final bool biometric;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_user_rounded, color: AppColors.success, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Vault unlocked and protected',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.success,
                  ),
                ),
                Text(
                  'AES-256-GCM encryption \u00b7 Biometric ${biometric ? 'on' : 'off'}',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.value, required this.label});
  final IconData icon;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$value', style: AppText.h2),
                Text(label, style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.notes});
  final NotesController notes;

  @override
  Widget build(BuildContext context) {
    final noFilter = notes.category == null && !notes.favoritesOnly;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _chip('All', noFilter, () {
            notes.setCategory(null);
            notes.setFavoritesOnly(false);
          }),
          _chip('Favorites', notes.favoritesOnly, () => notes.setFavoritesOnly(!notes.favoritesOnly)),
          for (final category in notes.categories)
            _chip(
              category,
              notes.category == category,
              () => notes.setCategory(notes.category == category ? null : category),
            ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : AppColors.navy,
        ),
        side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
        shape: const StadiumBorder(),
      ),
    );
  }
}
