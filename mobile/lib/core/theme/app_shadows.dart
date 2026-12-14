import 'package:flutter/widgets.dart';

/// Elevation shadows (light theme; dark theme relies on surface tint + borders).
abstract final class AppShadows {
  static const List<BoxShadow> none = [];

  /// Resting cards.
  static const List<BoxShadow> level1 = [
    BoxShadow(color: Color(0x0F0F172A), blurRadius: 8, offset: Offset(0, 2)),
  ];

  /// Raised elements (sheets, floating buttons).
  static const List<BoxShadow> level2 = [
    BoxShadow(color: Color(0x1A0F172A), blurRadius: 20, offset: Offset(0, 8)),
  ];

  /// Shadows for [brightness] — dark surfaces use none.
  static List<BoxShadow> card(Brightness brightness) =>
      brightness == Brightness.dark ? none : level1;
}
