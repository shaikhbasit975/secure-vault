import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/images_controller.dart';

/// Result of the folder picker. [id] is null for the top level.
class FolderChoice {
  const FolderChoice(this.id);
  final String? id;
}

/// Lets the user choose a destination folder. Returns null when cancelled.
Future<FolderChoice?> showFolderPicker(
  BuildContext context,
  ImagesController images, {
  String title = 'Move to',
  String? currentFolderId,
}) {
  final entries = <(String? id, String name, int depth)>[(null, 'All images (top level)', 0)];
  void walk(String? parent, int depth) {
    for (final folder in images.childrenOf(parent)) {
      entries.add((folder.id, folder.name, depth + 1));
      walk(folder.id, depth + 1);
    }
  }

  walk(null, 0);

  return showModalBottomSheet<FolderChoice>(
    context: context,
    backgroundColor: Colors.white,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(title, style: AppText.h2),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final (id, name, depth) in entries)
                    ListTile(
                      contentPadding: EdgeInsets.fromLTRB(24 + depth * 18.0, 0, 24, 0),
                      leading: Icon(
                        id == null ? Icons.home_outlined : Icons.folder_rounded,
                        color: AppColors.primary,
                      ),
                      title: Text(name, style: AppText.body),
                      trailing: id == currentFolderId
                          ? const Icon(Icons.check_rounded, color: AppColors.primary)
                          : null,
                      onTap: () => Navigator.pop(ctx, FolderChoice(id)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}
