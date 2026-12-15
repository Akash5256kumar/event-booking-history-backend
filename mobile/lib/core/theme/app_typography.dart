import 'package:flutter/material.dart';

/// Type scale. Colours come from the theme, never from these styles.
///
/// Uses the platform font (SF Pro / Roboto) — swap [fontFamily] to brand the app.
abstract final class AppTypography {
  /// Brand font family; null = platform default.
  static const String? fontFamily = null;

  static const TextStyle display = TextStyle(
    fontSize: 36,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.0,
  );
  static const TextStyle headline = TextStyle(
    fontSize: 28,
    height: 1.2,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.6,
  );
  static const TextStyle title = TextStyle(
    fontSize: 22,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
  );
  static const TextStyle titleSmall = TextStyle(
    fontSize: 19,
    height: 1.25,
    fontWeight: FontWeight.w700,
  );
  static const TextStyle body = TextStyle(
    fontSize: 16,
    height: 1.45,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle bodyStrong = TextStyle(
    fontSize: 16,
    height: 1.45,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle bodySmall = TextStyle(
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle label = TextStyle(
    fontSize: 15,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
  );
  static const TextStyle labelSmall = TextStyle(
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
  );
  static const TextStyle caption = TextStyle(
    fontSize: 13,
    height: 1.35,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle overline = TextStyle(
    fontSize: 12,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
  );

  /// Tabular figures for amounts, times and reference numbers (guide §9.1).
  static TextStyle tabular(TextStyle style) =>
      style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// Material text theme built from the scale.
  static TextTheme textTheme(Color onSurface, Color muted) => TextTheme(
    displayLarge: display.copyWith(color: onSurface),
    displayMedium: display.copyWith(color: onSurface),
    displaySmall: headline.copyWith(color: onSurface),
    headlineLarge: headline.copyWith(color: onSurface),
    headlineMedium: headline.copyWith(color: onSurface),
    headlineSmall: title.copyWith(color: onSurface),
    titleLarge: title.copyWith(color: onSurface),
    titleMedium: titleSmall.copyWith(color: onSurface),
    titleSmall: label.copyWith(color: onSurface),
    bodyLarge: body.copyWith(color: onSurface),
    bodyMedium: body.copyWith(color: onSurface),
    bodySmall: bodySmall.copyWith(color: muted),
    labelLarge: label.copyWith(color: onSurface),
    labelMedium: labelSmall.copyWith(color: onSurface),
    labelSmall: caption.copyWith(color: muted),
  ).apply(fontFamily: fontFamily);
}
