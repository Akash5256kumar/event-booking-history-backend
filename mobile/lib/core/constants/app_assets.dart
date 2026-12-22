/// Bundled asset paths. Branding: replace `assets/images/logo.png` (keep the path)
/// or point [logo] at a new file registered in pubspec.yaml.
abstract final class AppAssets {
  static const String _images = 'assets/images';

  /// Tracely logo (ticket mark + wordmark) for light backgrounds.
  static const String logo = '$_images/logo.png';

  /// Tracely logo with a light wordmark for dark backgrounds.
  static const String logoDark = '$_images/logo_dark.png';
}
