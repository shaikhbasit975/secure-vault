/// Temporarily suspends background auto-lock while the app deliberately hands
/// control to a system UI (biometric prompt, file picker). Without this, an
/// "immediately" auto-lock would lock the vault in the middle of an export.
class AutoLockGuard {
  int _depth = 0;

  bool get isSuspended => _depth > 0;

  Future<T> runSuspended<T>(Future<T> Function() action) async {
    _depth++;
    try {
      return await action();
    } finally {
      _depth--;
    }
  }
}
