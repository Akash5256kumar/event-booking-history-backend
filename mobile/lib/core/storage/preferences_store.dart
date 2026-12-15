import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PreferencesStore {
  PreferencesStore(this._preferences);
  static const _theme = 'theme_mode';
  static const _introSeen = 'intro_seen';
  final SharedPreferences _preferences;

  ThemeMode get themeMode => ThemeMode.values.firstWhere(
    (mode) => mode.name == _preferences.getString(_theme),
    orElse: () => ThemeMode.system,
  );

  Future<void> setThemeMode(ThemeMode mode) async {
    await _preferences.setString(_theme, mode.name);
  }

  /// Whether the first-launch intro carousel has been shown.
  bool get introSeen => _preferences.getBool(_introSeen) ?? false;

  Future<void> markIntroSeen() async {
    await _preferences.setBool(_introSeen, true);
  }
}
