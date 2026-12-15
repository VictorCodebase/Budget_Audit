import 'read_models.dart';
import 'report.dart';

class YearMonth implements Comparable<YearMonth> {
  final int year;
  final int month;

  const YearMonth(this.year, this.month)
    : assert(month >= 1 && month <= 12, 'month must be between 1 and 12');

  factory YearMonth.fromDate(DateTime date) =>
      YearMonth(date.year, date.month);

  DateTime get startUtc => DateTime.utc(year, month);

  DateTime get endUtc =>
      DateTime.utc(year, month + 1).subtract(const Duration(milliseconds: 1));

  int get daysInMonth => DateTime.utc(year, month + 1, 0).day;

  YearMonth addMonths(int delta) {
    final normalized = DateTime.utc(year, month + delta);
    return YearMonth(normalized.year, normalized.month);
  }

  YearMonth get previous => addMonths(-1);

  YearMonth get next => addMonths(1);

  String get key =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  bool operator <(YearMonth other) => compareTo(other) < 0;
  bool operator <=(YearMonth other) => compareTo(other) <= 0;
  bool operator >(YearMonth other) => compareTo(other) > 0;
  bool operator >=(YearMonth other) => compareTo(other) >= 0;

  @override
  int compareTo(YearMonth other) {
    final yearCmp = year.compareTo(other.year);
    if (yearCmp != 0) return yearCmp;
    return month.compareTo(other.month);
  }

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => key;
}

class ReportGroup {
  final String id;
  final String name;
  final int sort;
  final String? color;

  const ReportGroup({
    required this.id,
    required this.name,
    this.sort = 0,
    this.color,
  });
}

class CategoryMonthReport {
  final ReportCategory category;
  final int budgetMinor;
  final int spentMinor;
  final int setAsideMinor;
  final int? varianceMinor;

  const CategoryMonthReport({
    required this.category,
    required this.budgetMinor,
    required this.spentMinor,
    required this.setAsideMinor,
    required this.varianceMinor,
  });

  bool get isBudgeted => !category.isSaving && budgetMinor > 0;

  bool get isUnbudgeted =>
      !category.isSaving && budgetMinor == 0 && spentMinor > 0;
}

class MonthReport {
  final YearMonth month;
  final MonthCoverage coverage;
  final int transactionCount;
  final BudgetVersion? budget;
  final bool backfilled;
  final int budgetedTargetMinor;
  final int budgetedSpentMinor;
  final int unbudgetedSpentMinor;
  final int totalSpentMinor;
  final int setAsideMinor;
  final int setAsideTargetMinor;
  final int varianceMinor;
  final List<CategoryMonthReport> categories;

  const MonthReport({
    required this.month,
    required this.coverage,
    required this.transactionCount,
    required this.budget,
    required this.backfilled,
    required this.budgetedTargetMinor,
    required this.budgetedSpentMinor,
    required this.unbudgetedSpentMinor,
    required this.totalSpentMinor,
    required this.setAsideMinor,
    required this.setAsideTargetMinor,
    required this.varianceMinor,
    required this.categories,
  });

  CategoryMonthReport? categoryReport(String categoryId) {
    for (final item in categories) {
      if (item.category.id == categoryId) return item;
    }
    return null;
  }

  int? categoryVariance(String categoryId) =>
      categoryReport(categoryId)?.varianceMinor;
}

class CategoryRangeReport {
  final ReportCategory category;
  final int totalSpentMinor;
  final int totalSetAsideMinor;
  final int totalBudgetMinor;
  final int unbudgetedSpentMinor;
  final int? varianceMinor;
  final int averageMonthlySpentMinor;
  final int averageMonthlySetAsideMinor;
  final int averageMonthlyBudgetMinor;

  const CategoryRangeReport({
    required this.category,
    required this.totalSpentMinor,
    required this.totalSetAsideMinor,
    required this.totalBudgetMinor,
    required this.unbudgetedSpentMinor,
    required this.varianceMinor,
    required this.averageMonthlySpentMinor,
    required this.averageMonthlySetAsideMinor,
    required this.averageMonthlyBudgetMinor,
  });

  bool get hasUnbudgetedSpend =>
      !category.isSaving && unbudgetedSpentMinor > 0;
}

