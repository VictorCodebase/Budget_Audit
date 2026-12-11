import '../insights/observations.dart';
import 'analysis_report.dart';
import 'read_models.dart';
import 'report.dart';

class CurrentMonthRuleConfig {
  final int minDaysElapsed;
  final int minTransactions;
  final double paceAheadTolerance;

  const CurrentMonthRuleConfig({
    this.minDaysElapsed = 4,
    this.minTransactions = 5,
    this.paceAheadTolerance = 0.05,
  });
}

enum CurrentMonthVerdictKind {
  noData,
  sparse,
  noBudget,
  alreadyOver,
  aheadOfUsual,
  withinBudget,
}

class CurrentMonthVerdict {
  final YearMonth month;
  final CurrentMonthVerdictKind kind;
  final int daysElapsed;
  final int transactionCount;
  final int spentMinor;
  final int budgetMinor;
  final int remainingMinor;
  final int overMinor;
  final int unbudgetedSpentMinor;
  final int setAsideMinor;
  final double? actualShare;
  final double? expectedShare;
  final String? topDriverCategoryId;
  final String? topDriverCategoryName;
  final int? topDriverAmountMinor;

  const CurrentMonthVerdict({
    required this.month,
    required this.kind,
    required this.daysElapsed,
    required this.transactionCount,
    required this.spentMinor,
    required this.budgetMinor,
    required this.remainingMinor,
    required this.overMinor,
    required this.unbudgetedSpentMinor,
    required this.setAsideMinor,
    this.actualShare,
    this.expectedShare,
    this.topDriverCategoryId,
    this.topDriverCategoryName,
    this.topDriverAmountMinor,
  });
}

enum RangeVerdictKind {
  insufficientHistory,
  consistentPattern,
  risingPattern,
  oneOffSpike,
  steady,
}

class RangeVerdict {
  final RangeVerdictKind kind;
  final int totalMonthCount;
  final int dataMonthCount;
  final int requiredMonthCount;
  final int averageMonthlySpentMinor;
  final bool anyBackfilled;
  final CategoryObservation? leadObservation;
  final int extraObservationCount;
  final String? topCategoryId;
  final String? topCategoryName;
  final int? topCategoryAverageMinor;

  const RangeVerdict({
    required this.kind,
    required this.totalMonthCount,
    required this.dataMonthCount,
    required this.requiredMonthCount,
    required this.averageMonthlySpentMinor,
    required this.anyBackfilled,
    this.leadObservation,
    this.extraObservationCount = 0,
    this.topCategoryId,
    this.topCategoryName,
    this.topCategoryAverageMinor,
  });
}

enum MonthVerdictKind { noData, noBudget, underBudget, onBudget, overBudget }

class MonthVerdict {
  final YearMonth month;
  final MonthVerdictKind kind;
  final bool backfilled;
  final int spentMinor;
  final int budgetMinor;
  final int varianceMinor;
  final int absVarianceMinor;
  final int unbudgetedSpentMinor;
  final int setAsideMinor;
  final String? topDriverCategoryId;
  final String? topDriverCategoryName;
  final int? topDriverVarianceMinor;

  const MonthVerdict({
    required this.month,
    required this.kind,
    required this.backfilled,
    required this.spentMinor,
    required this.budgetMinor,
    required this.varianceMinor,
    required this.absVarianceMinor,
    required this.unbudgetedSpentMinor,
    required this.setAsideMinor,
    this.topDriverCategoryId,
    this.topDriverCategoryName,
    this.topDriverVarianceMinor,
  });
}

class AnalysisVerdictBuilder {
  const AnalysisVerdictBuilder({
    this.currentConfig = const CurrentMonthRuleConfig(),
    this.classifier = const ObservationClassifier(),
  });

  final CurrentMonthRuleConfig currentConfig;
  final ObservationClassifier classifier;

