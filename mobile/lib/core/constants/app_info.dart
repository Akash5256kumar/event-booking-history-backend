import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// App version / platform info shown in settings and sent as request headers.
abstract final class AppInfo {
  static const String _definedVersion = String.fromEnvironment('APP_VERSION');

  static String _version = _definedVersion.isEmpty ? '0.0.0' : _definedVersion;
  static String _buildNumber = '';

  /// Version (from `--dart-define=APP_VERSION`, else pubspec via package_info_plus).
  static String get version => _version;

  /// Build number (empty when unknown).
  static String get buildNumber => _buildNumber;

  /// `android` / `ios` / other — sent as `X-Platform` and to `POST /devices`.
  static String get platform => switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => defaultTargetPlatform.name,
  };

  /// Reads the package version when APP_VERSION was not defined. Never throws.
  static Future<void> load() async {
    if (_definedVersion.isNotEmpty) return;
    try {
      final info = await PackageInfo.fromPlatform();
      _version = info.version;
      _buildNumber = info.buildNumber;
    } catch (_) {
      // Unit tests / unsupported platforms keep the fallback version.
    }
  }
}
