import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

void main() {
  const reportBuilder = AnalysisReportBuilder();
  const verdictBuilder = AnalysisVerdictBuilder();

  const food = ReportCategory(id: 'food', name: 'Food', isSaving: false);
  const utilities = ReportCategory(
    id: 'utilities',
    name: 'Utilities',
    isSaving: false,
  );
  const shopping = ReportCategory(
    id: 'shopping',
    name: 'Shopping',
    isSaving: false,
  );
  const savings = ReportCategory(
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

  final categories = [food, utilities, shopping, savings, archived];

  MonthReport makeMonth(
    int year,
    int month, {
    required MonthCoverage coverage,
    int txCount = 6,
    List<CategoryMonthReport> entries = const [],
    bool backfilled = false,
  }) {
    var budgetedTarget = 0;
    var budgetedSpent = 0;
    var unbudgetedSpent = 0;
    var setAside = 0;
    var setAsideTarget = 0;
    var variance = 0;
    for (final entry in entries) {
      if (entry.category.isSaving) {
        setAside += entry.setAsideMinor;
        setAsideTarget += entry.budgetMinor;
      } else if (entry.budgetMinor > 0) {
        budgetedTarget += entry.budgetMinor;
        budgetedSpent += entry.spentMinor;
        variance += entry.varianceMinor ?? 0;
      } else {
        unbudgetedSpent += entry.spentMinor;
      }
    }
    return MonthReport(
      month: YearMonth(year, month),
      coverage: coverage,
      transactionCount: coverage == MonthCoverage.noData ? 0 : txCount,
      budget: null,
      backfilled: backfilled,
      budgetedTargetMinor: budgetedTarget,
      budgetedSpentMinor: budgetedSpent,
      unbudgetedSpentMinor: unbudgetedSpent,
      totalSpentMinor: budgetedSpent + unbudgetedSpent,
      setAsideMinor: setAside,
      setAsideTargetMinor: setAsideTarget,
      varianceMinor: coverage == MonthCoverage.noData ? 0 : variance,
      categories: entries,
    );
  }

  CategoryMonthReport spendEntry(
    ReportCategory cat,
    int spent, {
    int budget = 0,
  }) {
    return CategoryMonthReport(
      category: cat,
      budgetMinor: budget,
      spentMinor: cat.isSaving ? 0 : spent,
      setAsideMinor: cat.isSaving ? spent : 0,
      varianceMinor: !cat.isSaving && budget > 0 ? spent - budget : null,
    );
  }

  group('ObservationClassifier', () {
    const classifier = ObservationClassifier();

    test('fewer than 3 data months produces none even across 3 calendar months', () {
      final months = [
        makeMonth(
          2026,
          1,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 250000, budget: 100000)],
        ),
        makeMonth(2026, 2, coverage: MonthCoverage.noData),
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 260000, budget: 100000)],
        ),
      ];

      final obs = classifier.classifyCategory(category: food, months: months);
      expect(obs.kind, CategoryObservationKind.none);
      expect(obs.dataMonthCount, 2);
    });

    test('single odd month is oneOff, never rising or consistentlyLarge', () {
      // Strictly increasing (1000 -> 1100 -> 5000 KES) and 5000 exceeds budget 2000,
      // but only one month spikes above median * 1.5.
      final months = [
        makeMonth(
          2026,
          1,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 100000, budget: 200000)],
        ),
        makeMonth(
          2026,
          2,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 110000, budget: 200000)],
        ),
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 500000, budget: 200000)],
        ),
      ];

      final obs = classifier.classifyCategory(category: food, months: months);
      expect(obs.kind, CategoryObservationKind.oneOff);
      expect(obs.spikeMonth, const YearMonth(2026, 3));
      expect(obs.spikeAmountMinor, 500000);
      expect(obs.medianAmountMinor, 110000);
    });

    test('detects consistentlyLarge over budget in at least 3 of 4 data months', () {
      final months = [
        makeMonth(
          2026,
          1,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 160000, budget: 100000)],
        ),
        makeMonth(
          2026,
          2,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 105000, budget: 100000)],
        ),
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 150000, budget: 100000)],
        ),
        makeMonth(
          2026,
          4,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 170000, budget: 100000)],
        ),
      ];

      final obs = classifier.classifyCategory(category: food, months: months);
      expect(obs.kind, CategoryObservationKind.consistentlyLarge);
      expect(obs.monthsOverCount, 3);
      expect(obs.windowMonthCount, 4);
    });

    test('detects consistentlyLarge via top-share when unbudgeted', () {
      final months = [
        makeMonth(
          2026,
          1,
          coverage: MonthCoverage.data,
          entries: [
            spendEntry(shopping, 150000),
            spendEntry(food, 150000, budget: 150000),
          ],
        ),
        makeMonth(
          2026,
          2,
          coverage: MonthCoverage.data,
          entries: [
            spendEntry(shopping, 140000),
            spendEntry(food, 160000, budget: 160000),
          ],
        ),
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [
            spendEntry(shopping, 180000),
            spendEntry(food, 150000, budget: 150000),
          ],
        ),
      ];

      final obs = classifier.classifyCategory(
        category: shopping,
        months: months,
      );
      expect(obs.kind, CategoryObservationKind.consistentlyLarge);
    });

    test('detects rising over last 3 data months when rise exceeds 15%', () {
      final months = [
        makeMonth(
          2026,
          1,
          coverage: MonthCoverage.data,
          entries: [spendEntry(utilities, 200000, budget: 400000)],
        ),
        makeMonth(
          2026,
          2,
          coverage: MonthCoverage.data,
          entries: [spendEntry(utilities, 250000, budget: 400000)],
        ),
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [spendEntry(utilities, 310000, budget: 400000)],
        ),
      ];

      final obs = classifier.classifyCategory(
        category: utilities,
        months: months,
      );
      expect(obs.kind, CategoryObservationKind.rising);
      expect(obs.riseStartMinor, 200000);
      expect(obs.riseEndMinor, 310000);
      expect(obs.riseFraction, closeTo(0.55, 1e-9));
    });

    test('skips archived categories and never flags saving categories', () {
      final months = [
        makeMonth(
          2026,
          1,
          coverage: MonthCoverage.data,
          entries: [
            spendEntry(archived, 300000, budget: 100000),
            spendEntry(savings, 300000, budget: 100000),
          ],
        ),
        makeMonth(
          2026,
          2,
          coverage: MonthCoverage.data,
          entries: [
            spendEntry(archived, 300000, budget: 100000),
            spendEntry(savings, 400000, budget: 100000),
          ],
        ),
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [
            spendEntry(archived, 300000, budget: 100000),
            spendEntry(savings, 500000, budget: 100000),
          ],
        ),
      ];

      expect(
        classifier.classifyCategory(category: archived, months: months).kind,
        CategoryObservationKind.none,
      );
      expect(
        classifier.classifyCategory(category: savings, months: months).kind,
        CategoryObservationKind.none,
      );
    });

    test('thresholds change only through ObservationConfig', () {
      final months = [
        makeMonth(
          2026,
          1,
          coverage: MonthCoverage.data,
          entries: [spendEntry(utilities, 200000, budget: 500000)],
        ),
        makeMonth(
          2026,
          2,
          coverage: MonthCoverage.data,
          entries: [spendEntry(utilities, 230000, budget: 500000)],
        ),
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [spendEntry(utilities, 270000, budget: 500000)],
        ),
      ];

      // 35% rise passes default 15% config
      expect(
        classifier.classifyCategory(category: utilities, months: months).kind,
        CategoryObservationKind.rising,
      );

      // Raising threshold to 50% in config produces none without code changes
      const strictClassifier = ObservationClassifier(
        config: ObservationConfig(risingMinFraction: 0.50),
      );
      expect(
        strictClassifier
            .classifyCategory(category: utilities, months: months)
            .kind,
        CategoryObservationKind.none,
      );
    });
  });

  group('AnalysisVerdictBuilder', () {
    test('covers every CurrentMonthVerdictKind', () {
      final noData = verdictBuilder.buildCurrentMonth(
        monthReport: makeMonth(2026, 4, coverage: MonthCoverage.noData),
        daysElapsed: 10,
      );
      expect(noData.kind, CurrentMonthVerdictKind.noData);

      final sparse = verdictBuilder.buildCurrentMonth(
        monthReport: makeMonth(
          2026,
          4,
          coverage: MonthCoverage.data,
          txCount: 2,
          entries: [spendEntry(food, 50000, budget: 200000)],
        ),
        daysElapsed: 2,
      );
      expect(sparse.kind, CurrentMonthVerdictKind.sparse);

      // Config change alone flips sparse -> withinBudget
      const relaxedBuilder = AnalysisVerdictBuilder(
        currentConfig: CurrentMonthRuleConfig(
          minDaysElapsed: 1,
          minTransactions: 1,
        ),
      );
      expect(
        relaxedBuilder
            .buildCurrentMonth(
              monthReport: makeMonth(
                2026,
                4,
                coverage: MonthCoverage.data,
                txCount: 2,
                entries: [spendEntry(food, 50000, budget: 200000)],
              ),
              daysElapsed: 2,
            )
            .kind,
        CurrentMonthVerdictKind.withinBudget,
      );

      final noBudget = verdictBuilder.buildCurrentMonth(
        monthReport: makeMonth(
          2026,
          4,
          coverage: MonthCoverage.data,
          txCount: 6,
          entries: [spendEntry(shopping, 80000)],
        ),
        daysElapsed: 10,
      );
      expect(noBudget.kind, CurrentMonthVerdictKind.noBudget);

      final alreadyOver = verdictBuilder.buildCurrentMonth(
        monthReport: makeMonth(
          2026,
          4,
          coverage: MonthCoverage.data,
          txCount: 8,
          entries: [
            spendEntry(food, 250000, budget: 200000),
            spendEntry(savings, 900000, budget: 100000),
          ],
        ),
        daysElapsed: 15,
      );
      expect(alreadyOver.kind, CurrentMonthVerdictKind.alreadyOver);
      expect(alreadyOver.overMinor, 50000);
      expect(alreadyOver.topDriverCategoryId, 'food');

      final curve = ExpectedShareCurve(
        sourceMonths: const [YearMonth(2026, 2), YearMonth(2026, 3)],
        sharesByDay: {for (var d = 1; d <= 31; d++) d: d == 15 ? 0.40 : 0.50},
      );

      final ahead = verdictBuilder.buildCurrentMonth(
        monthReport: makeMonth(
          2026,
          4,
          coverage: MonthCoverage.data,
          txCount: 8,
          entries: [spendEntry(food, 120000, budget: 200000)],
        ),
        daysElapsed: 15,
        expectedShareCurve: curve,
      );
      expect(ahead.kind, CurrentMonthVerdictKind.aheadOfUsual);
      expect(ahead.topDriverCategoryId, 'food');

      final within = verdictBuilder.buildCurrentMonth(
        monthReport: makeMonth(
          2026,
          4,
          coverage: MonthCoverage.data,
          txCount: 8,
          entries: [spendEntry(food, 80000, budget: 200000)],
        ),
        daysElapsed: 15,
        expectedShareCurve: curve,
      );
      expect(within.kind, CurrentMonthVerdictKind.withinBudget);
      expect(within.remainingMinor, 120000);
    });

    test('covers every RangeVerdictKind', () {
      final budgets = [
        BudgetVersion(
          id: 'b1',
          effectiveFrom: DateTime.utc(2026, 1),
          lines: const [
            ReportBudgetLine(categoryId: 'food', amountMinor: 100000),
            ReportBudgetLine(categoryId: 'utilities', amountMinor: 400000),
          ],
        ),
      ];

      // 1. insufficientHistory (< 3 data months)
      final shortRange = reportBuilder.buildRange(
        start: const YearMonth(2026, 1),
        end: const YearMonth(2026, 2),
        currentMonth: const YearMonth(2026, 4),
        categories: categories,
        budgets: budgets,
        transactions: [
          ReportTransaction(
            id: '1',
            date: DateTime.utc(2026, 1, 5),
            categoryId: 'food',
            amountMinor: 80000,
          ),
        ],
      );
      expect(
        verdictBuilder.buildRange(shortRange).kind,
        RangeVerdictKind.insufficientHistory,
      );

      // 2. consistentPattern
      final consistentRange = reportBuilder.buildRange(
        start: const YearMonth(2026, 1),
        end: const YearMonth(2026, 3),
        currentMonth: const YearMonth(2026, 4),
        categories: categories,
        budgets: budgets,
        transactions: [
          for (final m in [1, 2, 3])
            ReportTransaction(
              id: 'c-$m',
              date: DateTime.utc(2026, m, 10),
              categoryId: 'food',
              amountMinor: 180000,
            ),
        ],
      );
      final consistentVerdict = verdictBuilder.buildRange(consistentRange);
      expect(consistentVerdict.kind, RangeVerdictKind.consistentPattern);
      expect(consistentVerdict.leadObservation?.category.id, 'food');

      // 3. risingPattern
      final risingRange = reportBuilder.buildRange(
        start: const YearMonth(2026, 1),
        end: const YearMonth(2026, 3),
        currentMonth: const YearMonth(2026, 4),
        categories: categories,
        budgets: budgets,
        transactions: [
          ReportTransaction(
            id: 'r1',
            date: DateTime.utc(2026, 1, 10),
            categoryId: 'utilities',
            amountMinor: 200000,
          ),
          ReportTransaction(
            id: 'r2',
            date: DateTime.utc(2026, 2, 10),
            categoryId: 'utilities',
            amountMinor: 260000,
          ),
          ReportTransaction(
            id: 'r3',
            date: DateTime.utc(2026, 3, 10),
            categoryId: 'utilities',
            amountMinor: 330000,
          ),
        ],
      );
      expect(
        verdictBuilder.buildRange(risingRange).kind,
        RangeVerdictKind.risingPattern,
      );

      // 4. oneOffSpike
      final oneOffRange = reportBuilder.buildRange(
        start: const YearMonth(2026, 1),
        end: const YearMonth(2026, 3),
        currentMonth: const YearMonth(2026, 4),
        categories: categories,
        budgets: budgets,
        transactions: [
          ReportTransaction(
            id: 'o1',
            date: DateTime.utc(2026, 1, 10),
            categoryId: 'utilities',
            amountMinor: 100000,
          ),
          ReportTransaction(
            id: 'o2',
            date: DateTime.utc(2026, 2, 10),
            categoryId: 'utilities',
            amountMinor: 110000,
          ),
          ReportTransaction(
            id: 'o3',
            date: DateTime.utc(2026, 3, 10),
            categoryId: 'utilities',
            amountMinor: 500000,
          ),
        ],
      );
      expect(
        verdictBuilder.buildRange(oneOffRange).kind,
        RangeVerdictKind.oneOffSpike,
      );

      // 5. steady
      final steadyRange = reportBuilder.buildRange(
        start: const YearMonth(2026, 1),
        end: const YearMonth(2026, 3),
        currentMonth: const YearMonth(2026, 4),
        categories: categories,
        budgets: budgets,
        transactions: [
          for (final m in [1, 2, 3])
            ReportTransaction(
              id: 's-$m',
              date: DateTime.utc(2026, m, 10),
              categoryId: 'food',
              amountMinor: 90000,
            ),
        ],
      );
      final steadyVerdict = verdictBuilder.buildRange(steadyRange);
      expect(steadyVerdict.kind, RangeVerdictKind.steady);
      expect(steadyVerdict.topCategoryId, 'food');
    });

    test('covers every MonthVerdictKind and keeps saving separate', () {
      expect(
        verdictBuilder
            .buildMonth(makeMonth(2026, 3, coverage: MonthCoverage.noData))
            .kind,
        MonthVerdictKind.noData,
      );
      expect(
        verdictBuilder
            .buildMonth(
              makeMonth(
                2026,
                3,
                coverage: MonthCoverage.data,
                entries: [spendEntry(shopping, 50000)],
              ),
            )
            .kind,
        MonthVerdictKind.noBudget,
      );

      final under = verdictBuilder.buildMonth(
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [
            spendEntry(food, 70000, budget: 100000),
            spendEntry(savings, 250000, budget: 50000),
          ],
        ),
      );
      expect(under.kind, MonthVerdictKind.underBudget);
      expect(under.absVarianceMinor, 30000);
      expect(under.topDriverCategoryId, 'food');

      final onBudget = verdictBuilder.buildMonth(
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [spendEntry(food, 100000, budget: 100000)],
        ),
      );
      expect(onBudget.kind, MonthVerdictKind.onBudget);

      final over = verdictBuilder.buildMonth(
        makeMonth(
          2026,
          3,
          coverage: MonthCoverage.data,
          entries: [
            spendEntry(food, 140000, budget: 100000),
            spendEntry(savings, 20000, budget: 100000),
          ],
        ),
      );
      expect(over.kind, MonthVerdictKind.overBudget);
      expect(over.absVarianceMinor, 40000);
      expect(over.topDriverCategoryId, 'food');
    });
  });
}
