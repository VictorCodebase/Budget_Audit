import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

void main() {
  const engine = InsightEngine();

  test('projects current spend and returns a typed pace target', () {
    final current = _period(
      DateTime.utc(2026, 3, 1),
      DateTime.utc(2026, 3, 31),
      spend: const {'food': 150000},
      budget: const {'food': 200000},
      asOf: DateTime.utc(2026, 3, 15),
    );

    final result = engine.build(current: current, history: const []);

    expect(result.comparisonsAvailable, isFalse);
    expect(result.analysis.single.kind, InsightKind.pace);
    expect(result.analysis.single.impactMinor, 110000);
    expect(result.analysis.single.facts.projectedSpendMinor, 310000);
    expect(
      result.analysis.single.target.kind,
      InsightTargetKind.categoryTransactions,
    );
    expect(result.analysis.single.target.categoryId, 'food');
  });

  test('attributes movers to their highest-spend vendor', () {
    final current = _period(
      DateTime.utc(2026, 3, 1),
      DateTime.utc(2026, 3, 31),
      spend: const {'food': 250000},
      budget: const {'food': 250000},
      vendors: const [
        (
          categoryId: 'food',
          vendor: InsightVendorSpend(
            vendorId: 'shop-a',
            vendorName: 'Shop A',
            amountMinor: 175000,
          ),
        ),
        (
          categoryId: 'food',
          vendor: InsightVendorSpend(
            vendorId: 'shop-b',
            vendorName: 'Shop B',
            amountMinor: 75000,
          ),
        ),
      ],
    );
    final history = [
      _period(
        DateTime.utc(2026, 1, 1),
        DateTime.utc(2026, 1, 31),
        spend: const {'food': 100000},
        budget: const {'food': 250000},
      ),
      _period(
        DateTime.utc(2026, 2, 1),
        DateTime.utc(2026, 2, 28),
        spend: const {'food': 120000},
        budget: const {'food': 250000},
      ),
    ];

    final result = engine.build(current: current, history: history);

    expect(result.comparisonsAvailable, isTrue);
    expect(result.analysis.single.kind, InsightKind.biggestMover);
    expect(result.analysis.single.impactMinor, 130000);
    expect(result.analysis.single.facts.topVendorName, 'Shop A');
    expect(
      result.analysis.single.target.kind,
      InsightTargetKind.vendorTransactions,
    );
    expect(result.analysis.single.target.vendorId, 'shop-a');
  });

  test('does not make comparison insights before two complete periods', () {
    final current = _period(
      DateTime.utc(2026, 3, 1),
      DateTime.utc(2026, 3, 31),
      spend: const {'food': 250000},
      budget: const {'food': 250000},
    );
    final history = [
      _period(
        DateTime.utc(2026, 2, 1),
        DateTime.utc(2026, 2, 28),
        spend: const {'food': 100000},
        budget: const {'food': 250000},
      ),
    ];

    final result = engine.build(current: current, history: history);

    expect(result.comparisonsAvailable, isFalse);
    expect(result.analysis, isEmpty);
  });

  test('emits unbudgeted and under-budget insights with typed targets', () {
    final current = _period(
      DateTime.utc(2026, 3, 1),
      DateTime.utc(2026, 3, 31),
      spend: const {'misc': 100000, 'rent': 100000},
      budget: const {'rent': 250000},
      unbudgeted: const {'misc': 100000},
    );

    final result = engine.build(current: current, history: const []);
    final unbudgeted = result.analysis.firstWhere(
      (item) => item.kind == InsightKind.unbudgeted,
    );
    final win = result.analysis.firstWhere(
      (item) => item.kind == InsightKind.win,
    );

    expect(unbudgeted.target.kind, InsightTargetKind.unbudgetedTransactions);
    expect(win.target.categoryId, 'rent');
    expect(result.home, hasLength(2));
  });

  test(
    'excludes categories with fixed spend across three complete periods',
    () {
      final current = _period(
        DateTime.utc(2026, 4, 1),
        DateTime.utc(2026, 4, 30),
        spend: const {'rent': 100000},
        budget: const {'rent': 50000},
      );
      final history = [
        _period(
          DateTime.utc(2026, 1, 1),
          DateTime.utc(2026, 1, 31),
          spend: const {'rent': 100000},
          budget: const {'rent': 150000},
        ),
        _period(
          DateTime.utc(2026, 2, 1),
          DateTime.utc(2026, 2, 28),
          spend: const {'rent': 104000},
          budget: const {'rent': 150000},
        ),
        _period(
          DateTime.utc(2026, 3, 1),
          DateTime.utc(2026, 3, 31),
          spend: const {'rent': 102000},
          budget: const {'rent': 150000},
        ),
      ];

      final result = engine.build(current: current, history: history);

      expect(result.analysis, isEmpty);
    },
  );

  test(
    'rolls same-kind categories into one Home card and ranks deterministically',
    () {
      final current = _period(
        DateTime.utc(2026, 3, 1),
        DateTime.utc(2026, 3, 31),
        spend: const {'z-food': 150000, 'a-transport': 150000},
        budget: const {'z-food': 50000, 'a-transport': 50000},
        activity: const {'z-food': '2026-03-20', 'a-transport': '2026-03-25'},
      );

      final result = engine.build(current: current, history: const []);

      expect(result.analysis.map((item) => item.subjectId), [
        'a-transport',
        'z-food',
      ]);
      expect(result.home, hasLength(1));
      expect(result.home.single.kind, InsightKind.pace);
      expect(result.home.single.subjectId, 'a-transport');
      expect(result.home.single.extraCount, 1);
    },
  );

  test('uses the named KES and percentage thresholds', () {
    final current = _period(
      DateTime.utc(2026, 3, 1),
      DateTime.utc(2026, 3, 31),
      spend: const {'food': 104000},
      budget: const {'food': 100000},
    );

    final result = engine.build(current: current, history: const []);

    expect(result.analysis, isEmpty);
    expect(InsightEngine.minimumImpactMinor, 50000);
    expect(InsightEngine.minimumPercentage, 10);
  });
}