class RangeReport {
  final YearMonth? start;
  final YearMonth? end;
  final List<MonthReport> months;
  final int totalMonthCount;
  final int dataMonthCount;
  final bool anyBackfilled;
  final int budgetedTargetMinor;
  final int budgetedSpentMinor;
  final int unbudgetedSpentMinor;
  final int totalSpentMinor;
  final int setAsideMinor;
  final int setAsideTargetMinor;
  final int varianceMinor;
  final int averageBudgetedTargetMinor;
  final int averageBudgetedSpentMinor;
  final int averageUnbudgetedSpentMinor;
  final int averageTotalSpentMinor;
  final int averageSetAsideMinor;
  final int averageSetAsideTargetMinor;
  final int averageVarianceMinor;
  final List<CategoryRangeReport> categories;

  const RangeReport({
    required this.start,
    required this.end,
    required this.months,
    required this.totalMonthCount,
    required this.dataMonthCount,
    required this.anyBackfilled,
    required this.budgetedTargetMinor,
    required this.budgetedSpentMinor,
    required this.unbudgetedSpentMinor,
    required this.totalSpentMinor,
    required this.setAsideMinor,
    required this.setAsideTargetMinor,
    required this.varianceMinor,
    required this.averageBudgetedTargetMinor,
    required this.averageBudgetedSpentMinor,
    required this.averageUnbudgetedSpentMinor,
    required this.averageTotalSpentMinor,
    required this.averageSetAsideMinor,
    required this.averageSetAsideTargetMinor,
    required this.averageVarianceMinor,
    required this.categories,
  });

  bool get isEmpty => months.isEmpty;
}

class ExpectedShareCurve {
  final List<YearMonth> sourceMonths;
  final Map<int, double> sharesByDay;

  const ExpectedShareCurve({
    required this.sourceMonths,
    required this.sharesByDay,
  });

  double shareForDay(int day) {
    final clamped = day < 1 ? 1 : (day > 31 ? 31 : day);
    return sharesByDay[clamped] ?? 0;
  }
}

class CategoryMatrixCell {
  final YearMonth month;
  final MonthCoverage coverage;
  final int spentMinor;
  final int budgetMinor;
  final bool isOverBudget;
  final bool isUnbudgeted;

  const CategoryMatrixCell({
    required this.month,
    required this.coverage,
    required this.spentMinor,
    required this.budgetMinor,
    required this.isOverBudget,
    required this.isUnbudgeted,
  });
}

class CategoryMatrixRow {
  final ReportCategory category;
  final List<CategoryMatrixCell> cells;
  final int totalSpentMinor;
  final int averageMonthlySpentMinor;

  const CategoryMatrixRow({
    required this.category,
    required this.cells,
    required this.totalSpentMinor,
    required this.averageMonthlySpentMinor,
  });
}

class CategoryMonthMatrix {
  final List<YearMonth> months;
  final List<MonthCoverage> monthCoverages;
  final int dataMonthCount;
  final List<CategoryMatrixRow> rows;

  const CategoryMonthMatrix({
    required this.months,
    required this.monthCoverages,
    required this.dataMonthCount,
    required this.rows,
  });
}

enum GroupShareKind { group, ungrouped, unbudgeted }

class GroupShare {
  final GroupShareKind kind;
  final String? groupId;
  final String label;
  final String? colorHex;
  final int totalMinor;
  final int averageMonthlyMinor;
  final double share;

  const GroupShare({
    required this.kind,
    this.groupId,
    required this.label,
    this.colorHex,
    required this.totalMinor,
    required this.averageMonthlyMinor,
    required this.share,
  });
}

class AnalysisReportBuilder {
  const AnalysisReportBuilder({
    this.resolver = const BudgetResolver(),
    this.readModels = const ReportReadModels(),
  });

  final BudgetResolver resolver;
  final ReportReadModels readModels;

