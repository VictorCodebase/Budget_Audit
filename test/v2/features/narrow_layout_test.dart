import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:budget_audit/v2/app/v2_store.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:budget_audit/v2/features/budget/budget_page.dart';
import 'package:budget_audit/v2/features/categories/categories_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);

  testWidgets('category editor scrolls above a narrow-screen keyboard', (
    tester,
  ) async {
    _setNarrowView(tester);
    final store = _newStore();
    addTearDown(store.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: Scaffold(body: V2CategoriesPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New category').first);
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();

    final saveButton = find.text('Save category');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(saveButton, findsOneWidget);
    expect(tester.getRect(saveButton).bottom, lessThanOrEqualTo(308));
  });

  testWidgets('new groups can be created from the categories page', (
    tester,
  ) async {
    _setNarrowView(tester);
    final store = _newStore();
    addTearDown(store.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: Scaffold(body: V2CategoriesPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'New group'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Transport');
    await tester.tap(find.text('Create group'));
    await tester.pumpAndSettle();

    final groups = await tester.runAsync(store.groups);
    expect(groups?.map((group) => group.name), ['Transport']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('category lists are sorted case-insensitively', (tester) async {
    final store = _newStore();
    addTearDown(store.close);
    await tester.runAsync(() async {
      await store.saveCategory(
        name: 'zebra',
        color: '#123456',
        isSaving: false,
      );
      await store.saveCategory(
        name: 'Banana',
        color: '#123456',
        isSaving: false,
      );
      await store.saveCategory(
        name: 'apple',
        color: '#123456',
        isSaving: false,
      );
    });

    final categories = await tester.runAsync(store.categories);
    expect(categories?.map((category) => category.name), [
      'apple',
      'Banana',
      'zebra',
    ]);
  });

  testWidgets('focused budget amount and save action stay above keyboard', (
    tester,
  ) async {
    _setNarrowView(tester);
    final store = _newStore();
    addTearDown(store.close);
    final categoryId = await tester.runAsync(
      () => store.saveCategory(
        name: 'Groceries',
        color: '#123456',
        isSaving: false,
      ),
    );
    await tester.runAsync(
      () => store.createBudget(
        name: 'Monthly',
        effectiveFrom: DateTime.now(),
        categoryAmountsMinor: {categoryId!: 10000},
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: Scaffold(body: V2BudgetPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a new version'));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    final amountField = find.byType(TextField).last;
    await tester.ensureVisible(amountField);
    await tester.tap(amountField);
    await tester.pumpAndSettle();

    await tester.ensureVisible(amountField);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(amountField).bottom, lessThanOrEqualTo(308));
    expect(tester.getRect(find.text('Save')).bottom, lessThanOrEqualTo(308));
  });

  testWidgets('new budget can use the average of recent complete months', (
    tester,
  ) async {
    _setNarrowView(tester);
    final store = _newStore();
    addTearDown(store.close);
    final categoryId = await tester.runAsync(
      () => store.saveCategory(
        name: 'Groceries',
        color: '#123456',
        isSaving: false,
      ),
    );
    final now = DateTime.now().toUtc();
    final firstMonth = DateTime.utc(now.year, now.month - 3, 10);
    final lastMonth = DateTime.utc(now.year, now.month - 1, 10);
    await tester.runAsync(() async {
      await store.database
          .into(store.database.vendors)
          .insert(
            VendorsCompanion.insert(id: 'market', name: 'Market', updatedAt: 1),
          );
      for (final (id, date, amount) in [
        ('first', firstMonth, 60000),
        ('last', lastMonth, 90000),
      ]) {
        await store.database
            .into(store.database.transactions)
            .insert(
              TransactionsCompanion.insert(
                id: id,
                date: date.millisecondsSinceEpoch,
                vendorId: 'market',
                categoryId: categoryId!,
                amountMinor: amount,
                note: '',
                isManual: false,
                updatedAt: date.millisecondsSinceEpoch,
              ),
            );
      }
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: Scaffold(body: V2BudgetPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    final createBudget = find.widgetWithText(FilledButton, 'Create a budget');
    await tester.ensureVisible(createBudget);
    await tester.pumpAndSettle();
    await tester.tap(createBudget);
    await tester.pumpAndSettle();
    final fromSpending = find.widgetWithText(ChoiceChip, 'From my spending');
    await tester.ensureVisible(fromSpending);
    await tester.pumpAndSettle();
    await tester.tap(fromSpending);
    await tester.pumpAndSettle();

    final amountField = find.byType(TextField).last;
    await tester.ensureVisible(amountField);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(amountField).controller?.text, '500');
    expect(find.textContaining('last 3 complete months'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _setNarrowView(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(320, 568)
    ..devicePixelRatio = 1
    ..viewInsets = FakeViewPadding.zero;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}

V2Store _newStore() => V2Store(
  AppDatabase(),
  insightTemplates: const InsightTemplatePack(
    <InsightKind, Map<InsightCopyShape, List<InsightCopyVariant>>>{},
  ),
);
