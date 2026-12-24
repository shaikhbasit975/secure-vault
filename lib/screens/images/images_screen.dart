import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/vault_folder.dart';
import '../../models/vault_image.dart';
import '../../providers/images_controller.dart';
import '../../providers/settings_controller.dart';
import '../../services/file_channel_service.dart';
import '../../widgets/common.dart';
import '../../widgets/expiry_widgets.dart';
import '../../widgets/vault_thumb.dart';
import 'folder_picker.dart';
import '../settings/diagnostics_screen.dart';
import 'image_viewer_screen.dart';
import 'scan_review_screen.dart';

class ImagesScreen extends StatefulWidget {
  const ImagesScreen({super.key, required this.active});

  /// True while this tab is visible (so the Back button only walks up
  /// folders when the user is actually looking at this tab).
  final bool active;

  @override
  State<ImagesScreen> createState() => _ImagesScreenState();
}

class _ImagesScreenState extends State<ImagesScreen> {
  final Set<String> _selected = {};

  bool get _selecting => _selected.isNotEmpty;

  void _toggle(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  Future<void> _showAddSheet() async {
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
              child: Text('Add to vault', style: AppText.h2),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.document_scanner_outlined, color: AppColors.primary),
              title: const Text('Scan document', style: AppText.title),
              subtitle: const Text(
                'Camera with automatic edge detection, crop and clean-up. '
                'Several pages at once.',
                style: AppText.caption,
              ),
              onTap: () => Navigator.pop(ctx, 'scan'),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.photo_library_outlined, color: AppColors.primary),
              title: const Text('Choose from gallery', style: AppText.title),
              subtitle: const Text('Pick existing pictures or photos.', style: AppText.caption),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'scan') {
      await _scanDocument();
    } else if (choice == 'gallery') {
      await _addImages();
    }
  }

  Future<void> _addImages() async {
    final files = context.read<FileChannelService>();
    final List<PickedImage> picked;
    try {
      picked = await files.pickImages();
    } catch (_) {
      if (mounted) showSnack(context, 'Could not open the picture picker.');
      return;
    }
    if (picked.isEmpty || !mounted) return;
    final result = await _importPicked(picked);
    if (mounted) await _reportImport(result.added, result.errors);
  }

  /// Encrypts and stores picked files one at a time (low memory).
  Future<({int added, List<String> errors})> _importPicked(List<PickedImage> picked) async {
    final images = context.read<ImagesController>();
    final files = context.read<FileChannelService>();
    final errors = <String>[];
    var added = 0;
    await runWithProgress(context, 'Encrypting ${picked.length} image(s)\u2026', () async {
      for (final item in picked) {
        try {
          final bytes = await files.readPicked(item);
          final error = await images.addImage(
            ImportItem(name: item.name, mime: item.mime, bytes: bytes),
          );
          if (error == null) {
            added++;
          } else {
            errors.add(error);
          }
        } catch (_) {
          errors.add('${item.name}: could not be read.');
        }
      }
    });
    return (added: added, errors: errors);
  }

  Future<void> _reportImport(int added, List<String> errors) async {
    if (errors.isEmpty) {
      showSnack(context, 'Added $added image${added == 1 ? '' : 's'}.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Added $added, skipped ${errors.length}', style: AppText.h2),
        content: Text(errors.take(6).join('\n'), style: AppText.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _stamp(DateTime d) =>
      '${d.year}${_two(d.month)}${_two(d.day)}-${_two(d.hour)}${_two(d.minute)}';

  /// Asks how to scan. Returns the "enhance" choice, or null if cancelled.
  Future<bool?> _askScanOptions(bool initial) {
    var enhance = initial;
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Scan document', style: AppText.h2),
                const SizedBox(height: 8),
                Text(
                  'Put the document on a flat, well-lit surface. The scanner finds '
                  'the edges and crops by itself. You can scan up to 10 pages and '
                  'review them before anything is saved.',
                  style: AppText.caption.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enhance scan', style: AppText.title),
                  subtitle: Text(
                    enhance
                        ? 'On: filters and stain removal'
                        : 'Off: keeps the original colours (crop and rotate only)',
                    style: AppText.caption,
                  ),
                  value: enhance,
                  onChanged: (v) => setSheet(() => enhance = v),
                ),
                const SizedBox(height: 8),
                PrimaryButton(
                  label: 'Open scanner',
                  icon: Icons.document_scanner_outlined,
                  onPressed: () => Navigator.pop(ctx, enhance),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _scanDocument() async {
    final files = context.read<FileChannelService>();
    final settings = context.read<SettingsController>();
    final enhance = await _askScanOptions(settings.scanEnhance);
    if (enhance == null || !mounted) return;
    if (enhance != settings.scanEnhance) await settings.setScanEnhance(enhance);

    final List<PickedImage> pages;
    try {
      pages = await files.scanDocument(enhance: enhance);
    } on PlatformException catch (e) {
      if (mounted) await _showScanError(e.message ?? e.code);
      return;
    } catch (_) {
      if (mounted) showSnack(context, 'Scanning failed. Please try again.');
      return;
    }
    if (pages.isEmpty || !mounted) return;

    // Read the pages into memory and wipe the scanner's temporary files at once.
    final bytes = <Uint8List>[];
    await runWithProgress(context, 'Preparing ${pages.length} page(s)\u2026', () async {
      for (final page in pages) {
        try {
          bytes.add(await files.readPicked(page));
        } catch (_) {
          // Skipped pages are simply not reviewed.
        } finally {
          try {
            await files.deletePicked(page);
          } catch (_) {}
        }
      }
    });
    if (!mounted) return;
    if (bytes.isEmpty) {
      showSnack(context, 'Could not read the scanned pages.');
      return;
    }

    final saved = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => ScanReviewScreen(
          pages: bytes,
          defaultName: 'Scan ${_stamp(DateTime.now())}',
        ),
      ),
    );
    if (saved != null && mounted) {
      showSnack(context, 'Saved $saved page${saved == 1 ? '' : 's'}.');
    }
  }

  Future<void> _showScanError(String detail) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Scanner could not start', style: AppText.h2),
        content: Text(
          'The document scanner is a Google Play services module. It needs '
          'Google Play services and, the first time, an internet connection.\n\n'
          'Details: $detail\n\nYou can still use "Choose from gallery" with a photo.',
          style: AppText.body,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const DiagnosticsScreen()),
              );
            },
            child: const Text('Troubleshooting'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportPdf() async {
    final images = context.read<ImagesController>();
    final files = context.read<FileChannelService>();
    final selected = _selected.map(images.imageById).whereType<VaultImage>().toList()
      ..sort((a, b) {
        final byDate = a.createdAt.compareTo(b.createdAt);
        return byDate != 0 ? byDate : a.name.compareTo(b.name);
      });
    if (selected.isEmpty) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Save as PDF?',
      message: 'A PDF with ${selected.length} page${selected.length == 1 ? '' : 's'} '
          'will be saved where you choose. The PDF is NOT encrypted.',
      confirmLabel: 'Create PDF',
    );
    if (!confirmed || !mounted) return;
    try {
      final pdf = await runWithProgress(
        context,
        'Creating PDF\u2026',
        () => images.exportPdf([for (final i in selected) i.id]),
      );
      final saved = await files.saveBytes(
        suggestedName: 'Scan-${_stamp(DateTime.now())}.pdf',
        mime: 'application/pdf',
        bytes: pdf,
      );
      if (mounted) {
        showSnack(context, saved ? 'PDF saved.' : 'Cancelled.');
        if (saved) setState(_selected.clear);
      }
    } catch (_) {
      if (mounted) showSnack(context, 'Could not create the PDF.');
    }
  }

  Future<String?> _askName({required String title, String initial = '', required String action}) {
    return showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: title, initial: initial, action: action),
    );
  }

  Future<void> _newFolder() async {
    final images = context.read<ImagesController>();
    final name = await _askName(title: 'New folder', action: 'Create');
    if (name == null) return;
    final error = await images.createFolder(name);
    if (error != null && mounted) showSnack(context, error);
  }

  Future<void> _renameFolder(VaultFolder folder) async {
    final images = context.read<ImagesController>();
    final name = await _askName(title: 'Rename folder', initial: folder.name, action: 'Save');
    if (name == null) return;
    final error = await images.renameFolder(folder.id, name);
    if (error != null && mounted) showSnack(context, error);
  }

  Future<void> _deleteFolder(VaultFolder folder) async {
    final images = context.read<ImagesController>();
    final count = images.imageCountIn(folder.id);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete folder?',
      message: count == 0
          ? '"${folder.name}" will be deleted.'
          : '"${folder.name}" and the $count image${count == 1 ? '' : 's'} inside it '
              'will be permanently deleted.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed) await images.deleteFolder(folder.id);
  }

  Future<void> _moveSelected() async {
    final images = context.read<ImagesController>();
    final choice = await showFolderPicker(context, images, currentFolderId: images.currentFolderId);
    if (choice == null) return;
    await images.moveImages(_selected, choice.id);
    if (mounted) {
      setState(_selected.clear);
      showSnack(context, 'Moved.');
    }
  }

  Future<void> _deleteSelected() async {
    final images = context.read<ImagesController>();
    final n = _selected.length;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete $n image${n == 1 ? '' : 's'}?',
      message: 'They will be permanently deleted from the vault.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    await images.deleteImages(_selected);
    if (mounted) setState(_selected.clear);
  }

  @override
  Widget build(BuildContext context) {
    final images = context.watch<ImagesController>();
    final folders = images.subfolders;
    final pictures = images.imagesHere;
    final atRoot = images.currentFolderId == null;
    final hasContent = folders.isNotEmpty || pictures.isNotEmpty;

    return PopScope(
      canPop: !(widget.active && (_selecting || !atRoot)),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selecting) {
          setState(_selected.clear);
        } else {
          images.goUp();
        }
      },
      child: Scaffold(
        floatingActionButton: _selecting
            ? null
            : FloatingActionButton.extended(
                onPressed: _showAddSheet,
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 2,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Add / Scan', style: TextStyle(fontWeight: FontWeight.w600)),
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
                      _selecting ? _selectionBar() : _titleBar(),
                      const SizedBox(height: 4),
                      Text(
                        '${images.totalImages} encrypted image${images.totalImages == 1 ? '' : 's'}',
                        style: AppText.caption.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 14),
                      _breadcrumb(images),
                      const ExpiryAlertCard(),
                    ],
                  ),
                ),
              ),
              if (images.loadError != null)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: 'Something went wrong',
                    message: images.loadError!,
                  ),
                )
              else if (!hasContent)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.photo_library_outlined,
                    title: atRoot ? 'No images yet' : 'This folder is empty',
                    message: 'Tap "Add / Scan" to scan a document or add pictures, stored '
                        'encrypted on this device. Use the folder button to organise them.',
                  ),
                ),
              if (folders.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: 72,
                    ),
                    itemCount: folders.length,
                    itemBuilder: (context, i) => _FolderTile(
                      folder: folders[i],
                      count: images.imageCountIn(folders[i].id),
                      onOpen: _selecting ? null : () => images.openFolder(folders[i].id),
                      onRename: () => _renameFolder(folders[i]),
                      onDelete: () => _deleteFolder(folders[i]),
                    ),
                  ),
                ),
              if (pictures.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                    ),
                    itemCount: pictures.length,
                    itemBuilder: (context, i) {
                      final image = pictures[i];
                      return _ImageTile(
                        image: image,
                        selected: _selected.contains(image.id),
                        onTap: () {
                          if (_selecting) {
                            _toggle(image.id);
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ImageViewerScreen(imageId: image.id),
                              ),
                            );
                          }
                        },
                        onLongPress: () => _toggle(image.id),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _titleBar() {
    return Row(
      children: [
        const Expanded(child: Text('Image vault', style: AppText.h1)),
        IconButton.filledTonal(
          tooltip: 'New folder',
          onPressed: _newFolder,
          icon: const Icon(Icons.create_new_folder_outlined),
        ),
      ],
    );
  }

  Widget _selectionBar() {
    return Row(
      children: [
        IconButton(
          tooltip: 'Cancel selection',
          onPressed: () => setState(_selected.clear),
          icon: const Icon(Icons.close_rounded),
        ),
        Expanded(
          child: Text('${_selected.length} selected', style: AppText.h2),
        ),
        IconButton(
          tooltip: 'Save as PDF',
          onPressed: _exportPdf,
          icon: const Icon(Icons.picture_as_pdf_outlined),
        ),
        IconButton(
          tooltip: 'Move',
          onPressed: _moveSelected,
          icon: const Icon(Icons.drive_file_move_outline),
        ),
        IconButton(
          tooltip: 'Delete',
          onPressed: _deleteSelected,
          icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
        ),
      ],
    );
  }

  Widget _breadcrumb(ImagesController images) {
    final path = images.breadcrumb;
    if (path.isEmpty) return const SizedBox.shrink();
    Widget crumb(String label, VoidCallback onTap, {bool last = false}) => InkWell(
          onTap: last ? null : onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: last ? AppColors.navy : AppColors.primary,
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            crumb('All images', () => images.openFolder(null)),
            for (var i = 0; i < path.length; i++) ...[
              const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.muted),
              crumb(path[i].name, () => images.openFolder(path[i].id), last: i == path.length - 1),
            ],
          ],
        ),
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.folder,
    required this.count,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
  });

  final VaultFolder folder;
  final int count;
  final VoidCallback? onOpen;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
      child: Row(
        children: [
          const Icon(Icons.folder_rounded, color: AppColors.primary, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  folder.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.title.copyWith(fontSize: 14.5),
                ),
                Text('$count image${count == 1 ? '' : 's'}', style: AppText.caption),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Folder options',
            color: Colors.white,
            surfaceTintColor: Colors.transparent,
            icon: const Icon(Icons.more_vert_rounded, size: 20, color: AppColors.muted),
            onSelected: (v) => v == 'rename' ? onRename() : onDelete(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile({
    required this.image,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final VaultImage image;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Stack(
        fit: StackFit.expand,
        children: [
          VaultThumb(imageId: image.id, radius: 12),
          Positioned(left: 6, bottom: 6, child: ExpiryChip(image: image, compact: true)),
          if (selected)
            Container(
              decoration: BoxDecoration(
                color: const Color(0x661F5FD6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primary, width: 2),
              ),
              alignment: Alignment.topRight,
              padding: const EdgeInsets.all(6),
              child: const Icon(Icons.check_circle_rounded, color: Colors.white, size: 22),
            ),
        ],
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial, required this.action});

  final String title;
  final String initial;
  final String action;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(widget.title, style: AppText.h2),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: appInput(label: 'Folder name', icon: Icons.folder_outlined),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(widget.action),
        ),
      ],
    );
  }
}