  MonthReport buildMonth({
    required YearMonth month,
    required List<ReportCategory> categories,
    required List<BudgetVersion> budgets,
    required List<ReportTransaction> transactions,
    DateTime? asOf,
  }) {
    final monthStart = month.startUtc;
    final monthEnd = month.endUtc;
    final effectiveEnd = asOf != null && asOf.isBefore(monthEnd)
        ? asOf
        : monthEnd;
    final resolved = effectiveEnd.isBefore(monthStart)
        ? null
        : resolver.resolveWithOrigin(date: effectiveEnd, budgets: budgets);
    final budgetLines = <String, int>{};
    for (final line in resolved?.budget.lines ?? const <ReportBudgetLine>[]) {
      budgetLines[line.categoryId] = line.amountMinor;
    }

    final categoriesById = {
      for (final category in categories) category.id: category,
    };
    final spentByCategory = <String, int>{};
    final setAsideByCategory = <String, int>{};
    var transactionCount = 0;

    for (final transaction in transactions) {
      if (transaction.deleted) continue;
      if (transaction.date.isBefore(monthStart) ||
          transaction.date.isAfter(effectiveEnd)) {
        continue;
      }
      final category = categoriesById[transaction.categoryId];
      if (category == null) continue;
      transactionCount++;
      if (category.isSaving) {
        setAsideByCategory.update(
          category.id,
          (value) => value + transaction.amountMinor,
          ifAbsent: () => transaction.amountMinor,
        );
      } else {
        spentByCategory.update(
          category.id,
          (value) => value + transaction.amountMinor,
          ifAbsent: () => transaction.amountMinor,
        );
      }
    }

    final coverage = transactionCount > 0
        ? MonthCoverage.data
        : MonthCoverage.noData;

    var budgetedTarget = 0;
    var budgetedSpent = 0;
    var unbudgetedSpent = 0;
    var setAside = 0;
    var setAsideTarget = 0;
    var totalVariance = 0;

    final categoryReports = <CategoryMonthReport>[];
    for (final category in categories) {
      final budget = budgetLines[category.id] ?? 0;
      final spent = spentByCategory[category.id] ?? 0;
      final saved = setAsideByCategory[category.id] ?? 0;
      if (category.archived && budget == 0 && spent == 0 && saved == 0) {
        continue;
      }

      if (category.isSaving) {
        if (coverage == MonthCoverage.data) {
          setAsideTarget += budget;
          setAside += saved;
        }
        categoryReports.add(
          CategoryMonthReport(
            category: category,
            budgetMinor: budget,
            spentMinor: 0,
            setAsideMinor: saved,
            varianceMinor: null,
          ),
        );
        continue;
      }

      int? categoryVariance;
      if (coverage == MonthCoverage.data) {
        if (budget > 0) {
          budgetedTarget += budget;
          budgetedSpent += spent;
          categoryVariance = spent - budget;
          totalVariance += categoryVariance;
        } else {
          unbudgetedSpent += spent;
        }
      }

      categoryReports.add(
        CategoryMonthReport(
          category: category,
          budgetMinor: budget,
          spentMinor: spent,
          setAsideMinor: 0,
          varianceMinor: categoryVariance,
        ),
      );
    }

    categoryReports.sort((a, b) => a.category.name.compareTo(b.category.name));

    return MonthReport(
      month: month,
      coverage: coverage,
      transactionCount: transactionCount,
      budget: resolved?.budget,
      backfilled: resolved?.backfilled ?? false,
      budgetedTargetMinor: budgetedTarget,
      budgetedSpentMinor: budgetedSpent,
      unbudgetedSpentMinor: unbudgetedSpent,
      totalSpentMinor: budgetedSpent + unbudgetedSpent,
      setAsideMinor: setAside,
      setAsideTargetMinor: setAsideTarget,
      varianceMinor: totalVariance,
      categories: List.unmodifiable(categoryReports),
    );
  }

  RangeReport buildRange({
    required YearMonth start,
    required YearMonth end,
    required YearMonth currentMonth,
    required List<ReportCategory> categories,
    required List<BudgetVersion> budgets,
    required List<ReportTransaction> transactions,
  }) {
    final latestComplete = currentMonth.previous;
    final clampedEnd = end > latestComplete ? latestComplete : end;
    if (clampedEnd < start) {
      return _emptyRange();
    }

    final months = <MonthReport>[];
    for (var m = start; m <= clampedEnd; m = m.next) {
      months.add(
        buildMonth(
          month: m,
          categories: categories,
          budgets: budgets,
          transactions: transactions,
        ),
      );
    }

    return _aggregateRange(
      start: start,
      end: clampedEnd,
      months: months,
      categories: categories,
    );
  }

