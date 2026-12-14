/// Bundled asset paths. Branding: replace `assets/images/logo.png` (keep the path)
/// or point [logo] at a new file registered in pubspec.yaml.
abstract final class AppAssets {
  static const String _images = 'assets/images';

  /// App logo (splash, auth header, about).
  static const String logo = '$_images/logo.png';
}
