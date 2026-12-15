/// Bundled asset paths. Branding: replace `assets/images/logo.png` (keep the path)
/// or point [logo] at a new file registered in pubspec.yaml.
abstract final class AppAssets {
  static const String _images = 'assets/images';

  /// Original SolutionBowl logo for the Home header.
  static const String logo = '$_images/logo.png';
}