  RangeReport buildRecentCompleteMonths({
    required int monthCount,
    required DateTime now,
    required List<ReportCategory> categories,
    required List<BudgetVersion> budgets,
    required List<ReportTransaction> transactions,
  }) {
    if (monthCount <= 0) return _emptyRange();
    final currentMonth = YearMonth.fromDate(now);
    final end = currentMonth.previous;
    final start = end.addMonths(-(monthCount - 1));
    return buildRange(
      start: start,
      end: end,
      currentMonth: currentMonth,
      categories: categories,
      budgets: budgets,
      transactions: transactions,
    );
  }

  RangeReport buildAllCompleteMonths({
    required DateTime now,
    required List<ReportCategory> categories,
    required List<BudgetVersion> budgets,
    required List<ReportTransaction> transactions,
  }) {
    final currentMonth = YearMonth.fromDate(now);
    YearMonth? earliest;
    for (final transaction in transactions) {
      if (transaction.deleted) continue;
      final ym = YearMonth.fromDate(transaction.date);
      if (ym >= currentMonth) continue;
      if (earliest == null || ym < earliest) {
        earliest = ym;
      }
    }
    if (earliest == null) return _emptyRange();
    return buildRange(
      start: earliest,
      end: currentMonth.previous,
      currentMonth: currentMonth,
      categories: categories,
      budgets: budgets,
      transactions: transactions,
    );
  }

  int monthVariance(MonthReport month) => month.varianceMinor;

  int? usualAverage(
    String categoryId,
    List<MonthReport> completeMonths, {
    YearMonth? excludeMonth,
  }) {
    final usable = completeMonths
        .where(
          (m) =>
              m.coverage == MonthCoverage.data &&
              (excludeMonth == null || m.month != excludeMonth),
        )
        .toList();
    if (usable.isEmpty) return null;
    var total = 0;
    for (final month in usable) {
      final entry = month.categoryReport(categoryId);
      if (entry == null) continue;
      total += entry.category.isSaving ? entry.setAsideMinor : entry.spentMinor;
    }
    return (total / usable.length).round();
  }

  List<DailyCumulativePoint> dailyCumulative(
    YearMonth month, {
    required List<ReportTransactionDetail> transactions,
    required List<ReportCategory> categories,
    DateTime? asOf,
  }) {
    final savingIds = {
      for (final category in categories)
        if (category.isSaving) category.id,
    };
    final monthStart = month.startUtc;
    final monthEndDay = DateTime.utc(month.year, month.month, month.daysInMonth);
    final asOfDay = asOf == null
        ? null
        : DateTime.utc(asOf.year, asOf.month, asOf.day);
    final effectiveEnd = asOfDay != null && asOfDay.isBefore(monthEndDay)
        ? asOfDay
        : monthEndDay;
    if (effectiveEnd.isBefore(monthStart)) return const [];

    final spendingOnly = transactions
        .where((tx) => !tx.deleted && !savingIds.contains(tx.categoryId))
        .toList();
    return readModels.dailyCumulativeSpend(
      start: monthStart,
      end: effectiveEnd,
      transactions: spendingOnly,
    );
  }

