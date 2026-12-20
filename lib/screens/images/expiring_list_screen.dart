import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/images_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/expiry_widgets.dart';
import '../../widgets/vault_thumb.dart';
import 'image_viewer_screen.dart';

class ExpiringListScreen extends StatelessWidget {
  const ExpiringListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final images = context.watch<ImagesController>();
    final alerts = images.expiryAlerts;
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.navy,
        title: const Text('Expiring documents', style: AppText.title),
      ),
      body: alerts.isEmpty
          ? const EmptyState(
              icon: Icons.verified_rounded,
              title: 'All clear',
              message: 'No documents are expired or expiring soon.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: alerts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final image = alerts[index];
                return AppCard(
                  padding: const EdgeInsets.all(12),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ImageViewerScreen(imageId: image.id),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 56,
                        height: 56,
                        child: VaultThumb(imageId: image.id, radius: 10),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              image.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.title,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              image.expiresOn == null
                                  ? ''
                                  : formatDay(image.expiresOn!),
                              style: AppText.caption,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        expiryText(image, now),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: expiryColor(image.statusAt(now)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
