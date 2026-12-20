import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/vault_image.dart';

/// Schedules system notifications for expiring documents.
///
/// Notification texts are deliberately generic (no file names): the phone's
/// lock screen must not reveal what is stored in the vault. Alerts are
/// scheduled while the vault is unlocked, so they still fire when it is locked.
class ExpiryNotifier {
  ExpiryNotifier({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'document_expiry',
      'Document expiry alerts',
      channelDescription: 'Reminds you before a stored document expires',
      importance: Importance.high,
      priority: Priority.high,
      visibility: NotificationVisibility.private,
    ),
  );

  Future<void> init() async {
    try {
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
      );
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Times (local, 09:00) at which alerts should fire for [image]:
  /// first when the alert window opens, then on the expiry day itself.
  static List<DateTime> alertTimes(VaultImage image, DateTime now) {
    final expiry = image.expiresOn;
    if (expiry == null) return const [];
    final expiryDay = DateTime(expiry.year, expiry.month, expiry.day, 9);
    final leadDay = expiryDay.subtract(Duration(days: image.alertDays));
    return [
      if (leadDay.isAfter(now)) leadDay,
      if (expiryDay.isAfter(now)) expiryDay,
    ];
  }

  /// Replaces all scheduled alerts with those for [images].
  Future<void> reschedule(List<VaultImage> images, {DateTime? now}) async {
    if (!_ready) return;
    final current = now ?? DateTime.now();
    try {
      await _plugin.cancelAll();
      var id = 1000;
      for (final image in images) {
        final expiry = image.expiresOn;
        if (expiry == null) continue;
        final expiryDay = DateTime(expiry.year, expiry.month, expiry.day, 9);
        for (final time in alertTimes(image, current)) {
          final onExpiryDay = time == expiryDay;
          await _plugin.zonedSchedule(
            id++,
            onExpiryDay ? 'A document expires today' : 'A document is expiring soon',
            'Open Secure Vault to review your documents.',
            tz.TZDateTime.from(time, tz.UTC),
            _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      }
    } catch (_) {
      // Notifications are best effort; in-app alerts still work.
    }
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}
