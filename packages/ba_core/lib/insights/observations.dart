import '../report/read_models.dart';
import '../report/report.dart';

enum CategoryObservationKind { consistentlyLarge, rising, oneOff, none }

class ObservationConfig {
  final int minDataMonths;
  final int consistencyWindowMonths;
  final int consistencyMinMonths;
  final double consistencyOverBudgetFraction;
  final double topShareThreshold;
  final int risingWindowMonths;
  final double risingMinFraction;
  final double oneOffSpikeOverMedianFraction;
  final int minImpactMinor;

  const ObservationConfig({
    this.minDataMonths = 3,
    this.consistencyWindowMonths = 4,
    this.consistencyMinMonths = 3,
    this.consistencyOverBudgetFraction = 0.15,
    this.topShareThreshold = 0.25,
    this.risingWindowMonths = 3,
    this.risingMinFraction = 0.15,
    this.oneOffSpikeOverMedianFraction = 0.50,
    this.minImpactMinor = 50000,
  });
}

class CategoryObservation {
  final ReportCategory category;
  final CategoryObservationKind kind;
  final int impactMinor;
  final int dataMonthCount;
  final int averageMonthlySpentMinor;
  final int averageMonthlyBudgetMinor;
  final int? monthsOverCount;
  final int? windowMonthCount;
  final int? riseStartMinor;
  final int? riseEndMinor;
  final double? riseFraction;
  final YearMonth? spikeMonth;
  final int? spikeAmountMinor;
  final int? medianAmountMinor;

  const CategoryObservation({
    required this.category,
    required this.kind,
    required this.impactMinor,
    required this.dataMonthCount,
    required this.averageMonthlySpentMinor,
    required this.averageMonthlyBudgetMinor,
    this.monthsOverCount,
    this.windowMonthCount,
    this.riseStartMinor,
    this.riseEndMinor,
    this.riseFraction,
    this.spikeMonth,
    this.spikeAmountMinor,
    this.medianAmountMinor,
  });
}

class ObservationClassifier {
  const ObservationClassifier({this.config = const ObservationConfig()});

  final ObservationConfig config;

  CategoryObservation classifyCategory({
    required ReportCategory category,
    required List<MonthReport> months,
  }) {
    final dataMonths = months
        .where((m) => m.coverage == MonthCoverage.data)
        .toList()
      ..sort((a, b) => a.month.compareTo(b.month));
    final count = dataMonths.length;

    if (category.archived || category.isSaving || count < config.minDataMonths) {
      return _none(category: category, dataMonths: dataMonths);
    }

    final points = [
      for (final month in dataMonths)
        (
          month: month.month,
          spent: month.categoryReport(category.id)?.spentMinor ?? 0,
          budget: month.categoryReport(category.id)?.budgetMinor ?? 0,
          monthTotalSpent: month.totalSpentMinor,
        ),
    ];

    final totalSpent = points.fold<int>(0, (sum, p) => sum + p.spent);
    final totalBudget = points.fold<int>(0, (sum, p) => sum + p.budget);
    final avgSpent = (totalSpent / count).round();
    final avgBudget = (totalBudget / count).round();

    // Check single-month spike first so an odd month is never misread as rising or consistent.
    final sortedAmounts = [for (final p in points) p.spent]..sort();
    final median = _median(sortedAmounts);
    final spikeLimit = median * (1 + config.oneOffSpikeOverMedianFraction);
    final spikes = points
        .where(
          (p) =>
              p.spent > spikeLimit &&
              (p.spent - median) >= config.minImpactMinor,
        )
        .toList();
    if (spikes.length == 1) {
      final spike = spikes.single;
      return CategoryObservation(
        category: category,
        kind: CategoryObservationKind.oneOff,
        impactMinor: (spike.spent - median).round(),
        dataMonthCount: count,
        averageMonthlySpentMinor: avgSpent,
        averageMonthlyBudgetMinor: avgBudget,
        spikeMonth: spike.month,
        spikeAmountMinor: spike.spent,
        medianAmountMinor: median.round(),
      );
    }

    // Check consistentlyLarge across the last consistencyWindowMonths data months.
    final consistencyWindow = points.length <= config.consistencyWindowMonths
        ? points
        : points.sublist(points.length - config.consistencyWindowMonths);
    if (consistencyWindow.length >= config.consistencyMinMonths) {
      var budgetedOverCount = 0;
      var budgetedOverSum = 0;
      var topShareCount = 0;
      var topShareSpendSum = 0;
      for (final p in consistencyWindow) {
        if (p.budget > 0) {
          final over = p.spent - p.budget;
          if (over > p.budget * config.consistencyOverBudgetFraction &&
              over >= config.minImpactMinor) {
            budgetedOverCount++;
            budgetedOverSum += over;
          }
        } else if (p.monthTotalSpent > 0 &&
            p.spent >= config.minImpactMinor &&
            p.spent / p.monthTotalSpent > config.topShareThreshold) {
          topShareCount++;
          topShareSpendSum += p.spent;
        }
      }
      if (budgetedOverCount >= config.consistencyMinMonths) {
        return CategoryObservation(
          category: category,
          kind: CategoryObservationKind.consistentlyLarge,
          impactMinor: (budgetedOverSum / budgetedOverCount).round(),
          dataMonthCount: count,
          averageMonthlySpentMinor: avgSpent,
          averageMonthlyBudgetMinor: avgBudget,
          monthsOverCount: budgetedOverCount,
          windowMonthCount: consistencyWindow.length,
        );
      }
      if (topShareCount >= config.consistencyMinMonths) {
        return CategoryObservation(
          category: category,
          kind: CategoryObservationKind.consistentlyLarge,
          impactMinor: (topShareSpendSum / topShareCount).round(),
          dataMonthCount: count,
          averageMonthlySpentMinor: avgSpent,
          averageMonthlyBudgetMinor: avgBudget,
          monthsOverCount: topShareCount,
          windowMonthCount: consistencyWindow.length,
        );
      }
    }

    // Check rising across the last risingWindowMonths data months.
    if (points.length >= config.risingWindowMonths) {
      final risingWindow = points.sublist(
        points.length - config.risingWindowMonths,
      );
      var strictlyIncreasing = true;
      for (var i = 1; i < risingWindow.length; i++) {
        if (risingWindow[i].spent <= risingWindow[i - 1].spent) {
          strictlyIncreasing = false;
          break;
        }
      }
      if (strictlyIncreasing) {
        final start = risingWindow.first.spent;
        final end = risingWindow.last.spent;
        final delta = end - start;
        final exceedsFraction = start == 0
            ? true
            : delta > start * config.risingMinFraction;
        if (exceedsFraction && delta >= config.minImpactMinor) {
          return CategoryObservation(
            category: category,
            kind: CategoryObservationKind.rising,
            impactMinor: delta,
            dataMonthCount: count,
            averageMonthlySpentMinor: avgSpent,
            averageMonthlyBudgetMinor: avgBudget,
            riseStartMinor: start,
            riseEndMinor: end,
            riseFraction: start == 0 ? 1.0 : delta / start,
          );
        }
      }
    }

    return CategoryObservation(
      category: category,
      kind: CategoryObservationKind.none,
      impactMinor: 0,
      dataMonthCount: count,
      averageMonthlySpentMinor: avgSpent,
      averageMonthlyBudgetMinor: avgBudget,
    );
  }

