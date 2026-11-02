/// Decides whether the vault must be locked after the app was in the
/// background. Pure logic so it can be unit-tested.
class AutoLockPolicy {
  const AutoLockPolicy();

  bool shouldLock({
    required DateTime backgroundedAt,
    required DateTime now,
    required int autoLockSeconds,
  }) {
    if (autoLockSeconds <= 0) return true;
    final elapsed = now.difference(backgroundedAt);
    // A clock that moved backwards is treated as suspicious: lock.
    if (elapsed.isNegative) return true;
    return elapsed.inMilliseconds >= autoLockSeconds * 1000;
  }
}