  ExpectedShareCurve? expectedShareByDay({
    required YearMonth currentMonth,
    required List<ReportCategory> categories,
    required List<BudgetVersion> budgets,
    required List<ReportTransaction> transactions,
    int maxHistoryMonths = 3,
  }) {
    final candidateMonths = <YearMonth>{};
    for (final tx in transactions) {
      if (tx.deleted) continue;
      final ym = YearMonth.fromDate(tx.date);
      if (ym < currentMonth) {
        candidateMonths.add(ym);
      }
    }
    final sortedMonths = candidateMonths.toList()
      ..sort((a, b) => b.compareTo(a));

    final usable = <({MonthReport report, List<double> cumulativeShares})>[];
    final categoriesById = {
      for (final category in categories) category.id: category,
    };

    for (final ym in sortedMonths) {
      final monthReport = buildMonth(
        month: ym,
        categories: categories,
        budgets: budgets,
        transactions: transactions,
      );
      if (monthReport.coverage != MonthCoverage.data ||
          monthReport.budgetedTargetMinor <= 0) {
        continue;
      }

      final budgetedIds = {
        for (final entry in monthReport.categories)
          if (entry.isBudgeted) entry.category.id,
      };
      final dailySpend = List<int>.filled(ym.daysInMonth, 0);
      for (final tx in transactions) {
        if (tx.deleted) continue;
        if (YearMonth.fromDate(tx.date) != ym) continue;
        final cat = categoriesById[tx.categoryId];
        if (cat == null || cat.isSaving || !budgetedIds.contains(cat.id)) {
          continue;
        }
        dailySpend[tx.date.day - 1] += tx.amountMinor;
      }

      final shares = <double>[];
      var running = 0;
      for (var dayIndex = 0; dayIndex < ym.daysInMonth; dayIndex++) {
        running += dailySpend[dayIndex];
        shares.add(running / monthReport.budgetedTargetMinor);
      }
      usable.add((report: monthReport, cumulativeShares: shares));
      if (usable.length >= maxHistoryMonths) break;
    }

    if (usable.length < 2) return null;

    final sharesByDay = <int, double>{};
    for (var day = 1; day <= 31; day++) {
      final values = [
        for (final item in usable)
          item.cumulativeShares[
              (day <= item.cumulativeShares.length
                      ? day
                      : item.cumulativeShares.length) -
                  1],
      ]..sort();
      sharesByDay[day] = _median(values);
    }

    return ExpectedShareCurve(
      sourceMonths: List.unmodifiable([
        for (final item in usable.reversed) item.report.month,
      ]),
      sharesByDay: Map.unmodifiable(sharesByDay),
    );
  }

  CategoryMonthMatrix categoryMonthMatrix(RangeReport range) {
    final months = [for (final m in range.months) m.month];
    final coverages = [for (final m in range.months) m.coverage];
    final rows = <CategoryMatrixRow>[];

    for (final categorySummary in range.categories) {
      if (categorySummary.category.isSaving) continue;
      if (categorySummary.category.archived &&
          categorySummary.totalSpentMinor == 0 &&
          categorySummary.totalBudgetMinor == 0) {
        continue;
      }
      final cells = <CategoryMatrixCell>[];
      for (final monthReport in range.months) {
        final entry = monthReport.categoryReport(categorySummary.category.id);
        final spent = monthReport.coverage == MonthCoverage.data
            ? (entry?.spentMinor ?? 0)
            : 0;
        final budget = monthReport.coverage == MonthCoverage.data
            ? (entry?.budgetMinor ?? 0)
            : 0;
        cells.add(
          CategoryMatrixCell(
            month: monthReport.month,
            coverage: monthReport.coverage,
            spentMinor: spent,
            budgetMinor: budget,
            isOverBudget:
                monthReport.coverage == MonthCoverage.data &&
                budget > 0 &&
                spent > budget,
            isUnbudgeted:
                monthReport.coverage == MonthCoverage.data &&
                budget == 0 &&
                spent > 0,
          ),
        );
      }
      rows.add(
        CategoryMatrixRow(
          category: categorySummary.category,
          cells: List.unmodifiable(cells),
          totalSpentMinor: categorySummary.totalSpentMinor,
          averageMonthlySpentMinor: categorySummary.averageMonthlySpentMinor,
        ),
      );
    }

    rows.sort((a, b) {
      final totalCmp = b.totalSpentMinor.compareTo(a.totalSpentMinor);
      if (totalCmp != 0) return totalCmp;
      return a.category.name.compareTo(b.category.name);
    });

    return CategoryMonthMatrix(
      months: List.unmodifiable(months),
      monthCoverages: List.unmodifiable(coverages),
      dataMonthCount: range.dataMonthCount,
      rows: List.unmodifiable(rows),
    );
  }

  List<ReportTransactionDetail> topTransactions(
    YearMonth month, {
    required List<ReportTransactionDetail> transactions,
    required List<ReportCategory> categories,
    int limit = 3,
    DateTime? asOf,
  }) {
    if (limit <= 0) return const [];
    final savingIds = {
      for (final category in categories)
        if (category.isSaving) category.id,
    };
    final monthStart = month.startUtc;
    final monthEnd = month.endUtc;
    final effectiveEnd = asOf != null && asOf.isBefore(monthEnd)
        ? asOf
        : monthEnd;
    if (effectiveEnd.isBefore(monthStart)) return const [];

    final filtered = transactions
        .where(
          (tx) =>
              !tx.deleted &&
              !savingIds.contains(tx.categoryId) &&
              !tx.date.isBefore(monthStart) &&
              !tx.date.isAfter(effectiveEnd),
        )
        .toList()
      ..sort((a, b) {
        final amountCmp = b.amountMinor.compareTo(a.amountMinor);
        if (amountCmp != 0) return amountCmp;
        final dateCmp = b.date.compareTo(a.date);
        if (dateCmp != 0) return dateCmp;
        return a.id.compareTo(b.id);
      });

    return List.unmodifiable(filtered.take(limit));
  }

