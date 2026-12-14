import 'package:flutter/material.dart';

import '../storage/preferences_store.dart';

/// Light / dark / system theme selection, persisted in [PreferencesStore].
///
/// `App` listens to it; the settings feature calls [setMode].
class ThemeModeController extends ValueNotifier<ThemeMode> {
  /// Creates the controller with the persisted mode.
  ThemeModeController(this._prefs) : super(_prefs.themeMode);

  final PreferencesStore _prefs;

  /// Changes and persists the theme mode.
  Future<void> setMode(ThemeMode mode) async {
    value = mode;
    await _prefs.setThemeMode(mode);
  }
}