  CurrentMonthVerdict buildCurrentMonth({
    required MonthReport monthReport,
    required int daysElapsed,
    ExpectedShareCurve? expectedShareCurve,
  }) {
    if (monthReport.coverage == MonthCoverage.noData ||
        monthReport.transactionCount == 0) {
      return CurrentMonthVerdict(
        month: monthReport.month,
        kind: CurrentMonthVerdictKind.noData,
        daysElapsed: daysElapsed,
        transactionCount: 0,
        spentMinor: 0,
        budgetMinor: monthReport.budgetedTargetMinor,
        remainingMinor: monthReport.budgetedTargetMinor,
        overMinor: 0,
        unbudgetedSpentMinor: 0,
        setAsideMinor: 0,
      );
    }

    if (daysElapsed < currentConfig.minDaysElapsed ||
        monthReport.transactionCount < currentConfig.minTransactions) {
      return CurrentMonthVerdict(
        month: monthReport.month,
        kind: CurrentMonthVerdictKind.sparse,
        daysElapsed: daysElapsed,
        transactionCount: monthReport.transactionCount,
        spentMinor: monthReport.totalSpentMinor,
        budgetMinor: monthReport.budgetedTargetMinor,
        remainingMinor:
            monthReport.budgetedTargetMinor - monthReport.budgetedSpentMinor,
        overMinor:
            monthReport.budgetedSpentMinor > monthReport.budgetedTargetMinor
            ? monthReport.budgetedSpentMinor - monthReport.budgetedTargetMinor
            : 0,
        unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
        setAsideMinor: monthReport.setAsideMinor,
      );
    }

    final budget = monthReport.budgetedTargetMinor;
    if (budget <= 0) {
      return CurrentMonthVerdict(
        month: monthReport.month,
        kind: CurrentMonthVerdictKind.noBudget,
        daysElapsed: daysElapsed,
        transactionCount: monthReport.transactionCount,
        spentMinor: monthReport.totalSpentMinor,
        budgetMinor: 0,
        remainingMinor: 0,
        overMinor: 0,
        unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
        setAsideMinor: monthReport.setAsideMinor,
      );
    }

    final spent = monthReport.budgetedSpentMinor;
    final actualShare = spent / budget;
    final expectedShare = expectedShareCurve?.shareForDay(daysElapsed);

    if (spent > budget) {
      final driver = _topOverDriver(monthReport);
      return CurrentMonthVerdict(
        month: monthReport.month,
        kind: CurrentMonthVerdictKind.alreadyOver,
        daysElapsed: daysElapsed,
        transactionCount: monthReport.transactionCount,
        spentMinor: spent,
        budgetMinor: budget,
        remainingMinor: budget - spent,
        overMinor: spent - budget,
        unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
        setAsideMinor: monthReport.setAsideMinor,
        actualShare: actualShare,
        expectedShare: expectedShare,
        topDriverCategoryId: driver?.category.id,
        topDriverCategoryName: driver?.category.name,
        topDriverAmountMinor: driver?.varianceMinor,
      );
    }

    if (expectedShare != null &&
        actualShare > expectedShare + currentConfig.paceAheadTolerance) {
      final driver = _topBudgetedSpendDriver(monthReport);
      return CurrentMonthVerdict(
        month: monthReport.month,
        kind: CurrentMonthVerdictKind.aheadOfUsual,
        daysElapsed: daysElapsed,
        transactionCount: monthReport.transactionCount,
        spentMinor: spent,
        budgetMinor: budget,
        remainingMinor: budget - spent,
        overMinor: 0,
        unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
        setAsideMinor: monthReport.setAsideMinor,
        actualShare: actualShare,
        expectedShare: expectedShare,
        topDriverCategoryId: driver?.category.id,
        topDriverCategoryName: driver?.category.name,
        topDriverAmountMinor: driver?.spentMinor,
      );
    }

    return CurrentMonthVerdict(
      month: monthReport.month,
      kind: CurrentMonthVerdictKind.withinBudget,
      daysElapsed: daysElapsed,
      transactionCount: monthReport.transactionCount,
      spentMinor: spent,
      budgetMinor: budget,
      remainingMinor: budget - spent,
      overMinor: 0,
      unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
      setAsideMinor: monthReport.setAsideMinor,
      actualShare: actualShare,
      expectedShare: expectedShare,
    );
  }

  RangeVerdict buildRange(RangeReport range) {
    final requiredMonths = classifier.config.minDataMonths;
    if (range.dataMonthCount < requiredMonths) {
      return RangeVerdict(
        kind: RangeVerdictKind.insufficientHistory,
        totalMonthCount: range.totalMonthCount,
        dataMonthCount: range.dataMonthCount,
        requiredMonthCount: requiredMonths,
        averageMonthlySpentMinor: range.averageTotalSpentMinor,
        anyBackfilled: range.anyBackfilled,
      );
    }

    final observations = classifier.classifyRange(range);
    if (observations.isNotEmpty) {
      final lead = observations.first;
      final kind = switch (lead.kind) {
        CategoryObservationKind.consistentlyLarge =>
          RangeVerdictKind.consistentPattern,
        CategoryObservationKind.rising => RangeVerdictKind.risingPattern,
        CategoryObservationKind.oneOff => RangeVerdictKind.oneOffSpike,
        CategoryObservationKind.none => RangeVerdictKind.steady,
      };
      return RangeVerdict(
        kind: kind,
        totalMonthCount: range.totalMonthCount,
        dataMonthCount: range.dataMonthCount,
        requiredMonthCount: requiredMonths,
        averageMonthlySpentMinor: range.averageTotalSpentMinor,
        anyBackfilled: range.anyBackfilled,
        leadObservation: lead,
        extraObservationCount: observations.length - 1,
      );
    }

    final nonSavingCategories = range.categories
        .where((c) => !c.category.isSaving && !c.category.archived)
        .toList()
      ..sort(
        (a, b) =>
            b.averageMonthlySpentMinor.compareTo(a.averageMonthlySpentMinor),
      );
    final top = nonSavingCategories.isEmpty ? null : nonSavingCategories.first;

    return RangeVerdict(
      kind: RangeVerdictKind.steady,
      totalMonthCount: range.totalMonthCount,
      dataMonthCount: range.dataMonthCount,
      requiredMonthCount: requiredMonths,
      averageMonthlySpentMinor: range.averageTotalSpentMinor,
      anyBackfilled: range.anyBackfilled,
      topCategoryId: top?.category.id,
      topCategoryName: top?.category.name,
      topCategoryAverageMinor: top?.averageMonthlySpentMinor,
    );
  }