  List<GroupShare> groupShares(
    RangeReport range, {
    required List<ReportGroup> groups,
  }) {
    if (range.totalSpentMinor <= 0) return const [];
    final groupsById = {for (final group in groups) group.id: group};
    final byGroup = <String, int>{};
    var ungroupedBudgeted = 0;
    var unbudgetedTotal = 0;

    for (final monthReport in range.months) {
      if (monthReport.coverage != MonthCoverage.data) continue;
      for (final entry in monthReport.categories) {
        if (entry.category.isSaving || entry.spentMinor == 0) continue;
        if (!entry.isBudgeted) {
          unbudgetedTotal += entry.spentMinor;
          continue;
        }
        final groupId = entry.category.groupId;
        if (groupId != null && groupsById.containsKey(groupId)) {
          byGroup.update(
            groupId,
            (value) => value + entry.spentMinor,
            ifAbsent: () => entry.spentMinor,
          );
        } else {
          ungroupedBudgeted += entry.spentMinor;
        }
      }
    }

    int avg(int total) =>
        range.dataMonthCount == 0 ? 0 : (total / range.dataMonthCount).round();
    double shareOf(int total) => total / range.totalSpentMinor;

    final groupShares = <GroupShare>[];
    for (final entry in byGroup.entries) {
      final group = groupsById[entry.key]!;
      groupShares.add(
        GroupShare(
          kind: GroupShareKind.group,
          groupId: group.id,
          label: group.name,
          colorHex: group.color,
          totalMinor: entry.value,
          averageMonthlyMinor: avg(entry.value),
          share: shareOf(entry.value),
        ),
      );
    }
    groupShares.sort((a, b) {
      final amountCmp = b.totalMinor.compareTo(a.totalMinor);
      if (amountCmp != 0) return amountCmp;
      final sortA = groupsById[a.groupId]?.sort ?? 0;
      final sortB = groupsById[b.groupId]?.sort ?? 0;
      final sortCmp = sortA.compareTo(sortB);
      if (sortCmp != 0) return sortCmp;
      return a.label.compareTo(b.label);
    });

    if (ungroupedBudgeted > 0) {
      groupShares.add(
        GroupShare(
          kind: GroupShareKind.ungrouped,
          label: 'Ungrouped',
          totalMinor: ungroupedBudgeted,
          averageMonthlyMinor: avg(ungroupedBudgeted),
          share: shareOf(ungroupedBudgeted),
        ),
      );
    }
    if (unbudgetedTotal > 0) {
      groupShares.add(
        GroupShare(
          kind: GroupShareKind.unbudgeted,
          label: 'Not in your budget',
          totalMinor: unbudgetedTotal,
          averageMonthlyMinor: avg(unbudgetedTotal),
          share: shareOf(unbudgetedTotal),
        ),
      );
    }

    return List.unmodifiable(groupShares);
  }

