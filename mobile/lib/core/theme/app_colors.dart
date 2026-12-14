import 'package:flutter/material.dart';

/// Raw brand colour tokens. Widgets should prefer `Theme.of(context).colorScheme`
/// or [AppPalette] (via `context.palette`) so light and dark both work.
///
/// Branding: change these values to re-skin the app (Spec: branding configurable).
abstract final class AppColors {
  // Brand — deep indigo primary, warm amber accent.
  static const Color indigo900 = Color(0xFF1E1B4B);
  static const Color indigo700 = Color(0xFF3730A3);
  static const Color indigo600 = Color(0xFF4338CA);
  static const Color indigo500 = Color(0xFF6366F1);
  static const Color indigo300 = Color(0xFFA5B4FC);
  static const Color indigo100 = Color(0xFFE0E7FF);
  static const Color indigo50 = Color(0xFFEEF2FF);
  static const Color amber600 = Color(0xFFD97706);
  static const Color amber500 = Color(0xFFF59E0B);
  static const Color amber300 = Color(0xFFFCD34D);
  static const Color amber100 = Color(0xFFFEF3C7);

  // Neutrals (slate).
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate300 = Color(0xFFCBD5E1);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate850 = Color(0xFF172033);
  static const Color slate900 = Color(0xFF0F172A);
  static const Color slate950 = Color(0xFF0B1120);

  // Semantic hues.
  static const Color blue600 = Color(0xFF2563EB);
  static const Color blue400 = Color(0xFF60A5FA);
  static const Color blue100 = Color(0xFFDBEAFE);
  static const Color green600 = Color(0xFF16A34A);
  static const Color green400 = Color(0xFF4ADE80);
  static const Color green100 = Color(0xFFDCFCE7);
  static const Color orange600 = Color(0xFFEA580C);
  static const Color orange400 = Color(0xFFFB923C);
  static const Color orange100 = Color(0xFFFFEDD5);
  static const Color red600 = Color(0xFFDC2626);
  static const Color red400 = Color(0xFFF87171);
  static const Color red100 = Color(0xFFFEE2E2);
  static const Color teal600 = Color(0xFF0D9488);
  static const Color teal400 = Color(0xFF2DD4BF);
  static const Color teal100 = Color(0xFFCCFBF1);
  static const Color violet600 = Color(0xFF7C3AED);
  static const Color violet400 = Color(0xFFA78BFA);
  static const Color violet100 = Color(0xFFEDE9FE);
  static const Color pink600 = Color(0xFFDB2777);
  static const Color pink400 = Color(0xFFF472B6);
  static const Color pink100 = Color(0xFFFCE7F3);

  // Third-party brand marks (provider badges only).
  static const Color gmailRed = Color(0xFFEA4335);
  static const Color outlookBlue = Color(0xFF0078D4);
  static const Color googleBlue = Color(0xFF4285F4);

  /// Brand gradient — splash / success screens only (guide §9.1).
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [indigo900, indigo600, indigo500],
  );

  /// Scrim behind overlays (LoadingOverlay).
  static const Color scrim = Color(0x66000000);
}

/// Fixed status tone palette (guide §9.1).
enum StatusTone { info, attention, warning, danger, success, neutral }

/// A foreground/background pair for chips, badges and markers.
typedef ToneColors = ({Color background, Color foreground});

/// Semantic colours that `ColorScheme` does not cover: status tones, booking
/// timeline tones, calendar markers. One instance per brightness.
///
/// Access with `context.palette` (see `core/utils/context_extensions.dart`).
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  /// Creates a palette.
  const AppPalette({
    required this.info,
    required this.attention,
    required this.warning,
    required this.danger,
    required this.success,
    required this.neutral,
    required this.timelineUpcoming,
    required this.timelineLive,
    required this.timelinePast,
    required this.timelineCancelled,
    required this.timelineUnscheduled,
    required this.markerBooking,
    required this.markerEvent,
    required this.markerCalendarEntry,
    required this.skeletonBase,
    required this.skeletonHighlight,
    required this.cardBorder,
    required this.mutedText,
  });

  /// Status tones.
  final ToneColors info, attention, warning, danger, success, neutral;

  /// Booking timeline tones (Spec §14: upcoming / live / past / cancelled).
  final ToneColors timelineUpcoming, timelineLive, timelinePast, timelineCancelled, timelineUnscheduled;

  /// Calendar markers — bookings and public events must be visually distinct (Spec §17).
  final Color markerBooking, markerEvent, markerCalendarEntry;

  /// Skeleton shimmer colours.
  final Color skeletonBase, skeletonHighlight;

  /// Hairline border on cards.
  final Color cardBorder;

  /// Secondary text.
  final Color mutedText;

  /// Light palette.
  static const AppPalette light = AppPalette(
    info: (background: AppColors.blue100, foreground: AppColors.blue600),
    attention: (background: AppColors.violet100, foreground: AppColors.violet600),
    warning: (background: AppColors.orange100, foreground: AppColors.orange600),
    danger: (background: AppColors.red100, foreground: AppColors.red600),
    success: (background: AppColors.green100, foreground: AppColors.green600),
    neutral: (background: AppColors.slate100, foreground: AppColors.slate600),
    timelineUpcoming: (background: AppColors.indigo100, foreground: AppColors.indigo700),
    timelineLive: (background: AppColors.green100, foreground: AppColors.green600),
    timelinePast: (background: AppColors.slate100, foreground: AppColors.slate600),
    timelineCancelled: (background: AppColors.red100, foreground: AppColors.red600),
    timelineUnscheduled: (background: AppColors.amber100, foreground: AppColors.amber600),
    markerBooking: AppColors.indigo600,
    markerEvent: AppColors.amber500,
    markerCalendarEntry: AppColors.teal600,
    skeletonBase: AppColors.slate200,
    skeletonHighlight: AppColors.slate100,
    cardBorder: AppColors.slate200,
    mutedText: AppColors.slate500,
  );

  /// Dark palette.
  static const AppPalette dark = AppPalette(
    info: (background: Color(0xFF172554), foreground: AppColors.blue400),
    attention: (background: Color(0xFF2E1065), foreground: AppColors.violet400),
    warning: (background: Color(0xFF431407), foreground: AppColors.orange400),
    danger: (background: Color(0xFF450A0A), foreground: AppColors.red400),
    success: (background: Color(0xFF052E16), foreground: AppColors.green400),
    neutral: (background: AppColors.slate800, foreground: AppColors.slate300),
    timelineUpcoming: (background: Color(0xFF1E1B4B), foreground: AppColors.indigo300),
    timelineLive: (background: Color(0xFF052E16), foreground: AppColors.green400),
    timelinePast: (background: AppColors.slate800, foreground: AppColors.slate400),
    timelineCancelled: (background: Color(0xFF450A0A), foreground: AppColors.red400),
    timelineUnscheduled: (background: Color(0xFF451A03), foreground: AppColors.amber300),
    markerBooking: AppColors.indigo300,
    markerEvent: AppColors.amber300,
    markerCalendarEntry: AppColors.teal400,
    skeletonBase: AppColors.slate800,
    skeletonHighlight: AppColors.slate700,
    cardBorder: AppColors.slate800,
    mutedText: AppColors.slate400,
  );

  /// Colours for a [StatusTone].
  ToneColors tone(StatusTone tone) => switch (tone) {
    StatusTone.info => info,
    StatusTone.attention => attention,
    StatusTone.warning => warning,
    StatusTone.danger => danger,
    StatusTone.success => success,
    StatusTone.neutral => neutral,
  };

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) =>
      other is AppPalette && t >= 0.5 ? other : this;
}
