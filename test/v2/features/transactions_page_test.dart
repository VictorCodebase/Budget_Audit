import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:budget_audit/v2/app/v2_store.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:budget_audit/v2/features/transactions/transactions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);

  testWidgets('a stale category deep link does not break transactions', (
    tester,
  ) async {
    final store = _TestV2Store(AppDatabase());
    addTearDown(store.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: V2TransactionsPage(
          store: store,
          categoryId: 'stale-category',
          period: '2026-03',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Food market'), findsOneWidget);
    expect(find.text('All categories'), findsOneWidget);
  });

  testWidgets('unbudgeted transactions link filters accurately', (
    tester,
  ) async {
    final store = _TestV2Store(AppDatabase());
    addTearDown(store.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: V2TransactionsPage(
          store: store,
          period: '2026-03',
          unbudgetedOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Food market'), findsOneWidget);
    expect(find.text('Health clinic'), findsNothing);
    expect(find.text('Savings transfer'), findsNothing);
  });
}

class _TestV2Store extends V2Store {
  _TestV2Store(AppDatabase database)
    : super(
        database,
        insightTemplates: const InsightTemplatePack(
          <InsightKind, Map<InsightCopyShape, List<InsightCopyVariant>>>{},
        ),
      );

  static final _date = DateTime.utc(2026, 3, 10);

  @override
  Future<List<Category>> categories({bool includeArchived = false}) async => [
    const Category(
      id: 'health',
      name: 'Health',
      isSaving: false,
      color: '#000000',
      updatedAt: 0,
    ),
    const Category(
      id: 'food',
      name: 'Food',
      isSaving: false,
      color: '#000000',
      updatedAt: 0,
    ),
    const Category(
      id: 'savings',
      name: 'Savings',
      isSaving: true,
      color: '#000000',
      updatedAt: 0,
    ),
  ];

  @override
  Future<List<ReportTransactionDetail>> transactions({
    DateTime? start,
    DateTime? end,
    String? categoryId,
    String? vendorId,
  }) async => [
    _transaction('health-tx', 'health', 'Health clinic'),
    _transaction('food-tx', 'food', 'Food market'),
    _transaction('savings-tx', 'savings', 'Savings transfer'),
  ];

  @override
  Future<String> currencyCode() async => 'KES';

  @override
  Future<List<Budget>> budgets({bool includeArchived = true}) async => [
    Budget(
      id: 'march-budget',
      name: 'March',
      period: 'monthly',
      effectiveFrom: DateTime.utc(2026, 3).millisecondsSinceEpoch,
      updatedAt: 0,
    ),
  ];

  @override
  Future<List<BudgetLine>> budgetLines(String budgetId) async => const [
    BudgetLine(
      budgetId: 'march-budget',
      categoryId: 'health',
      amountMinor: 10000,
    ),
  ];

  ReportTransactionDetail _transaction(
    String id,
    String categoryId,
    String vendorName,
  ) => ReportTransactionDetail(
    id: id,
    date: _date,
    categoryId: categoryId,
    categoryName: categoryId,
    categoryArchived: false,
    vendorId: id,
    vendorName: vendorName,
    amountMinor: 5000,
    note: '',
  );
}