  List<CategoryObservation> classifyRange(RangeReport range) {
    final results = <CategoryObservation>[];
    for (final entry in range.categories) {
      if (entry.category.archived || entry.category.isSaving) continue;
      final obs = classifyCategory(
        category: entry.category,
        months: range.months,
      );
      if (obs.kind != CategoryObservationKind.none) {
        results.add(obs);
      }
    }
    results.sort((a, b) {
      final priorityCmp = _priority(a.kind).compareTo(_priority(b.kind));
      if (priorityCmp != 0) return priorityCmp;
      final impactCmp = b.impactMinor.compareTo(a.impactMinor);
      if (impactCmp != 0) return impactCmp;
      return a.category.name.compareTo(b.category.name);
    });
    return List.unmodifiable(results);
  }

  CategoryObservation _none({
    required ReportCategory category,
    required List<MonthReport> dataMonths,
  }) {
    final count = dataMonths.length;
    if (count == 0) {
      return CategoryObservation(
        category: category,
        kind: CategoryObservationKind.none,
        impactMinor: 0,
        dataMonthCount: 0,
        averageMonthlySpentMinor: 0,
        averageMonthlyBudgetMinor: 0,
      );
    }
    var spentSum = 0;
    var budgetSum = 0;
    for (final month in dataMonths) {
      final entry = month.categoryReport(category.id);
      if (entry == null) continue;
      spentSum += entry.category.isSaving
          ? entry.setAsideMinor
          : entry.spentMinor;
      budgetSum += entry.budgetMinor;
    }
    return CategoryObservation(
      category: category,
      kind: CategoryObservationKind.none,
      impactMinor: 0,
      dataMonthCount: count,
      averageMonthlySpentMinor: (spentSum / count).round(),
      averageMonthlyBudgetMinor: (budgetSum / count).round(),
    );
  }

  int _priority(CategoryObservationKind kind) => switch (kind) {
    CategoryObservationKind.consistentlyLarge => 0,
    CategoryObservationKind.rising => 1,
    CategoryObservationKind.oneOff => 2,
    CategoryObservationKind.none => 3,
  };

  double _median(List<int> sorted) {
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[mid].toDouble();
    return (sorted[mid - 1] + sorted[mid]) / 2.0;
  }
}
