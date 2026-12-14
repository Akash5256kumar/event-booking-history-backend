import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PreferencesStore {
  PreferencesStore(this._preferences);
  static const _theme = 'theme_mode';
  final SharedPreferences _preferences;

  ThemeMode get themeMode => ThemeMode.values.firstWhere(
    (mode) => mode.name == _preferences.getString(_theme),
    orElse: () => ThemeMode.system,
  );

  Future<void> setThemeMode(ThemeMode mode) async {
    await _preferences.setString(_theme, mode.name);
  }
}
