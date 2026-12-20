import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../models/vault_image.dart';
import '../providers/images_controller.dart';
import '../screens/images/expiring_list_screen.dart';

String expiryText(VaultImage image, DateTime now) {
  final left = image.daysLeft(now);
  if (left == null) return 'No expiry date';
  if (left < 0) return 'Expired ${-left} day${-left == 1 ? '' : 's'} ago';
  if (left == 0) return 'Expires today';
  return 'Expires in $left day${left == 1 ? '' : 's'}';
}

Color expiryColor(ExpiryStatus status) {
  switch (status) {
    case ExpiryStatus.expired:
      return AppColors.danger;
    case ExpiryStatus.soon:
      return const Color(0xFFB26A00);
    case ExpiryStatus.ok:
      return AppColors.success;
    case ExpiryStatus.none:
      return AppColors.muted;
  }
}

Color expirySoftColor(ExpiryStatus status) {
  switch (status) {
    case ExpiryStatus.expired:
      return AppColors.dangerSoft;
    case ExpiryStatus.soon:
      return const Color(0xFFFFF3DC);
    case ExpiryStatus.ok:
      return AppColors.successSoft;
    case ExpiryStatus.none:
      return AppColors.surface;
  }
}

class ExpiryChip extends StatelessWidget {
  const ExpiryChip({super.key, required this.image, this.compact = false});

  final VaultImage image;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final status = image.statusAt(DateTime.now());
    if (status == ExpiryStatus.none) return const SizedBox.shrink();
    final text = compact
        ? (status == ExpiryStatus.expired ? 'Expired' : '${image.daysLeft(DateTime.now())}d')
        : expiryText(image, DateTime.now());
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: compact ? 2 : 4),
      decoration: BoxDecoration(
        color: expirySoftColor(status),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: compact ? 10.5 : 12,
          fontWeight: FontWeight.w700,
          color: expiryColor(status),
        ),
      ),
    );
  }
}

/// Banner shown when documents are expired or about to expire.
class ExpiryAlertCard extends StatelessWidget {
  const ExpiryAlertCard({super.key});

  @override
  Widget build(BuildContext context) {
    final images = context.watch<ImagesController>();
    final alerts = images.expiryAlerts;
    if (alerts.isEmpty) return const SizedBox.shrink();
    final expired = images.expiredCount;
    final status = expired > 0 ? ExpiryStatus.expired : ExpiryStatus.soon;
    final soon = alerts.length - expired;
    final parts = <String>[
      if (expired > 0) '$expired expired',
      if (soon > 0) '$soon expiring soon',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: expirySoftColor(status),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ExpiringListScreen()),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.event_busy_rounded, color: expiryColor(status)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Documents need attention',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: expiryColor(status),
                        ),
                      ),
                      Text(parts.join(' \u00b7 '), style: AppText.caption),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: expiryColor(status)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
