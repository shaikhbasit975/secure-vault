import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/validators.dart';
import '../../models/note.dart';
import '../../providers/notes_controller.dart';
import '../../providers/settings_controller.dart';
import '../../services/clipboard_service.dart';
import '../../widgets/common.dart';

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, this.note});

  /// Null when creating a new note.
  final Note? note;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  static const _customKey = '__custom__';

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _content;
  late final TextEditingController _customCategory;
  late String _categoryChoice;
  late bool _favorite;
  bool _dirty = false;
  bool _saving = false;

  bool get _isNew => widget.note == null;

  @override
  void initState() {
    super.initState();
    final note = widget.note;
    _title = TextEditingController(text: note?.title ?? '');
    _content = TextEditingController(text: note?.content ?? '');
    final category = note?.category ?? NoteCategory.defaultCategory;
    final custom = !NoteCategory.isBuiltIn(category);
    _categoryChoice = custom ? _customKey : category;
    _customCategory = TextEditingController(text: custom ? category : '');
    _favorite = note?.favorite ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _customCategory.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  String get _resolvedCategory => _categoryChoice == _customKey
      ? _customCategory.text.trim()
      : _categoryChoice;

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final controller = context.read<NotesController>();
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.note;
    final note = existing == null
        ? Note(
            id: newId(),
            title: _title.text.trim(),
            content: _content.text,
            category: _resolvedCategory,
            favorite: _favorite,
            createdAt: now,
            updatedAt: now,
          )
        : existing.copyWith(
            title: _title.text.trim(),
            content: _content.text,
            category: _resolvedCategory,
            favorite: _favorite,
            updatedAt: now,
          );
    try {
      await controller.save(note);
      if (mounted) navigator.pop();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, 'Could not save the note. Please try again.');
      }
    }
  }

  Future<void> _delete() async {
    final existing = widget.note;
    if (existing == null) return;
    final controller = context.read<NotesController>();
    final navigator = Navigator.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete note?',
      message: 'This note will be permanently deleted. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    await controller.delete(existing.id);
    if (mounted) navigator.pop();
  }

  Future<void> _copy() async {
    final seconds = context.read<SettingsController>().clipboardClearSeconds;
    await context.read<ClipboardService>().copy(
          _content.text,
          clearAfterSeconds: seconds,
        );
    if (mounted) showSnack(context, 'Copied. Clipboard clears in $seconds seconds.');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final discard = await showConfirmDialog(
          context,
          title: 'Discard changes?',
          message: 'Your unsaved changes will be lost.',
          confirmLabel: 'Discard',
          destructive: true,
        );
        if (discard) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: AppColors.navy,
          title: Text(_isNew ? 'New note' : 'Edit note', style: AppText.title),
          actions: [
            IconButton(
              tooltip: _favorite ? 'Remove from favorites' : 'Add to favorites',
              onPressed: () {
                setState(() => _favorite = !_favorite);
                _markDirty();
              },
              icon: Icon(
                _favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                color: _favorite ? AppColors.amber : AppColors.muted,
              ),
            ),
            IconButton(
              tooltip: 'Copy content',
              onPressed: _content.text.isEmpty ? null : _copy,
              icon: const Icon(Icons.copy_rounded),
            ),
            if (!_isNew)
              IconButton(
                tooltip: 'Delete note',
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
              ),
          ],
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            onChanged: _markDirty,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                TextFormField(
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: appInput(label: 'Title', icon: Icons.title_rounded),
                  validator: (v) =>
                      Validators.requiredText(v, message: 'Please enter a title') ??
                      Validators.maxLength(v, 120),
                ),
                const SizedBox(height: 16),
                const Text('Category', style: AppText.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in NoteCategory.builtIn) _categoryChip(c, c),
                    _categoryChip('Custom', _customKey),
                  ],
                ),
                if (_categoryChoice == _customKey) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _customCategory,
                    maxLength: NoteCategory.maxCustomLength,
                    decoration: appInput(
                      label: 'Custom category name',
                      icon: Icons.label_outline_rounded,
                    ),
                    validator: (v) => _categoryChoice == _customKey
                        ? Validators.requiredText(v, message: 'Enter a category name')
                        : null,
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  controller: _content,
                  minLines: 10,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: appInput(label: 'Note content').copyWith(
                    alignLabelWithHint: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _isNew
                            ? 'Encrypted with AES-256-GCM when saved'
                            : 'Last updated ${formatDate(widget.note!.updatedAt)}',
                        style: AppText.caption,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  label: _isNew ? 'Save note' : 'Save changes',
                  icon: Icons.check_rounded,
                  busy: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryChip(String label, String value) {
    final selected = _categoryChoice == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) {
        setState(() => _categoryChoice = value);
        _markDirty();
      },
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : AppColors.navy,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      shape: const StadiumBorder(),
    );
  }
}
