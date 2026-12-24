import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/security/secure_store.dart';
import '../models/app_settings.dart';

class SettingsController extends ChangeNotifier {
  SettingsController(this._store);

  static const _key = 'vault.settings';
  final SecureStore _store;
  AppSettings _settings = const AppSettings();

  AppSettings get value => _settings;
  int get autoLockSeconds => _settings.autoLockSeconds;
  int get clipboardClearSeconds => _settings.clipboardClearSeconds;
  bool get biometricEnabled => _settings.biometricEnabled;
  bool get scanEnhance => _settings.scanEnhance;

  Future<void> load() async {
    try {
      final raw = await _store.read(_key);
      if (raw != null) {
        _settings = AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (_) {
      _settings = const AppSettings();
    }
    notifyListeners();
  }

  Future<void> setAutoLockSeconds(int seconds) =>
      _save(_settings.copyWith(autoLockSeconds: seconds));

  Future<void> setClipboardClearSeconds(int seconds) =>
      _save(_settings.copyWith(clipboardClearSeconds: seconds));

  Future<void> setBiometricEnabled(bool enabled) =>
      _save(_settings.copyWith(biometricEnabled: enabled));

  Future<void> setScanEnhance(bool enabled) =>
      _save(_settings.copyWith(scanEnhance: enabled));

  Future<void> reset() async {
    _settings = const AppSettings();
    notifyListeners();
    await _store.delete(_key);
  }

  Future<void> _save(AppSettings next) async {
    _settings = next;
    notifyListeners();
    await _store.write(_key, jsonEncode(next.toJson()));
  }
}
