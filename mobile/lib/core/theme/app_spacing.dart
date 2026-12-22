import 'package:flutter/widgets.dart';

/// 8-pt spacing scale (with 4-pt half steps).
abstract final class AppSpacing {
  static const double x0_5 = 2.0;
  static const double x1 = 4.0;
  static const double x2 = 8.0;
  static const double x3 = 12.0;
  static const double x4 = 16.0;
  static const double x5 = 20.0;
  static const double x6 = 24.0;
  static const double x8 = 32.0;
  static const double x10 = 40.0;
  static const double x12 = 48.0;
  static const double x16 = 64.0;

  /// Horizontal page margin.
  static const double screenMargin = 16.0;

  /// Gap between stacked cards in a list.
  static const double listGap = 12.0;

  /// Standard page padding.
  static const EdgeInsets screen = EdgeInsets.symmetric(
    horizontal: screenMargin,
    vertical: x4,
  );

  /// Card inner padding.
  static const EdgeInsets card = EdgeInsets.all(x4);
}

/// Corner radii.
abstract final class AppRadii {
  static const double input = 12.0;
  static const double button = 12.0;
  static const double card = 16.0;
  static const double sheet = 20.0;
  static const double dialog = 20.0;
  static const double chip = 999.0;
  static const double image = 12.0;
  static const double small = 6.0;
  static const double badge = 10.0;
}

/// Fixed sizes (icons, tap targets, component heights).
abstract final class AppSizes {
  static const double minTapTarget = 44.0;
  static const double buttonHeight = 56.0;
  static const double inputHeight = 52.0;
  static const double iconXs = 14.0;
  static const double iconSm = 16.0;
  static const double iconMd = 20.0;
  static const double iconLg = 26.0;
  static const double iconXl = 32.0;
  static const double iconHero = 56.0;
  static const double avatarSm = 32.0;
  static const double avatarMd = 44.0;
  static const double avatarLg = 72.0;
  static const double providerLogo = 40.0;
  static const double splashLogo = 96.0;
  static const double progressSegmentHeight = 4.0;
  static const double markerDot = 6.0;
  static const double eventImageHeight = 140.0;
  static const double bookingLeadingBox = 44.0;
  static const double skeletonLine = 14.0;
  static const double skeletonCard = 96.0;
  static const double divider = 1.0;
  static const double borderWidth = 1.0;
  static const double focusBorderWidth = 1.5;
  static const double spinnerStroke = 2.0;
  static const double spinner = 20.0;
  static const double offlineBarHeight = 32.0;
  static const double emptyStateMaxWidth = 320.0;
  static const double sheetHandleWidth = 40.0;
  static const double sheetHandleHeight = 4.0;

  /// Content is centred and constrained to this width on tablets.
  static const double maxContentWidth = 600.0;
}
