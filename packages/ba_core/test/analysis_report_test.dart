import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

void main() {
  const builder = AnalysisReportBuilder();

  const needsGroup = ReportGroup(id: 'needs', name: 'Needs', sort: 0);
  const wantsGroup = ReportGroup(id: 'wants', name: 'Wants', sort: 1);

  const food = ReportCategory(
    id: 'food',
    name: 'Food',
    groupId: 'needs',
    isSaving: false,
  );
  const transport = ReportCategory(
    id: 'transport',
    name: 'Transport',
    groupId: 'needs',
    isSaving: false,
  );
  const dining = ReportCategory(
    id: 'dining',
    name: 'Dining out',
    groupId: 'wants',
    isSaving: false,
  );
  const unbudgetedCat = ReportCategory(
    id: 'repairs',
    name: 'Repairs',
    groupId: 'needs',
    isSaving: false,
  );
  const savings = ReportCategory(
    id: 'savings',
    name: 'Emergency fund',
    isSaving: true,
  );
  const archivedCat = ReportCategory(
    id: 'old',
    name: 'Old category',
    isSaving: false,
    archived: true,
  );

  final allCategories = [
    food,
    transport,
    dining,
    unbudgetedCat,
    savings,
    archivedCat,
  ];

  group('AnalysisReportBuilder coverage, backfill, and range averages', () {
    test(
      'marks empty months noData, excludes from averages, and counts zero spend in data months',
      () {
        final budgets = [
          BudgetVersion(
            id: 'b-feb',
            effectiveFrom: DateTime.utc(2026, 2),
            lines: const [
              ReportBudgetLine(categoryId: 'food', amountMinor: 10000),
              ReportBudgetLine(categoryId: 'transport', amountMinor: 5000),
              ReportBudgetLine(categoryId: 'savings', amountMinor: 4000),
            ],
          ),
        ];
        final transactions = [
          // January: backfilled by b-feb; food 8000, transport 0 (true zero in a data month)
          ReportTransaction(
            id: 't-jan-1',
            date: DateTime.utc(2026, 1, 10),
            categoryId: 'food',
            amountMinor: 8000,
          ),
          // February: no transactions at all -> noData
          // March: food 12000, transport 4000, repairs (unbudgeted) 3000, savings 4000
          ReportTransaction(
            id: 't-mar-1',
            date: DateTime.utc(2026, 3, 5),
            categoryId: 'food',
            amountMinor: 12000,
          ),
          ReportTransaction(
            id: 't-mar-2',
            date: DateTime.utc(2026, 3, 8),
            categoryId: 'transport',
            amountMinor: 4000,
          ),
          ReportTransaction(
            id: 't-mar-3',
            date: DateTime.utc(2026, 3, 12),
            categoryId: 'repairs',
            amountMinor: 3000,
          ),
          ReportTransaction(
            id: 't-mar-4',
            date: DateTime.utc(2026, 3, 20),
            categoryId: 'savings',
            amountMinor: 4000,
          ),
          // April (current partial month): must be excluded from ranges
          ReportTransaction(
            id: 't-apr-1',
            date: DateTime.utc(2026, 4, 2),
            categoryId: 'food',
            amountMinor: 99000,
          ),
        ];

        final range = builder.buildRange(
          start: const YearMonth(2026, 1),
          end: const YearMonth(2026, 4),
          currentMonth: const YearMonth(2026, 4),
          categories: allCategories,
          budgets: budgets,
          transactions: transactions,
        );

        expect(range.start, const YearMonth(2026, 1));
        expect(range.end, const YearMonth(2026, 3));
        expect(range.totalMonthCount, 3);
        expect(range.dataMonthCount, 2);
        expect(range.anyBackfilled, isTrue);

        final jan = range.months[0];
        final feb = range.months[1];
        final mar = range.months[2];

        expect(jan.coverage, MonthCoverage.data);
        expect(jan.backfilled, isTrue);
        expect(jan.budgetedTargetMinor, 15000);
        expect(jan.budgetedSpentMinor, 8000);
        // Food: 8000 - 10000 = -2000; Transport: 0 - 5000 = -5000
        expect(jan.varianceMinor, -7000);
        expect(jan.categoryVariance('transport'), -5000);

        expect(feb.coverage, MonthCoverage.noData);
        expect(feb.backfilled, isFalse);
        expect(feb.varianceMinor, 0);
        expect(feb.categoryVariance('food'), isNull);

        expect(mar.coverage, MonthCoverage.data);
        expect(mar.backfilled, isFalse);
        expect(mar.budgetedTargetMinor, 15000);
        expect(mar.budgetedSpentMinor, 16000);
        expect(mar.unbudgetedSpentMinor, 3000);
        expect(mar.setAsideMinor, 4000);
        expect(mar.setAsideTargetMinor, 4000);
        // Food: +2000, Transport: -1000 => +1000
        expect(mar.varianceMinor, 1000);
        // Unbudgeted and saving categories never appear in good/bad variance
        expect(mar.categoryVariance('repairs'), isNull);
        expect(mar.categoryVariance('savings'), isNull);

        // Per-month variances sum to range variance (-7000 + 0 + 1000 = -6000)
        expect(
          range.months.fold<int>(0, (sum, m) => sum + builder.monthVariance(m)),
          range.varianceMinor,
        );
        expect(range.varianceMinor, -6000);

        // Averages divide by dataMonthCount (2), not totalMonthCount (3)
        // Food total across Jan & Mar: 8000 + 12000 = 20000 -> avg 10000
        final rangeFood = range.categories.singleWhere(
          (c) => c.category.id == 'food',
        );
        expect(rangeFood.totalSpentMinor, 20000);
        expect(rangeFood.averageMonthlySpentMinor, 10000);
        expect(rangeFood.varianceMinor, 0);

        // Transport total: 0 (Jan data) + 4000 (Mar data) = 4000 -> avg 2000
        final rangeTransport = range.categories.singleWhere(
          (c) => c.category.id == 'transport',
        );
        expect(rangeTransport.totalSpentMinor, 4000);
        expect(rangeTransport.averageMonthlySpentMinor, 2000);
        expect(rangeTransport.varianceMinor, -6000);

        // Unbudgeted and saving remain excluded from variance at range level
        final rangeRepairs = range.categories.singleWhere(
          (c) => c.category.id == 'repairs',
        );
        expect(rangeRepairs.hasUnbudgetedSpend, isTrue);
        expect(rangeRepairs.varianceMinor, isNull);

        final rangeSavings = range.categories.singleWhere(
          (c) => c.category.id == 'savings',
        );
        expect(rangeSavings.totalSetAsideMinor, 4000);
        expect(rangeSavings.varianceMinor, isNull);
      },
    );

    test(
      'uses each month own budget across a version change and only backfills earliest',
      () {
        final budgets = [
          BudgetVersion(
            id: 'b-feb',
            effectiveFrom: DateTime.utc(2026, 2),
            lines: const [
              ReportBudgetLine(categoryId: 'food', amountMinor: 10000),
            ],
          ),
          BudgetVersion(
            id: 'b-mar',
            effectiveFrom: DateTime.utc(2026, 3),
            lines: const [
              ReportBudgetLine(categoryId: 'food', amountMinor: 16000),
            ],
          ),
        ];
        final transactions = [
          ReportTransaction(
            id: '1',
            date: DateTime.utc(2026, 1, 15),
            categoryId: 'food',
            amountMinor: 9000,
          ),
          ReportTransaction(
            id: '2',
            date: DateTime.utc(2026, 2, 15),
            categoryId: 'food',
            amountMinor: 11000,
          ),
          ReportTransaction(
            id: '3',
            date: DateTime.utc(2026, 3, 15),
            categoryId: 'food',
            amountMinor: 14000,
          ),
        ];

        final range = builder.buildRecentCompleteMonths(
          monthCount: 3,
          now: DateTime.utc(2026, 4, 5),
          categories: const [food],
          budgets: budgets,
          transactions: transactions,
        );

        expect(range.months[0].budget?.id, 'b-feb');
        expect(range.months[0].backfilled, isTrue);
        expect(range.months[0].varianceMinor, -1000);

        expect(range.months[1].budget?.id, 'b-feb');
        expect(range.months[1].backfilled, isFalse);
        expect(range.months[1].varianceMinor, 1000);

        expect(range.months[2].budget?.id, 'b-mar');
        expect(range.months[2].backfilled, isFalse);
        expect(range.months[2].varianceMinor, -2000);

        expect(range.varianceMinor, -2000);
      },
    );
  });

  group('dailyCumulative and expectedShareByDay', () {
    test('dailyCumulative excludes saving transactions and respects asOf', () {
      final points = builder.dailyCumulative(
        const YearMonth(2026, 3),
        categories: allCategories,
        asOf: DateTime.utc(2026, 3, 3),
        transactions: [
          ReportTransactionDetail(
            id: '1',
            date: DateTime.utc(2026, 3, 1),
            categoryId: 'food',
            categoryName: 'Food',
            categoryArchived: false,
            vendorId: 'v1',
            vendorName: 'Shop',
            amountMinor: 2000,
            note: '',
          ),
          ReportTransactionDetail(
            id: '2',
            date: DateTime.utc(2026, 3, 2),
            categoryId: 'savings',
            categoryName: 'Emergency fund',
            categoryArchived: false,
            vendorId: 'v2',
            vendorName: 'Bank',
            amountMinor: 9000,
            note: '',
          ),
          ReportTransactionDetail(
            id: '3',
            date: DateTime.utc(2026, 3, 3),
            categoryId: 'transport',
            categoryName: 'Transport',
            categoryArchived: false,
            vendorId: 'v3',
            vendorName: 'Bus',
            amountMinor: 500,
            note: '',
          ),
          ReportTransactionDetail(
            id: '4',
            date: DateTime.utc(2026, 3, 4),
            categoryId: 'food',
            categoryName: 'Food',
            categoryArchived: false,
            vendorId: 'v1',
            vendorName: 'Shop',
            amountMinor: 9999,
            note: '',
          ),
        ],
      );

      expect(points.length, 3);
      expect(points.map((p) => p.cumulativeSpendMinor), [2000, 2000, 2500]);
    });

    test(
      'expectedShareByDay returns null with fewer than 2 usable months',
      () {
        final budgets = [
          BudgetVersion(
            id: 'b1',
            effectiveFrom: DateTime.utc(2026, 1),
            lines: const [
              ReportBudgetLine(categoryId: 'food', amountMinor: 10000),
            ],
          ),
        ];
        final onlyOneMonth = [
          ReportTransaction(
            id: '1',
            date: DateTime.utc(2026, 1, 10),
            categoryId: 'food',
            amountMinor: 4000,
          ),
          // February has only unbudgeted / saving -> not usable if budget 0,
          // here February has no transactions at all -> noData
        ];

        expect(
          builder.expectedShareByDay(
            currentMonth: const YearMonth(2026, 4),
            categories: allCategories,
            budgets: budgets,
            transactions: onlyOneMonth,
          ),
          isNull,
        );
      },
    );

    test(
      'expectedShareByDay computes median share across last 3 usable months',
      () {
        final budgets = [
          BudgetVersion(
            id: 'b1',
            effectiveFrom: DateTime.utc(2026, 1),
            lines: const [
              ReportBudgetLine(categoryId: 'food', amountMinor: 10000),
            ],
          ),
        ];
        final transactions = [
          // Jan: day 10 -> 20% (2000 / 10000)
          ReportTransaction(
            id: 'jan-1',
            date: DateTime.utc(2026, 1, 10),
            categoryId: 'food',
            amountMinor: 2000,
          ),
          // Feb: noData (skipped)
          // Mar: day 10 -> 50% (5000 / 10000)
          ReportTransaction(
            id: 'mar-1',
            date: DateTime.utc(2026, 3, 10),
            categoryId: 'food',
            amountMinor: 5000,
          ),
          // Apr: day 10 -> 80% (8000 / 10000)
          ReportTransaction(
            id: 'apr-1',
            date: DateTime.utc(2026, 4, 10),
            categoryId: 'food',
            amountMinor: 8000,
          ),
          // Unbudgeted and saving transactions do not distort the budget share
          ReportTransaction(
            id: 'apr-2',
            date: DateTime.utc(2026, 4, 5),
            categoryId: 'repairs',
            amountMinor: 50000,
          ),
          ReportTransaction(
            id: 'apr-3',
            date: DateTime.utc(2026, 4, 5),
            categoryId: 'savings',
            amountMinor: 50000,
          ),
        ];

        final curve = builder.expectedShareByDay(
          currentMonth: const YearMonth(2026, 5),
          categories: allCategories,
          budgets: budgets,
          transactions: transactions,
        );

        expect(curve, isNotNull);
        expect(curve!.sourceMonths, [
          const YearMonth(2026, 1),
          const YearMonth(2026, 3),
          const YearMonth(2026, 4),
        ]);
        expect(curve.shareForDay(9), 0.0);
        // Median of [0.2, 0.5, 0.8] on day 10 is 0.5
        expect(curve.shareForDay(10), closeTo(0.5, 1e-9));
      },
    );
  });

  group(
    'categoryMonthMatrix, usualAverage, topTransactions, and groupShares',
    () {
      test('builds matrix, usual average, top payments, and group shares', () {
        final budgets = [
          BudgetVersion(
            id: 'b1',
            effectiveFrom: DateTime.utc(2026, 1),
            lines: const [
              ReportBudgetLine(categoryId: 'food', amountMinor: 10000),
              ReportBudgetLine(categoryId: 'dining', amountMinor: 5000),
              ReportBudgetLine(categoryId: 'savings', amountMinor: 5000),
            ],
          ),
        ];
        final transactions = [
          ReportTransaction(
            id: 't1',
            date: DateTime.utc(2026, 1, 4),
            categoryId: 'food',
            amountMinor: 6000,
          ),
          ReportTransaction(
            id: 't2',
            date: DateTime.utc(2026, 1, 12),
            categoryId: 'dining',
            amountMinor: 7000,
          ),
          // Feb is noData
          // Mar: food 12000 (over), dining 0, repairs 4000 (unbudgeted), savings 3000
          ReportTransaction(
            id: 't3',
            date: DateTime.utc(2026, 3, 6),
            categoryId: 'food',
            amountMinor: 12000,
          ),
          ReportTransaction(
            id: 't4',
            date: DateTime.utc(2026, 3, 9),
            categoryId: 'repairs',
            amountMinor: 4000,
          ),
          ReportTransaction(
            id: 't5',
            date: DateTime.utc(2026, 3, 15),
            categoryId: 'savings',
            amountMinor: 3000,
          ),
        ];

        final range = builder.buildRange(
          start: const YearMonth(2026, 1),
          end: const YearMonth(2026, 3),
          currentMonth: const YearMonth(2026, 4),
          categories: allCategories,
          budgets: budgets,
          transactions: transactions,
        );

        // Matrix excludes saving categories and marks Feb noData
        final matrix = builder.categoryMonthMatrix(range);
        expect(matrix.dataMonthCount, 2);
        expect(matrix.monthCoverages, [
          MonthCoverage.data,
          MonthCoverage.noData,
          MonthCoverage.data,
        ]);
        expect(
          matrix.rows.any((r) => r.category.id == 'savings'),
          isFalse,
        );
        final foodRow = matrix.rows.singleWhere(
          (r) => r.category.id == 'food',
        );
        expect(foodRow.cells[0].isOverBudget, isFalse);
        expect(foodRow.cells[1].coverage, MonthCoverage.noData);
        expect(foodRow.cells[2].isOverBudget, isTrue);
        expect(foodRow.averageMonthlySpentMinor, 9000);

        // usualAverage excludes noData month (Feb) and divides by 2 data months
        expect(builder.usualAverage('food', range.months), 9000);
        expect(
          builder.usualAverage(
            'food',
            range.months,
            excludeMonth: const YearMonth(2026, 3),
          ),
          6000,
        );
        expect(builder.usualAverage('dining', range.months), 3500);

        // groupShares excludes Set aside and separates Not in your budget
        final shares = builder.groupShares(
          range,
          groups: const [needsGroup, wantsGroup],
        );
        expect(shares.map((s) => s.kind), [
          GroupShareKind.group,
          GroupShareKind.group,
          GroupShareKind.unbudgeted,
        ]);
        expect(shares[0].label, 'Needs');
        expect(shares[0].totalMinor, 18000);
        expect(shares[1].label, 'Wants');
        expect(shares[1].totalMinor, 7000);
        expect(shares[2].label, 'Not in your budget');
        expect(shares[2].totalMinor, 4000);
        expect(
          shares.fold<int>(0, (sum, s) => sum + s.totalMinor),
          range.totalSpentMinor,
        );

        // topTransactions excludes saving and sorts by amount descending
        final details = [
          ReportTransactionDetail(
            id: 't3',
            date: DateTime.utc(2026, 3, 6),
            categoryId: 'food',
            categoryName: 'Food',
            categoryArchived: false,
            vendorId: 'v1',
            vendorName: 'Grocer',
            amountMinor: 12000,
            note: '',
          ),
          ReportTransactionDetail(
            id: 't4',
            date: DateTime.utc(2026, 3, 9),
            categoryId: 'repairs',
            categoryName: 'Repairs',
            categoryArchived: false,
            vendorId: 'v2',
            vendorName: 'Mechanic',
            amountMinor: 4000,
            note: '',
          ),
          ReportTransactionDetail(
            id: 't5',
            date: DateTime.utc(2026, 3, 15),
            categoryId: 'savings',
            categoryName: 'Emergency fund',
            categoryArchived: false,
            vendorId: 'v3',
            vendorName: 'Bank',
            amountMinor: 30000,
            note: '',
          ),
        ];
        final top = builder.topTransactions(
          const YearMonth(2026, 3),
          transactions: details,
          categories: allCategories,
          limit: 3,
        );
        expect(top.map((t) => t.id), ['t3', 't4']);
      });
    },
  );
}
