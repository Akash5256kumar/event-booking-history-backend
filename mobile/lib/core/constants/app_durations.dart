/// Every duration, timeout and debounce in one place.
abstract final class AppDurations {
  // Network.
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 30);
  static const Duration uploadTimeout = Duration(minutes: 2);

  // UX.
  static const Duration searchDebounce = Duration(milliseconds: 400);
  static const Duration snackBar = Duration(seconds: 3);
  static const Duration animationFast = Duration(milliseconds: 150);
  static const Duration animation = Duration(milliseconds: 250);
  static const Duration animationSlow = Duration(milliseconds: 400);
  static const Duration skeletonPulse = Duration(milliseconds: 1100);

  /// Minimum time the splash stays visible so it doesn't flash.
  static const Duration splashMinimum = Duration(milliseconds: 600);

  // Data freshness.
  /// Cached lists older than this are refreshed on open (online-only read cache).
  static const Duration cacheStaleAfter = Duration(minutes: 15);

  /// Poll interval while a manual account sync is running.
  static const Duration syncPollInterval = Duration(seconds: 5);

  /// Countdown before "resend code" is enabled on email verification.
  static const Duration otpResendCooldown = Duration(seconds: 60);

  // Mock layer (disabled in tests via MockLatency.enabled = false).
  static const Duration mockShort = Duration(milliseconds: 250);
  static const Duration mockLong = Duration(milliseconds: 700);
}