  MonthVerdict buildMonth(MonthReport monthReport) {
    if (monthReport.coverage == MonthCoverage.noData) {
      return MonthVerdict(
        month: monthReport.month,
        kind: MonthVerdictKind.noData,
        backfilled: monthReport.backfilled,
        spentMinor: 0,
        budgetMinor: 0,
        varianceMinor: 0,
        absVarianceMinor: 0,
        unbudgetedSpentMinor: 0,
        setAsideMinor: 0,
      );
    }

    if (monthReport.budgetedTargetMinor <= 0) {
      return MonthVerdict(
        month: monthReport.month,
        kind: MonthVerdictKind.noBudget,
        backfilled: monthReport.backfilled,
        spentMinor: monthReport.totalSpentMinor,
        budgetMinor: 0,
        varianceMinor: 0,
        absVarianceMinor: 0,
        unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
        setAsideMinor: monthReport.setAsideMinor,
      );
    }

    final variance = monthReport.varianceMinor;
    if (variance > 0) {
      final driver = _topOverDriver(monthReport);
      return MonthVerdict(
        month: monthReport.month,
        kind: MonthVerdictKind.overBudget,
        backfilled: monthReport.backfilled,
        spentMinor: monthReport.budgetedSpentMinor,
        budgetMinor: monthReport.budgetedTargetMinor,
        varianceMinor: variance,
        absVarianceMinor: variance,
        unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
        setAsideMinor: monthReport.setAsideMinor,
        topDriverCategoryId: driver?.category.id,
        topDriverCategoryName: driver?.category.name,
        topDriverVarianceMinor: driver?.varianceMinor,
      );
    }

    if (variance < 0) {
      final driver = _topUnderDriver(monthReport);
      return MonthVerdict(
        month: monthReport.month,
        kind: MonthVerdictKind.underBudget,
        backfilled: monthReport.backfilled,
        spentMinor: monthReport.budgetedSpentMinor,
        budgetMinor: monthReport.budgetedTargetMinor,
        varianceMinor: variance,
        absVarianceMinor: variance.abs(),
        unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
        setAsideMinor: monthReport.setAsideMinor,
        topDriverCategoryId: driver?.category.id,
        topDriverCategoryName: driver?.category.name,
        topDriverVarianceMinor: driver?.varianceMinor,
      );
    }

    return MonthVerdict(
      month: monthReport.month,
      kind: MonthVerdictKind.onBudget,
      backfilled: monthReport.backfilled,
      spentMinor: monthReport.budgetedSpentMinor,
      budgetMinor: monthReport.budgetedTargetMinor,
      varianceMinor: 0,
      absVarianceMinor: 0,
      unbudgetedSpentMinor: monthReport.unbudgetedSpentMinor,
      setAsideMinor: monthReport.setAsideMinor,
    );
  }

  CategoryMonthReport? _topOverDriver(MonthReport monthReport) {
    final over = monthReport.categories
        .where(
          (c) =>
              !c.category.isSaving &&
              c.varianceMinor != null &&
              c.varianceMinor! > 0,
        )
        .toList()
      ..sort((a, b) => b.varianceMinor!.compareTo(a.varianceMinor!));
    return over.isEmpty ? null : over.first;
  }

  CategoryMonthReport? _topUnderDriver(MonthReport monthReport) {
    final under = monthReport.categories
        .where(
          (c) =>
              !c.category.isSaving &&
              c.varianceMinor != null &&
              c.varianceMinor! < 0,
        )
        .toList()
      ..sort((a, b) => a.varianceMinor!.compareTo(b.varianceMinor!));
    return under.isEmpty ? null : under.first;
  }

  CategoryMonthReport? _topBudgetedSpendDriver(MonthReport monthReport) {
    final candidates = monthReport.categories
        .where((c) => !c.category.isSaving && c.isBudgeted && c.spentMinor > 0)
        .toList()
      ..sort((a, b) => b.spentMinor.compareTo(a.spentMinor));
    return candidates.isEmpty ? null : candidates.first;
  }
}
