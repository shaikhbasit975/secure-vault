import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/images_controller.dart';
import '../../services/file_channel_service.dart';
import '../../widgets/common.dart';
import '../../widgets/expiry_widgets.dart';
import 'folder_picker.dart';
import 'image_details_sheet.dart';

class ImageViewerScreen extends StatefulWidget {
  const ImageViewerScreen({super.key, required this.imageId});

  final String imageId;

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late final Future<Uint8List> _bytes =
      context.read<ImagesController>().imageBytes(widget.imageId);

  Future<void> _delete() async {
    final images = context.read<ImagesController>();
    final navigator = Navigator.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete image?',
      message: 'This image will be permanently deleted from the vault.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    await images.deleteImages([widget.imageId]);
    navigator.pop();
  }

  Future<void> _move() async {
    final images = context.read<ImagesController>();
    final image = images.imageById(widget.imageId);
    if (image == null) return;
    final choice = await showFolderPicker(context, images, currentFolderId: image.folderId);
    if (choice == null) return;
    await images.moveImages([widget.imageId], choice.id);
    if (mounted) showSnack(context, 'Moved.');
  }

  Future<void> _export() async {
    final images = context.read<ImagesController>();
    final files = context.read<FileChannelService>();
    final image = images.imageById(widget.imageId);
    if (image == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Save a copy?',
      message: 'The copy is NOT encrypted. Anyone with access to the place you '
          'save it can open it.',
      confirmLabel: 'Save copy',
    );
    if (!confirmed) return;
    try {
      final bytes = await _bytes;
      final saved = await files.saveBytes(
        suggestedName: image.name,
        mime: image.mime,
        bytes: bytes,
      );
      if (mounted) showSnack(context, saved ? 'Copy saved.' : 'Cancelled.');
    } catch (_) {
      if (mounted) showSnack(context, 'Could not save the copy.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final images = context.watch<ImagesController>();
    final image = images.imageById(widget.imageId);
    if (image == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
      return const Scaffold();
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.navy,
        title: Text(
          image.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.title,
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: FutureBuilder<Uint8List>(
              future: _bytes,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const EmptyState(
                    icon: Icons.broken_image_outlined,
                    title: 'Could not open this image',
                    message: 'The encrypted file is missing or damaged.',
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 6,
                  child: Center(
                    child: Image.memory(
                      snapshot.data!,
                      fit: BoxFit.contain,
                      cacheWidth: 2048,
                      errorBuilder: (_, __, ___) => const EmptyState(
                        icon: Icons.broken_image_outlined,
                        title: 'Unsupported image',
                        message: 'This picture cannot be displayed.',
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          image.expiresOn == null
                              ? 'No expiry date set'
                              : 'Expires ${formatDay(image.expiresOn!)}',
                          style: AppText.body,
                        ),
                      ),
                      ExpiryChip(image: image),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _Action(
                        icon: Icons.event_outlined,
                        label: 'Details',
                        onTap: () => showImageDetailsSheet(context, image.id),
                      ),
                      _Action(icon: Icons.drive_file_move_outline, label: 'Move', onTap: _move),
                      _Action(icon: Icons.save_alt_rounded, label: 'Save copy', onTap: _export),
                      _Action(
                        icon: Icons.delete_outline_rounded,
                        label: 'Delete',
                        color: AppColors.danger,
                        onTap: _delete,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = AppColors.navy,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
