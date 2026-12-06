import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

void main() {
  group('BudgetResolver', () {
    test('uses the latest non-archived budget effective on or before date', () {
      const resolver = BudgetResolver();
      final old = BudgetVersion(
        id: 'old',
        effectiveFrom: DateTime.utc(2026, 1),
        lines: const [],
      );
      final newVersion = BudgetVersion(
        id: 'new',
        effectiveFrom: DateTime.utc(2026, 4),
        lines: const [],
      );
      final archived = BudgetVersion(
        id: 'archived',
        effectiveFrom: DateTime.utc(2026, 5),
        archived: true,
        lines: const [],
      );

      expect(
        resolver.resolve(
          date: DateTime.utc(2026, 4, 15),
          budgets: [old, newVersion, archived],
        ),
        same(newVersion),
      );
    });

    test('backfills dates before the earliest non-archived budget', () {
      const resolver = BudgetResolver();
      final earliest = BudgetVersion(
        id: 'earliest',
        effectiveFrom: DateTime.utc(2026, 3),
        lines: const [],
      );
      final later = BudgetVersion(
        id: 'later',
        effectiveFrom: DateTime.utc(2026, 5),
        lines: const [],
      );

      expect(
        resolver.resolve(
          date: DateTime.utc(2026, 1, 15),
          budgets: [later, earliest],
        ),
        same(earliest),
      );
    });

    test('ignores archived budgets when resolving and backfilling', () {
      const resolver = BudgetResolver();
      final archived = BudgetVersion(
        id: 'archived',
        effectiveFrom: DateTime.utc(2026, 1),
        archived: true,
        lines: const [],
      );
      final active = BudgetVersion(
        id: 'active',
        effectiveFrom: DateTime.utc(2026, 3),
        lines: const [],
      );

      expect(
        resolver.resolve(
          date: DateTime.utc(2026, 2),
          budgets: [archived, active],
        ),
        same(active),
      );
      expect(
        resolver.resolve(
          date: DateTime.utc(2026, 4),
          budgets: [archived, active],
        ),
        same(active),
      );
      expect(
        resolver.resolve(date: DateTime.utc(2026, 1), budgets: [archived]),
        isNull,
      );
    });
  });

  group('ReportBuilder', () {
    const category = ReportCategory(id: 'food', name: 'Food', isSaving: false);
    const saving = ReportCategory(
      id: 'savings',
      name: 'Emergency fund',
      isSaving: true,
    );
    const archived = ReportCategory(
      id: 'old',
      name: 'Old category',
      isSaving: false,
      archived: true,
    );

    test('reports unbudgeted spend and set aside separately', () {
      final report = const ReportBuilder().build(
        start: DateTime.utc(2026, 1),
        end: DateTime.utc(2026, 1, 31),
        categories: const [category, saving, archived],
        budgets: [
          BudgetVersion(
            id: 'budget',
            effectiveFrom: DateTime.utc(2026, 1),
            lines: const [
              ReportBudgetLine(categoryId: 'food', amountMinor: 10000),
            ],
          ),
        ],
        transactions: [
          ReportTransaction(
            id: '1',
            date: DateTime.utc(2026, 1, 5),
            categoryId: 'food',
            amountMinor: 4000,
          ),
          ReportTransaction(
            id: '2',
            date: DateTime.utc(2026, 1, 6),
            categoryId: 'old',
            amountMinor: 2500,
          ),
          ReportTransaction(
            id: '3',
            date: DateTime.utc(2026, 1, 7),
            categoryId: 'savings',
            amountMinor: 3000,
          ),
        ],
      );

      expect(report.spentMinor, 6500);
      expect(report.setAsideMinor, 3000);
      expect(report.budgetMinor, 10000);
      expect(report.remainingMinor, 3500);
      expect(report.unbudgetedSpendMinor, 2500);
    });

    test('uses the budget version active for each transaction', () {
      final report = const ReportBuilder().build(
        start: DateTime.utc(2026, 1),
        end: DateTime.utc(2026, 3, 31),
        categories: const [category],
        budgets: [
          BudgetVersion(
            id: 'old-budget',
            effectiveFrom: DateTime.utc(2026, 1),
            lines: const [
              ReportBudgetLine(categoryId: 'food', amountMinor: 10000),
            ],
          ),
          BudgetVersion(
            id: 'new-budget',
            effectiveFrom: DateTime.utc(2026, 2),
            lines: const [],
          ),
        ],
        transactions: [
          ReportTransaction(
            id: '1',
            date: DateTime.utc(2026, 1, 15),
            categoryId: 'food',
            amountMinor: 2000,
          ),
          ReportTransaction(
            id: '2',
            date: DateTime.utc(2026, 2, 15),
            categoryId: 'food',
            amountMinor: 3000,
          ),
        ],
      );

      expect(report.unbudgetedSpendMinor, 3000);
      expect(report.spentMinor, 5000);
    });

    test('sums monthly budgets across a range with an empty month', () {
      final budgets = [
        BudgetVersion(
          id: 'january',
          effectiveFrom: DateTime.utc(2026, 1),
          lines: const [
            ReportBudgetLine(categoryId: 'food', amountMinor: 10000),
            ReportBudgetLine(categoryId: 'savings', amountMinor: 5000),
          ],
        ),
        BudgetVersion(
          id: 'february',
          effectiveFrom: DateTime.utc(2026, 2, 15),
          lines: const [
            ReportBudgetLine(categoryId: 'food', amountMinor: 15000),
            ReportBudgetLine(categoryId: 'savings', amountMinor: 7000),
          ],
        ),
      ];
      final transactions = [
        ReportTransaction(
          id: 'jan-food',
          date: DateTime.utc(2026, 1, 15),
          categoryId: 'food',
          amountMinor: 3000,
        ),
        ReportTransaction(
          id: 'mar-food',
          date: DateTime.utc(2026, 3, 15),
          categoryId: 'food',
          amountMinor: 4000,
        ),
        ReportTransaction(
          id: 'mar-saving',
          date: DateTime.utc(2026, 3, 20),
          categoryId: 'savings',
          amountMinor: 5000,
        ),
        ReportTransaction(
          id: 'apr-food',
          date: DateTime.utc(2026, 4, 1),
          categoryId: 'food',
          amountMinor: 9000,
        ),
      ];
      const builder = ReportBuilder();
      Report buildMonth(int month) => builder.build(
        start: DateTime.utc(2026, month),
        end: DateTime.utc(2026, month + 1, 0),
        categories: const [category, saving],
        budgets: budgets,
        transactions: transactions,
      );

      final january = buildMonth(1);
      final february = buildMonth(2);
      final march = buildMonth(3);
      final range = builder.build(
        start: DateTime.utc(2026, 1),
        end: DateTime.utc(2026, 3, 31),
        categories: const [category, saving],
        budgets: budgets,
        transactions: transactions,
      );

      expect(
        range.spentMinor,
        january.spentMinor + february.spentMinor + march.spentMinor,
      );
      expect(
        range.setAsideMinor,
        january.setAsideMinor + february.setAsideMinor + march.setAsideMinor,
      );
      expect(
        range.unbudgetedSpendMinor,
        january.unbudgetedSpendMinor +
            february.unbudgetedSpendMinor +
            march.unbudgetedSpendMinor,
      );
      expect(
        range.remainingMinor,
        january.remainingMinor + february.remainingMinor + march.remainingMinor,
      );
      expect(range.budgetMinor, 40000);
      expect(range.spentMinor, 7000);
      expect(range.setAsideMinor, 5000);
      final rangeFood = range.categories.singleWhere(
        (item) => item.category.id == 'food',
      );
      final januaryFood = january.categories.singleWhere(
        (item) => item.category.id == 'food',
      );
      final februaryFood = february.categories.singleWhere(
        (item) => item.category.id == 'food',
      );
      final marchFood = march.categories.singleWhere(
        (item) => item.category.id == 'food',
      );
      expect(
        rangeFood.budgetMinor,
        januaryFood.budgetMinor +
            februaryFood.budgetMinor +
            marchFood.budgetMinor,
      );
      expect(
        rangeFood.spentMinor,
        januaryFood.spentMinor + februaryFood.spentMinor + marchFood.spentMinor,
      );
    });

    test('keeps archived category spend in the report', () {
      final report = const ReportBuilder().build(
        start: DateTime.utc(2026, 1),
        end: DateTime.utc(2026, 1, 31),
        categories: const [archived],
        budgets: const [],
        transactions: [
          ReportTransaction(
            id: '1',
            date: DateTime.utc(2026, 1, 10),
            categoryId: 'old',
            amountMinor: 1250,
          ),
        ],
      );

      expect(report.spentMinor, 1250);
      expect(report.unbudgetedSpendMinor, 1250);
      expect(report.categories.single.category.archived, isTrue);
    });
  });
}
