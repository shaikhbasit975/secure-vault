import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/images_controller.dart';

/// Decrypts and shows the thumbnail of a stored picture.
class VaultThumb extends StatefulWidget {
  const VaultThumb({super.key, required this.imageId, this.radius = 12});

  final String imageId;
  final double radius;

  @override
  State<VaultThumb> createState() => _VaultThumbState();
}

class _VaultThumbState extends State<VaultThumb> {
  late Future<Uint8List> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<ImagesController>().thumbBytes(widget.imageId);
  }

  @override
  void didUpdateWidget(covariant VaultThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageId != widget.imageId) {
      _future = context.read<ImagesController>().thumbBytes(widget.imageId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: ColoredBox(
        color: AppColors.surface,
        child: FutureBuilder<Uint8List>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.hasData) {
              return Image.memory(
                snapshot.data!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                width: double.infinity,
                height: double.infinity,
              );
            }
            if (snapshot.hasError) {
              return const Center(
                child: Icon(Icons.broken_image_outlined, color: AppColors.muted),
              );
            }
            return const SizedBox.expand();
          },
        ),
      ),
    );
  }
}
