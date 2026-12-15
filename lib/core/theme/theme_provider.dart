import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  static const String _themeModeKey = 'theme_mode';
  static const String _themeVariantKey = 'theme_variant';
  ThemeMode _themeMode = ThemeMode.system;
  AppThemeVariant _themeVariant = AppThemeVariant.dark;
  SharedPreferences? _prefs;
  late final Future<void> _ready;

  ThemeMode get themeMode => _themeMode;
  AppThemeVariant get themeVariant => _themeVariant;
  Future<void> get ready => _ready;

  bool get isDarkMode =>
      _themeVariant != AppThemeVariant.light || _themeMode == ThemeMode.dark;

  ThemeProvider() {
    _ready = _loadTheme();
  }

  Future<void> _loadTheme() async {
    _prefs = await SharedPreferences.getInstance();
    final savedMode = _prefs?.getString(_themeModeKey);
    if (savedMode != null) {
      _themeMode = ThemeMode.values.firstWhere(
        (e) => e.toString() == savedMode,
        orElse: () => ThemeMode.system,
      );
    }
    final savedVariant = _prefs?.getString(_themeVariantKey);
    if (savedVariant != null) {
      _themeVariant = AppThemeVariant.values.firstWhere(
        (variant) => variant.name == savedVariant,
        orElse: () => AppThemeVariant.dark,
      );
    } else if (_themeMode == ThemeMode.light) {
      _themeVariant = AppThemeVariant.light;
    } else if (_themeMode == ThemeMode.dark) {
      _themeVariant = AppThemeVariant.dark;
    }
    if (_themeVariant == AppThemeVariant.charcoal &&
        _themeMode == ThemeMode.system) {
      _themeMode = ThemeMode.dark;
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _ready;
    _themeMode = mode;
    _themeVariant = switch (mode) {
      ThemeMode.light => AppThemeVariant.light,
      ThemeMode.dark =>
        _themeVariant == AppThemeVariant.charcoal
            ? AppThemeVariant.charcoal
            : AppThemeVariant.dark,
      ThemeMode.system => _themeVariant,
    };
    notifyListeners();
    await _prefs!.setString(_themeModeKey, mode.toString());
    await _prefs!.setString(_themeVariantKey, _themeVariant.name);
  }

  Future<void> setThemeVariant(AppThemeVariant variant) async {
    await _ready;
    _themeVariant = variant;
    _themeMode = variant.themeMode;
    notifyListeners();
    await _prefs!.setString(_themeVariantKey, variant.name);
    await _prefs!.setString(_themeModeKey, _themeMode.toString());
  }

  Future<void> toggleTheme() async {
    await setThemeVariant(
      _themeVariant == AppThemeVariant.light
          ? AppThemeVariant.dark
          : AppThemeVariant.light,
    );
  }
}
