import 'package:flutter/foundation.dart';

/// Build-time configuration — `--dart-define` only (no .env files, no secrets).
///
/// ```
/// flutter run \
///   --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1 \
///   --dart-define=FIREBASE_ENABLED=true
/// ```
/// See `mobile/README.md` for every key.
abstract final class AppConfig {
  // --- raw dart-defines -----------------------------------------------------
  static const String _apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    // Live server. Local dev: --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
    defaultValue: 'https://event-booking.welovegoogle.ai/api/v1',
  );
  static const String _appName = String.fromEnvironment(
    'APP_NAME',
    defaultValue: 'Tracely',
  );
  static const bool _useMockApi = bool.fromEnvironment('USE_MOCK_API');
  static const bool _firebaseEnabled = bool.fromEnvironment(
    'FIREBASE_ENABLED',
    defaultValue: true,
  );
  static const bool _googleSignInEnabled = bool.fromEnvironment(
    'GOOGLE_SIGN_IN_ENABLED',
    defaultValue: true,
  );
  static const bool _googleReviewPending = bool.fromEnvironment(
    'GOOGLE_REVIEW_PENDING',
    defaultValue: true,
  );
  static const bool _appleSignInEnabled = bool.fromEnvironment(
    'APPLE_SIGN_IN_ENABLED',
  );

  /// OAuth *web* client id used as `serverClientId` so Google returns an
  /// `id_token` the backend can verify (POST /auth/social/google).
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '527549081819-o135eg5bg2elfphbju1pvh9d705ii0t7.apps.googleusercontent.com',
  );

  /// iOS OAuth client id (optional if `GIDClientID` is set in Info.plist).
  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
  );

  /// Optional explicit Firebase options (used instead of google-services files).
  static const String firebaseApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
  );
  static const String firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String firebaseMessagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static const String firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );
  static const String firebaseIosBundleId = String.fromEnvironment(
    'FIREBASE_IOS_BUNDLE_ID',
  );

  /// Custom URL scheme registered in AndroidManifest / Info.plist. The backend
  /// OAuth callback redirects to `bookinghub://oauth-complete?...` (CONTRACTS §4).
  static const String deepLinkScheme = 'bookinghub';

  // --- test overrides ---------------------------------------------------------
  static bool? _useMockApiOverride;
  static String? _apiBaseUrlOverride;
  static bool? _firebaseEnabledOverride;
  static bool? _googleOverride;
  static bool? _appleOverride;

  /// Overrides flags in tests. Call [resetOverrides] in tearDown.
  @visibleForTesting
  static void overrideForTesting({
    bool? useMockApi,
    String? apiBaseUrl,
    bool? firebaseEnabled,
    bool? googleSignInEnabled,
    bool? appleSignInEnabled,
  }) {
    _useMockApiOverride = useMockApi ?? _useMockApiOverride;
    _apiBaseUrlOverride = apiBaseUrl ?? _apiBaseUrlOverride;
    _firebaseEnabledOverride = firebaseEnabled ?? _firebaseEnabledOverride;
    _googleOverride = googleSignInEnabled ?? _googleOverride;
    _appleOverride = appleSignInEnabled ?? _appleOverride;
  }

  /// Clears every test override.
  @visibleForTesting
  static void resetOverrides() {
    _useMockApiOverride = null;
    _apiBaseUrlOverride = null;
    _firebaseEnabledOverride = null;
    _googleOverride = null;
    _appleOverride = null;
  }

  // --- public getters ---------------------------------------------------------

  /// Base URL including `/api/v1`, no trailing slash.
  static String get apiBaseUrl => _apiBaseUrlOverride ?? _apiBaseUrl;

  /// Display name (branding). Default "Tracely".
  static String get appName => _appName;

  /// When true, features register their Mock datasources (tests / UI dev ONLY).
  /// Production builds must leave this false — never ship static data as the backend.
  static bool get useMockApi => _useMockApiOverride ?? _useMockApi;

  /// Whether to initialize push when Firebase configuration is available.
  static bool get firebaseEnabled =>
      _firebaseEnabledOverride ?? _firebaseEnabled;

  /// Google Sign-In button is shown only when true (no dead buttons).
  static bool get googleSignInEnabled =>
      _googleOverride ?? _googleSignInEnabled;

  /// While Google has not finished verifying the OAuth app, Google shows an
  /// "unverified app" notice. When true, the app explains it before opening
  /// Google. Build with `--dart-define=GOOGLE_REVIEW_PENDING=false` once the
  /// verification is approved.
  static bool get googleReviewPending => _googleReviewPending;

  /// Apple Sign-In flag as configured.
  static bool get appleSignInEnabled => _appleOverride ?? _appleSignInEnabled;

  /// Apple Sign-In is offered only on iOS/macOS when enabled.
  static bool get appleSignInAvailable =>
      appleSignInEnabled &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  /// Whether explicit Firebase options were provided via dart-define.
  static bool get hasFirebaseOptions =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;
}
