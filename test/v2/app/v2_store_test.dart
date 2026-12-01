import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:budget_audit/v2/app/v2_store.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);

  test('loads active budget lines in a V2 snapshot', () async {
    final database = AppDatabase();
    final store = V2Store(
      database,
      insightTemplates: InsightTemplatePack.decode(
        await File('assets/copy/insights.en.json').readAsString(),
      ),
    );
    try {
      await database
          .into(database.groups)
          .insert(
            GroupsCompanion.insert(
              id: 'group-1',
              name: 'Essentials',
              sort: 0,
              color: '#123456',
              updatedAt: 1,
            ),
          );
      await database
          .into(database.categories)
          .insert(
            CategoriesCompanion.insert(
              id: 'category-1',
              groupId: const Value('group-1'),
              name: 'Food',
              isSaving: false,
              color: '#123456',
              updatedAt: 1,
            ),
          );
      await database
          .into(database.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: 'budget-1',
              name: 'Monthly',
              period: 'monthly',
              effectiveFrom: DateTime.utc(2026).millisecondsSinceEpoch,
              updatedAt: 1,
            ),
          );
      await database
          .into(database.budgetLines)
          .insert(
            BudgetLinesCompanion.insert(
              budgetId: 'budget-1',
              categoryId: 'category-1',
              amountMinor: 123400,
            ),
          );

      final snapshot = await store.loadSnapshot(at: DateTime.utc(2026, 1, 15));

      expect(snapshot.activeBudget?.id, 'budget-1');
      expect(snapshot.activeBudgetLines, hasLength(1));
      expect(snapshot.activeBudgetLines.single.amountMinor, 123400);
    } finally {
      await store.close();
    }
  });
}
