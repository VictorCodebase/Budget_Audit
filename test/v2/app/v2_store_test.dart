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

  test('saves and clears an import review draft in local metadata', () async {
    final database = AppDatabase();
    final store = V2Store(
      database,
      insightTemplates: InsightTemplatePack.decode(
        await File('assets/copy/insights.en.json').readAsString(),
      ),
    );
    try {
      expect(await store.loadImportReviewDraft(), equals(null));
      await store.saveImportReviewDraft('{"version":1}');
      expect(await store.loadImportReviewDraft(), '{"version":1}');
      await store.saveImportReviewDraft('{"version":2}');
      expect(await store.loadImportReviewDraft(), '{"version":2}');
      await store.clearImportReviewDraft();
      expect(await store.loadImportReviewDraft(), equals(null));
    } finally {
      await store.close();
    }
  });

  test('suggests cautious merges and keeps the strongest defaults', () async {
    final database = AppDatabase();
    final store = V2Store(
      database,
      insightTemplates: InsightTemplatePack.decode(
        await File('assets/copy/insights.en.json').readAsString(),
      ),
    );
    try {
      for (final (id, name) in [('food', 'Food'), ('transport', 'Transport')]) {
        await database
            .into(database.categories)
            .insert(
              CategoriesCompanion.insert(
                id: id,
                name: name,
                isSaving: false,
                color: '#123456',
                updatedAt: 1,
              ),
            );
      }
      for (final (id, name) in [
        ('source', 'River Lodge'),
        ('target', 'River Lodges'),
        ('different-code', 'MERU COUNTI (440113)'),
        ('county', 'MERU COUNTY (440112)'),
      ]) {
        await database
            .into(database.vendors)
            .insert(VendorsCompanion.insert(id: id, name: name, updatedAt: 1));
      }
      await database
          .into(database.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: 'source-transaction',
              date: 1,
              vendorId: 'source',
              categoryId: 'food',
              amountMinor: 100,
              note: '',
              isManual: false,
              updatedAt: 1,
            ),
          );
      for (final id in ['target-transaction-1', 'target-transaction-2']) {
        await database
            .into(database.transactions)
            .insert(
              TransactionsCompanion.insert(
                id: id,
                date: 2,
                vendorId: 'target',
                categoryId: 'transport',
                amountMinor: 100,
                note: '',
                isManual: false,
                updatedAt: 1,
              ),
            );
      }
      await database
          .into(database.vendorDefaults)
          .insert(
            VendorDefaultsCompanion.insert(
              vendorId: 'source',
              categoryId: 'food',
              useCount: 5,
              lastUsed: 5,
              updatedAt: 5,
            ),
          );
      await database
          .into(database.vendorDefaults)
          .insert(
            VendorDefaultsCompanion.insert(
              vendorId: 'target',
              categoryId: 'transport',
              useCount: 3,
              lastUsed: 6,
              updatedAt: 6,
            ),
          );
      await database
          .into(database.referenceDefaults)
          .insert(
            ReferenceDefaultsCompanion.insert(
              vendorId: 'source',
              referenceRaw: 'REF-1',
              categoryId: 'food',
              useCount: 2,
              lastUsed: 5,
              updatedAt: 5,
            ),
          );
      await database
          .into(database.referenceDefaults)
          .insert(
            ReferenceDefaultsCompanion.insert(
              vendorId: 'target',
              referenceRaw: 'REF-1',
              categoryId: 'transport',
              useCount: 1,
              lastUsed: 6,
              updatedAt: 6,
            ),
          );
      await database
          .into(database.vendorAliases)
          .insert(
            VendorAliasesCompanion.insert(
              aliasName: 'previous river lodge',
              vendorId: 'source',
            ),
          );

      final suggestions = await store.vendorMergeSuggestions();
      expect(
        suggestions.where(
          (item) =>
              item.sourceVendorId == 'source' &&
              item.targetVendorId == 'target',
        ),
        hasLength(1),
      );
      expect(
        suggestions.any(
          (item) =>
              item.sourceVendorId == 'different-code' ||
              item.targetVendorId == 'different-code',
        ),
        isFalse,
      );

      await store.mergeVendors(
        sourceVendorId: 'source',
        targetVendorId: 'target',
      );

      expect(
        await (database.select(
          database.vendors,
        )..where((row) => row.id.equals('source'))).getSingleOrNull(),
        null,
      );
      expect(
        (await database.select(database.transactions).get())
            .map((item) => item.vendorId)
            .toSet(),
        {'target'},
      );
      final mergedDefault = await (database.select(
        database.vendorDefaults,
      )..where((row) => row.vendorId.equals('target'))).getSingle();
      expect(mergedDefault.categoryId, 'food');
      expect(mergedDefault.useCount, 8);
      final mergedReference =
          await (database.select(database.referenceDefaults)..where(
                (row) =>
                    row.vendorId.equals('target') &
                    row.referenceRaw.equals('REF-1'),
              ))
              .getSingle();
      expect(mergedReference.categoryId, 'food');
      expect(mergedReference.useCount, 3);
      final aliases = await database.select(database.vendorAliases).get();
      expect(
        aliases
            .where(
              (item) =>
                  item.aliasName == 'river lodge' ||
                  item.aliasName == 'previous river lodge',
            )
            .map((item) => item.vendorId)
            .toSet(),
        {'target'},
      );
      expect(
        (await store.importVendorDefaultCategoryMap())['river lodge'],
        'food',
      );
      expect(
        (await store.referenceDefaultCategoryMap())[(
          'previous river lodge',
          'REF-1',
        )],
        'food',
      );
    } finally {
      await store.close();
    }
  });

  test('averages spend across the last three complete months', () async {
    final database = AppDatabase();
    final store = V2Store(
      database,
      insightTemplates: InsightTemplatePack.decode(
        await File('assets/copy/insights.en.json').readAsString(),
      ),
    );
    try {
      await database
          .into(database.categories)
          .insert(
            CategoriesCompanion.insert(
              id: 'food',
              name: 'Food',
              isSaving: false,
              color: '#123456',
              updatedAt: 1,
            ),
          );
      await database
          .into(database.vendors)
          .insert(
            VendorsCompanion.insert(id: 'vendor', name: 'Market', updatedAt: 1),
          );
      for (final (id, date, amount) in [
        ('may', DateTime.utc(2026, 5, 10), 600),
        ('july', DateTime.utc(2026, 7, 10), 900),
        ('august', DateTime.utc(2026, 8, 10), 3000),
      ]) {
        await database
            .into(database.transactions)
            .insert(
              TransactionsCompanion.insert(
                id: id,
                date: date.millisecondsSinceEpoch,
                vendorId: 'vendor',
                categoryId: 'food',
                amountMinor: amount,
                note: '',
                isManual: false,
                updatedAt: date.millisecondsSinceEpoch,
              ),
            );
      }

      expect(
        await store.averageMonthlySpendByCategory(
          asOf: DateTime.utc(2026, 8, 15),
        ),
        {'food': 500},
      );
    } finally {
      await store.close();
    }
  });

  test('updates category and current budget amount together', () async {
    final database = AppDatabase();
    final store = V2Store(
      database,
      insightTemplates: InsightTemplatePack.decode(
        await File('assets/copy/insights.en.json').readAsString(),
      ),
    );
    try {
      await database
          .into(database.categories)
          .insert(
            CategoriesCompanion.insert(
              id: 'category-1',
              name: 'Food',
              isSaving: false,
              color: '#123456',
              updatedAt: 1,
            ),
          );
      final now = DateTime.now();
      await database
          .into(database.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: 'budget-current',
              name: 'Current',
              period: 'monthly',
              effectiveFrom: DateTime.utc(
                now.year,
                now.month,
              ).millisecondsSinceEpoch,
              updatedAt: 1,
            ),
          );

      final categoryId = await store.saveCategory(
        id: 'category-1',
        name: 'Food at home',
        color: '#123456',
        isSaving: false,
        budgetId: 'budget-current',
        budgetAmountMinor: 47500,
      );
      expect(categoryId, 'category-1');
      expect(
        (await store.budgetLines('budget-current')).single.amountMinor,
        47500,
      );
      expect((await store.categories()).single.name, 'Food at home');

      await store.saveCategory(
        id: categoryId,
        name: 'Food at home',
        color: '#123456',
        isSaving: false,
        budgetId: 'budget-current',
      );
      expect(await store.budgetLines('budget-current'), isEmpty);
    } finally {
      await store.close();
    }
  });
}
