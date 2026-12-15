import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

/// Light and dark Material 3 themes built from the same token set.
abstract final class AppTheme {
  static final ColorScheme _lightScheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFFD84800),
        brightness: Brightness.light,
      ).copyWith(
        primary: const Color(0xFFD84800),
        onPrimary: AppColors.white,
        primaryContainer: const Color(0xFFFFEDD8),
        onPrimaryContainer: const Color(0xFF4C2109),
        secondary: const Color(0xFFB94B32),
        onSecondary: AppColors.white,
        secondaryContainer: const Color(0xFFFFE7DC),
        onSecondaryContainer: AppColors.slate900,
        tertiary: const Color(0xFF08796D),
        error: AppColors.red600,
        onError: AppColors.white,
        surface: AppColors.white,
        onSurface: AppColors.slate900,
        onSurfaceVariant: AppColors.slate500,
        surfaceContainerLowest: AppColors.white,
        surfaceContainerLow: AppColors.slate50,
        surfaceContainer: AppColors.slate100,
        surfaceContainerHigh: AppColors.slate100,
        surfaceContainerHighest: AppColors.slate200,
        outline: AppColors.slate300,
        outlineVariant: AppColors.slate200,
      );

  static final ColorScheme _darkScheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFFD84800),
        brightness: Brightness.dark,
      ).copyWith(
        primary: const Color(0xFFFFB77E),
        onPrimary: const Color(0xFF371600),
        primaryContainer: const Color(0xFF532900),
        onPrimaryContainer: AppColors.indigo50,
        secondary: AppColors.amber300,
        onSecondary: AppColors.slate900,
        secondaryContainer: const Color(0xFF451A03),
        onSecondaryContainer: AppColors.amber100,
        tertiary: const Color(0xFF62D6C3),
        error: AppColors.red400,
        onError: AppColors.slate900,
        surface: AppColors.slate900,
        onSurface: AppColors.slate50,
        onSurfaceVariant: AppColors.slate400,
        surfaceContainerLowest: AppColors.slate950,
        surfaceContainerLow: AppColors.slate850,
        surfaceContainer: AppColors.slate850,
        surfaceContainerHigh: AppColors.slate800,
        surfaceContainerHighest: AppColors.slate700,
        outline: AppColors.slate600,
        outlineVariant: AppColors.slate800,
      );

  /// Light theme.
  static final ThemeData light = _build(
    _lightScheme,
    AppPalette.light,
    const Color(0xFFFAF9F9),
  );

  /// Dark theme.
  static final ThemeData dark = _build(
    _darkScheme,
    AppPalette.dark,
    AppColors.slate950,
  );

  static ThemeData _build(
    ColorScheme scheme,
    AppPalette palette,
    Color scaffold,
  ) {
    final textTheme = AppTypography.textTheme(
      scheme.onSurface,
      palette.mutedText,
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.input),
      borderSide: BorderSide(
        color: scheme.outlineVariant,
        width: AppSizes.borderWidth,
      ),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.button),
    );
    const buttonSize = Size(AppSizes.minTapTarget, AppSizes.buttonHeight);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: scheme.brightness,
      scaffoldBackgroundColor: scaffold,
      fontFamily: AppTypography.fontFamily,
      textTheme: textTheme,
      iconTheme: const IconThemeData(size: AppSizes.iconLg),
      extensions: [palette],
      appBarTheme: AppBarTheme(
        backgroundColor: scaffold,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        toolbarHeight: 64,
        iconTheme: IconThemeData(
          size: AppSizes.iconLg,
          color: scheme.onSurface,
        ),
        actionsIconTheme: IconThemeData(
          size: AppSizes.iconLg,
          color: scheme.onSurface,
        ),
        titleTextStyle: AppTypography.titleSmall.copyWith(
          color: scheme.onSurface,
        ),
      ),
      // Soft, slightly warm lift on every card; dark mode stays flat.
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: scheme.brightness == Brightness.light ? 3 : 1,
        shadowColor: scheme.brightness == Brightness.light
            ? const Color(0x2E2A1A14)
            : Colors.black,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(color: palette.cardBorder.withValues(alpha: .6)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
          textStyle: AppTypography.label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
          textStyle: AppTypography.label,
          side: BorderSide(color: scheme.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
          shape: buttonShape,
          textStyle: AppTypography.label,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x4,
          vertical: AppSpacing.x3,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(
            color: scheme.primary,
            width: AppSizes.focusBorderWidth,
          ),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(
            color: scheme.error,
            width: AppSizes.focusBorderWidth,
          ),
        ),
        hintStyle: AppTypography.body.copyWith(color: palette.mutedText),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        helperStyle: AppTypography.caption.copyWith(color: palette.mutedText),
        errorStyle: AppTypography.caption.copyWith(color: scheme.error),
        errorMaxLines: 3,
        helperMaxLines: 3,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.chip),
        ),
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: WidgetStateTextStyle.resolveWith(
          (states) => AppTypography.labelSmall.copyWith(
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimary
                : scheme.onSurface,
          ),
        ),
        selectedColor: scheme.primary,
        backgroundColor: scheme.surfaceContainerLow,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 27,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurface,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => AppTypography.labelSmall.copyWith(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurface,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.dialog),
        ),
        titleTextStyle: AppTypography.titleSmall.copyWith(
          color: scheme.onSurface,
        ),
        contentTextStyle: AppTypography.body.copyWith(color: scheme.onSurface),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: AppSizes.divider,
        space: AppSizes.divider,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: palette.mutedText,
        indicatorColor: scheme.primary,
        labelStyle: AppTypography.label,
        unselectedLabelStyle: AppTypography.label,
        dividerColor: scheme.outlineVariant,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          textStyle: AppTypography.labelSmall,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.button),
          ),
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}
