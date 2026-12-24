import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/models/app_settings.dart';
import 'package:secure_vault/providers/settings_controller.dart';

import 'helpers/fakes.dart';

void main() {
  test('scan enhancement is OFF by default', () {
    expect(const AppSettings().scanEnhance, isFalse);
    expect(AppSettings.fromJson(const <String, dynamic>{}).scanEnhance, isFalse);
  });

  test('scan enhancement survives json and old saved settings', () {
    final on = AppSettings.fromJson(const AppSettings(scanEnhance: true).toJson());
    expect(on.scanEnhance, isTrue);
    // Settings saved by an older app version have no such key.
    final old = AppSettings.fromJson(const {'autoLockSeconds': 30, 'clipboardClearSeconds': 15});
    expect(old.scanEnhance, isFalse);
    expect(old.autoLockSeconds, 30);
  });

  test('the controller stores the choice', () async {
    final store = MemorySecureStore();
    final controller = SettingsController(store);
    expect(controller.scanEnhance, isFalse);
    await controller.setScanEnhance(true);
    expect(controller.scanEnhance, isTrue);

    final reloaded = SettingsController(store);
    await reloaded.load();
    expect(reloaded.scanEnhance, isTrue);
    controller.dispose();
    reloaded.dispose();
  });
}