InsightPeriod _period(
  DateTime start,
  DateTime end, {
  required Map<String, int> spend,
  required Map<String, int> budget,
  DateTime? asOf,
  Map<String, String> activity = const {},
  Map<String, int> unbudgeted = const {},
  List<({String categoryId, InsightVendorSpend vendor})> vendors = const [],
}) {
  final ids = {...spend.keys, ...budget.keys};
  final categories = ids.map((id) {
    final categorySpend = spend[id] ?? 0;
    final categoryBudget = budget[id] ?? 0;
    return CategoryReport(
      category: ReportCategory(
        id: id,
        name: id
            .split('-')
            .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
            .join(' '),
        isSaving: false,
      ),
      budgetMinor: categoryBudget,
      spentMinor: categorySpend,
      setAsideMinor: 0,
      remainingMinor: categoryBudget - categorySpend,
    );
  }).toList();
  final report = Report(
    start: start,
    end: end,
    spentMinor: categories.fold(0, (total, item) => total + item.spentMinor),
    setAsideMinor: 0,
    budgetMinor: categories.fold(0, (total, item) => total + item.budgetMinor),
    remainingMinor: categories.fold(
      0,
      (total, item) => total + item.remainingMinor,
    ),
    unbudgetedSpendMinor: unbudgeted.values.fold(0, (a, b) => a + b),
    categories: categories,
  );
  return InsightPeriod(
    report: report,
    asOf: asOf,
    unbudgetedByCategory: unbudgeted,
    lastActivityByCategory: {
      for (final entry in activity.entries)
        entry.key: DateTime.parse('${entry.value}T00:00:00Z'),
    },
    vendorSpend: vendors,
  );
}