  RangeReport _aggregateRange({
    required YearMonth start,
    required YearMonth end,
    required List<MonthReport> months,
    required List<ReportCategory> categories,
  }) {
    final dataMonths = months
        .where((m) => m.coverage == MonthCoverage.data)
        .toList();
    final dataCount = dataMonths.length;
    final anyBackfilled = dataMonths.any((m) => m.backfilled);

    var budgetedTarget = 0;
    var budgetedSpent = 0;
    var unbudgetedSpent = 0;
    var setAside = 0;
    var setAsideTarget = 0;
    var totalVariance = 0;

    for (final month in months) {
      totalVariance += month.varianceMinor;
      if (month.coverage != MonthCoverage.data) continue;
      budgetedTarget += month.budgetedTargetMinor;
      budgetedSpent += month.budgetedSpentMinor;
      unbudgetedSpent += month.unbudgetedSpentMinor;
      setAside += month.setAsideMinor;
      setAsideTarget += month.setAsideTargetMinor;
    }

    final categoryTotals = <String, _CategoryRangeAccumulator>{};
    for (final category in categories) {
      categoryTotals[category.id] = _CategoryRangeAccumulator(category);
    }
    for (final month in dataMonths) {
      for (final entry in month.categories) {
        final acc = categoryTotals.putIfAbsent(
          entry.category.id,
          () => _CategoryRangeAccumulator(entry.category),
        );
        acc.totalSpent += entry.spentMinor;
        acc.totalSetAside += entry.setAsideMinor;
        acc.totalBudget += entry.budgetMinor;
        if (entry.isUnbudgeted) {
          acc.unbudgetedSpent += entry.spentMinor;
        }
        if (entry.varianceMinor != null) {
          acc.varianceSum = (acc.varianceSum ?? 0) + entry.varianceMinor!;
        }
      }
    }

    int avg(int total) => dataCount == 0 ? 0 : (total / dataCount).round();

    final categoryReports = <CategoryRangeReport>[];
    for (final acc in categoryTotals.values) {
      if (acc.category.archived &&
          acc.totalSpent == 0 &&
          acc.totalSetAside == 0 &&
          acc.totalBudget == 0) {
        continue;
      }
      categoryReports.add(
        CategoryRangeReport(
          category: acc.category,
          totalSpentMinor: acc.totalSpent,
          totalSetAsideMinor: acc.totalSetAside,
          totalBudgetMinor: acc.totalBudget,
          unbudgetedSpentMinor: acc.unbudgetedSpent,
          varianceMinor: acc.varianceSum,
          averageMonthlySpentMinor: avg(acc.totalSpent),
          averageMonthlySetAsideMinor: avg(acc.totalSetAside),
          averageMonthlyBudgetMinor: avg(acc.totalBudget),
        ),
      );
    }
    categoryReports.sort((a, b) => a.category.name.compareTo(b.category.name));

    final totalSpent = budgetedSpent + unbudgetedSpent;
    return RangeReport(
      start: start,
      end: end,
      months: List.unmodifiable(months),
      totalMonthCount: months.length,
      dataMonthCount: dataCount,
      anyBackfilled: anyBackfilled,
      budgetedTargetMinor: budgetedTarget,
      budgetedSpentMinor: budgetedSpent,
      unbudgetedSpentMinor: unbudgetedSpent,
      totalSpentMinor: totalSpent,
      setAsideMinor: setAside,
      setAsideTargetMinor: setAsideTarget,
      varianceMinor: totalVariance,
      averageBudgetedTargetMinor: avg(budgetedTarget),
      averageBudgetedSpentMinor: avg(budgetedSpent),
      averageUnbudgetedSpentMinor: avg(unbudgetedSpent),
      averageTotalSpentMinor: avg(totalSpent),
      averageSetAsideMinor: avg(setAside),
      averageSetAsideTargetMinor: avg(setAsideTarget),
      averageVarianceMinor: avg(totalVariance),
      categories: List.unmodifiable(categoryReports),
    );
  }

  RangeReport _emptyRange() => const RangeReport(
    start: null,
    end: null,
    months: [],
    totalMonthCount: 0,
    dataMonthCount: 0,
    anyBackfilled: false,
    budgetedTargetMinor: 0,
    budgetedSpentMinor: 0,
    unbudgetedSpentMinor: 0,
    totalSpentMinor: 0,
    setAsideMinor: 0,
    setAsideTargetMinor: 0,
    varianceMinor: 0,
    averageBudgetedTargetMinor: 0,
    averageBudgetedSpentMinor: 0,
    averageUnbudgetedSpentMinor: 0,
    averageTotalSpentMinor: 0,
    averageSetAsideMinor: 0,
    averageSetAsideTargetMinor: 0,
    averageVarianceMinor: 0,
    categories: [],
  );

  double _median(List<double> sorted) {
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[mid];
    return (sorted[mid - 1] + sorted[mid]) / 2.0;
  }
}

class _CategoryRangeAccumulator {
  _CategoryRangeAccumulator(this.category);

  final ReportCategory category;
  int totalSpent = 0;
  int totalSetAside = 0;
  int totalBudget = 0;
  int unbudgetedSpent = 0;
  int? varianceSum;
}
