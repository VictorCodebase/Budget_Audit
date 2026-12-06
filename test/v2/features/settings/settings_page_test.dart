import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:budget_audit/core/theme/theme_provider.dart';
import 'package:budget_audit/core/theme/app_theme.dart';
import 'package:budget_audit/v2/app/v2_store.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:budget_audit/v2/features/settings/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);

  testWidgets('settings can switch the app to dark mode', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final themeProvider = ThemeProvider();
    await themeProvider.ready;
    final database = AppDatabase();
    final store = V2Store(
      database,
      insightTemplates: InsightTemplatePack.decode(
        File('assets/copy/insights.en.json').readAsStringSync(),
      ),
    );
    addTearDown(themeProvider.dispose);
    addTearDown(store.close);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: themeProvider,
        child: Consumer<ThemeProvider>(
          builder: (context, theme, _) => MaterialApp(
            theme: V2Theme.light(),
            darkTheme: V2Theme.dark(),
            themeMode: theme.themeMode,
            home: Scaffold(body: V2SettingsPage(store: store)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byType(DropdownButtonFormField<AppThemeVariant>).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();

    expect(themeProvider.themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.text('Appearance'))).brightness,
      Brightness.dark,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('theme_mode'),
      ThemeMode.dark.toString(),
    );
  });
}
