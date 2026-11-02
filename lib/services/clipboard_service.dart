import 'dart:async';

import 'package:flutter/services.dart';

/// Copies sensitive text and clears the clipboard again after a delay.
class ClipboardService {
  Timer? _timer;
  String? _lastCopied;

  Future<void> copy(String text, {required int clearAfterSeconds}) async {
    await Clipboard.setData(ClipboardData(text: text));
    _lastCopied = text;
    _timer?.cancel();
    if (clearAfterSeconds > 0) {
      _timer = Timer(Duration(seconds: clearAfterSeconds), _clear);
    }
  }

  /// Called when the vault locks: clears immediately if a copy is pending.
  Future<void> clearIfPending() async {
    if (_timer?.isActive ?? false) await _clear();
  }

  Future<void> _clear() async {
    _timer?.cancel();
    _timer = null;
    final copied = _lastCopied;
    _lastCopied = null;
    try {
      final current = await Clipboard.getData(Clipboard.kTextPlain);
      final text = current?.text;
      // Do not wipe something the user copied from another app in the meantime.
      if (text != null && text.isNotEmpty && text != copied) return;
      await Clipboard.setData(const ClipboardData(text: ''));
    } catch (_) {
      // Clipboard may be unreadable in the background; clearing is best effort.
    }
  }
}
