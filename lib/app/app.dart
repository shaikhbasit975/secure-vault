import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/security/auto_lock_policy.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/app_info.dart';
import '../providers/auth_controller.dart';
import '../providers/cloud_controller.dart';
import '../providers/credentials_controller.dart';
import '../providers/images_controller.dart';
import '../providers/notes_controller.dart';
import '../providers/settings_controller.dart';
import '../services/backup_service.dart';
import '../services/clipboard_service.dart';
import '../services/data_wiper.dart';
import '../services/expiry_notifier.dart';
import '../services/expiry_scanner.dart';
import '../services/file_channel_service.dart';
import 'app_dependencies.dart';
import 'auth_gate.dart';

class VaultApp extends StatefulWidget {
  const VaultApp({super.key, required this.deps});

  final AppDependencies deps;

  @override
  State<VaultApp> createState() => _VaultAppState();
}

class _VaultAppState extends State<VaultApp> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _policy = const AutoLockPolicy();
  AuthStatus _lastStatus = AuthStatus.loading;
  DateTime? _backgroundedAt;
  Timer? _lockTimer;

  AppDependencies get _deps => widget.deps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _deps.auth.addListener(_onAuthChanged);
    unawaited(_deps.auth.init());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deps.auth.removeListener(_onAuthChanged);
    _lockTimer?.cancel();
    super.dispose();
  }

  void _onAuthChanged() {
    final status = _deps.auth.status;
    if (status == _lastStatus) return;
    final previous = _lastStatus;
    _lastStatus = status;

    if (status == AuthStatus.unlocked) {
      unawaited(_deps.notes.load());
      unawaited(_deps.credentials.load());
      unawaited(_deps.images.load());
    } else if (previous == AuthStatus.unlocked ||
        previous == AuthStatus.offerBiometric) {
      // Vault locked (or wiped): drop decrypted data and close any open
      // editor, dialog or sheet so nothing sensitive stays on screen.
      _deps.notes.clear();
      _deps.credentials.clear();
      _deps.images.clear();
      unawaited(_deps.clipboard.clearIfPending());
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
    if (status == AuthStatus.setupRequired) {
      unawaited(_deps.cloud.load());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _onBackground();
      case AppLifecycleState.resumed:
        _onResume();
      case AppLifecycleState.detached:
        _deps.auth.lock();
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _onBackground() {
    if (_deps.autoLockGuard.isSuspended || _backgroundedAt != null) return;
    _backgroundedAt = DateTime.now();
    final seconds = _deps.settings.autoLockSeconds;
    if (seconds <= 0) {
      _deps.auth.lock();
      return;
    }
    _lockTimer?.cancel();
    _lockTimer = Timer(Duration(seconds: seconds), _deps.auth.lock);
  }

  void _onResume() {
    _lockTimer?.cancel();
    final since = _backgroundedAt;
    _backgroundedAt = null;
    if (since == null) return;
    final shouldLock = _policy.shouldLock(
      backgroundedAt: since,
      now: DateTime.now(),
      autoLockSeconds: _deps.settings.autoLockSeconds,
    );
    if (shouldLock) _deps.auth.lock();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>.value(value: _deps.auth),
        ChangeNotifierProvider<SettingsController>.value(value: _deps.settings),
        ChangeNotifierProvider<NotesController>.value(value: _deps.notes),
        ChangeNotifierProvider<CredentialsController>.value(value: _deps.credentials),
        ChangeNotifierProvider<ImagesController>.value(value: _deps.images),
        ChangeNotifierProvider<CloudController>.value(value: _deps.cloud),
        Provider<ExpiryNotifier>.value(value: _deps.expiryNotifier),
        Provider<ExpiryScanner>.value(value: _deps.expiryScanner),
        Provider<BackupService>.value(value: _deps.backup),
        Provider<ClipboardService>.value(value: _deps.clipboard),
        Provider<FileChannelService>.value(value: _deps.files),
        Provider<DataWiper>.value(value: _deps.wiper),
      ],
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: AppInfo.name,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        themeMode: ThemeMode.light,
        home: const AuthGate(),
      ),
    );
  }
}
