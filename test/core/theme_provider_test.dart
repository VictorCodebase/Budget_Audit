import 'package:budget_audit/core/theme/theme_provider.dart';
import 'package:budget_audit/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('loads and persists the selected theme mode', () async {
    SharedPreferences.setMockInitialValues({
      'theme_mode': ThemeMode.dark.toString(),
    });
    final provider = ThemeProvider();
    addTearDown(provider.dispose);

    await provider.ready;
    expect(provider.themeMode, ThemeMode.dark);
    expect(provider.isDarkMode, isTrue);

    await provider.setThemeMode(ThemeMode.light);
    expect(provider.themeMode, ThemeMode.light);
    expect(provider.isDarkMode, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getString('theme_mode'),
      ThemeMode.light.toString(),
    );
  });

  test('loads and persists the charcoal theme variant', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);

    await provider.setThemeVariant(AppThemeVariant.charcoal);

    expect(provider.themeVariant, AppThemeVariant.charcoal);
    expect(provider.themeMode, ThemeMode.dark);
    expect(provider.isDarkMode, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getString('theme_variant'),
      'charcoal',
    );
  });
}
