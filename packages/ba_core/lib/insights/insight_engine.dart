import '../report/report.dart';

export 'observations.dart';

enum InsightKind { pace, biggestMover, unbudgeted, win }

enum InsightTargetKind {
  categoryTransactions,
  vendorTransactions,
  trend,
  unbudgetedTransactions,
}

class InsightTarget {
  final InsightTargetKind kind;
  final String? categoryId;
  final String? vendorId;

  const InsightTarget({required this.kind, this.categoryId, this.vendorId});
}

class InsightFacts {
  final String categoryName;
  final String period;
  final int currentSpendMinor;
  final int budgetMinor;
  final int? projectedSpendMinor;
  final int? previousSpendMinor;
  final int? changeMinor;
  final String? topVendorName;
  final String? topVendorId;
  final int? topVendorSpendMinor;

  const InsightFacts({
    required this.categoryName,
    required this.period,
    required this.currentSpendMinor,
    required this.budgetMinor,
    this.projectedSpendMinor,
    this.previousSpendMinor,
    this.changeMinor,
    this.topVendorName,
    this.topVendorId,
    this.topVendorSpendMinor,
  });
}

class Insight {
  final InsightKind kind;
  final String subjectId;
  final int impactMinor;
  final InsightFacts facts;
  final InsightTarget target;
  final int extraCount;

  const Insight({
    required this.kind,
    required this.subjectId,
    required this.impactMinor,
    required this.facts,
    required this.target,
    this.extraCount = 0,
  });
}

class InsightVendorSpend {
  final String vendorId;
  final String vendorName;
  final int amountMinor;

  const InsightVendorSpend({
    required this.vendorId,
    required this.vendorName,
    required this.amountMinor,
  });
}

class InsightPeriod {
  final Report report;
  final bool complete;
  final DateTime? asOf;
  final Map<String, int> unbudgetedByCategory;
  final Map<String, DateTime> lastActivityByCategory;
  final List<({String categoryId, InsightVendorSpend vendor})> vendorSpend;

  const InsightPeriod({
    required this.report,
    this.complete = true,
    this.asOf,
    this.unbudgetedByCategory = const {},
    this.lastActivityByCategory = const {},
    this.vendorSpend = const [],
  });
}

class InsightResult {
  final List<Insight> analysis;
  final List<Insight> home;
  final bool comparisonsAvailable;

  const InsightResult({
    required this.analysis,
    required this.home,
    required this.comparisonsAvailable,
  });
}

class InsightEngine {
  const InsightEngine();

  static const int minimumImpactMinor = 50000;
  static const int minimumPercentage = 10;
  static const int fixedSpendTolerancePercentage = 5;

  InsightResult build({
    required InsightPeriod current,
    required List<InsightPeriod> history,
  }) {
    final completeHistory = history.where((period) => period.complete).toList()
      ..sort((a, b) => b.report.end.compareTo(a.report.end));
    final comparisonsAvailable = completeHistory.length >= 2;
    final recentHistory = completeHistory.take(3).toList();
    final periodKey = _periodKey(current.report.start);
    final daysInPeriod =
        current.report.end.difference(current.report.start).inDays + 1;
    final daysElapsed = _daysElapsed(current);
    final candidates = <Insight>[];

    for (final categoryReport in current.report.categories) {
      final category = categoryReport.category;
      if (category.isSaving || _isFixedSpend(category.id, recentHistory)) {
        continue;
      }

      final spend = categoryReport.spentMinor;
      final budget = categoryReport.budgetMinor;
      final projected = daysElapsed <= 0 || daysInPeriod <= 0
          ? spend
          : (spend * daysInPeriod / daysElapsed).round();
      final activity =
          current.lastActivityByCategory[category.id] ?? current.report.end;

      if (budget > 0 && projected > budget) {
        final over = projected - budget;
        if (_meetsThreshold(over, budget)) {
          candidates.add(
            _insight(
              InsightKind.pace,
              category.id,
              over,
              category.name,
              periodKey,
              spend,
              budget,
              activity,
              projectedSpendMinor: projected,
              changeMinor: over,
              target: InsightTarget(
                kind: InsightTargetKind.categoryTransactions,
                categoryId: category.id,
              ),
            ),
          );
        }
      }

      final unbudgeted =
          current.unbudgetedByCategory[category.id] ??
          (categoryReport.isUnbudgeted ? spend : 0);
      if (unbudgeted >= minimumImpactMinor) {
        candidates.add(
          _insight(
            InsightKind.unbudgeted,
            category.id,
            unbudgeted,
            category.name,
            periodKey,
            spend,
            budget,
            activity,
            changeMinor: unbudgeted,
            target: const InsightTarget(
              kind: InsightTargetKind.unbudgetedTransactions,
            ),
          ),
        );
      }

      if (comparisonsAvailable) {
        final previousSpend = _categorySpend(
          completeHistory.first.report,
          category.id,
        );
        final change = spend - previousSpend;
        final topVendor = _topVendor(current.vendorSpend, category.id);
        if (change > 0 && _meetsThreshold(change, previousSpend)) {
          candidates.add(
            _insight(
              InsightKind.biggestMover,
              category.id,
              change,
              category.name,
              periodKey,
              spend,
              budget,
              activity,
              previousSpendMinor: previousSpend,
              changeMinor: change,
              topVendor: topVendor,
              target: topVendor == null
                  ? InsightTarget(
                      kind: InsightTargetKind.categoryTransactions,
                      categoryId: category.id,
                    )
                  : InsightTarget(
                      kind: InsightTargetKind.vendorTransactions,
                      categoryId: category.id,
                      vendorId: topVendor.vendorId,
                    ),
            ),
          );
        }
      }

      if (spend > 0 && budget > projected) {
        final under = budget - projected;
        if (_meetsThreshold(under, budget)) {
          candidates.add(
            _insight(
              InsightKind.win,
              category.id,
              under,
              category.name,
              periodKey,
              spend,
              budget,
              activity,
              projectedSpendMinor: projected,
              changeMinor: -under,
              target: InsightTarget(
                kind: InsightTargetKind.categoryTransactions,
                categoryId: category.id,
              ),
            ),
          );
        }
      }
    }

    candidates.sort((a, b) => _compare(a, b, current));
    final analysis = _keepBestInsightPerCategory(candidates);
    final home = _buildHome(analysis, current);
    return InsightResult(
      analysis: List.unmodifiable(analysis),
      home: List.unmodifiable(home),
      comparisonsAvailable: comparisonsAvailable,
    );
  }

  bool _isFixedSpend(String categoryId, List<InsightPeriod> history) {
    if (history.length < 3) return false;
    final amounts = history
        .take(3)
        .map((period) => _categorySpend(period.report, categoryId))
        .toList();
    final mean = amounts.reduce((a, b) => a + b) / amounts.length;
    if (mean == 0) return false;
    final range =
        amounts.reduce((a, b) => a > b ? a : b) -
        amounts.reduce((a, b) => a < b ? a : b);
    return range * 100 <= mean * fixedSpendTolerancePercentage;
  }

  bool _meetsThreshold(int impact, int baseline) {
    if (impact < minimumImpactMinor) return false;
    if (baseline <= 0) return true;
    return impact * 100 >= baseline * minimumPercentage;
  }

  Insight _insight(
    InsightKind kind,
    String categoryId,
    int impact,
    String categoryName,
    String period,
    int spend,
    int budget,
    DateTime activity, {
    int? projectedSpendMinor,
    int? previousSpendMinor,
    int? changeMinor,
    InsightVendorSpend? topVendor,
    required InsightTarget target,
  }) {
    return Insight(
      kind: kind,
      subjectId: categoryId,
      impactMinor: impact,
      facts: InsightFacts(
        categoryName: categoryName,
        period: period,
        currentSpendMinor: spend,
        budgetMinor: budget,
        projectedSpendMinor: projectedSpendMinor,
        previousSpendMinor: previousSpendMinor,
        changeMinor: changeMinor,
        topVendorName: topVendor?.vendorName,
        topVendorId: topVendor?.vendorId,
        topVendorSpendMinor: topVendor?.amountMinor,
      ),
      target: target,
    );
  }

  int _compare(Insight a, Insight b, InsightPeriod current) {
    final impact = b.impactMinor.compareTo(a.impactMinor);
    if (impact != 0) return impact;
    final aActivity =
        current.lastActivityByCategory[a.subjectId] ?? current.report.end;
    final bActivity =
        current.lastActivityByCategory[b.subjectId] ?? current.report.end;
    final recency = bActivity.compareTo(aActivity);
    if (recency != 0) return recency;
    final aName = _categoryName(current.report, a.subjectId);
    final bName = _categoryName(current.report, b.subjectId);
    return aName.compareTo(bName);
  }

  List<Insight> _keepBestInsightPerCategory(List<Insight> candidates) {
    final seen = <String>{};
    return candidates.where((insight) => seen.add(insight.subjectId)).toList();
  }

  List<Insight> _buildHome(List<Insight> analysis, InsightPeriod current) {
    final byKind = <InsightKind, List<Insight>>{};
    for (final insight in analysis) {
      byKind.putIfAbsent(insight.kind, () => []).add(insight);
    }
    final rolled = <InsightKind, Insight>{};
    for (final entry in byKind.entries) {
      final lead = entry.value.first;
      rolled[entry.key] = Insight(
        kind: lead.kind,
        subjectId: lead.subjectId,
        impactMinor: lead.impactMinor,
        facts: lead.facts,
        target: lead.target,
        extraCount: entry.value.length - 1,
      );
    }

    final selected = <Insight>[];
    final selectedCategories = <String>{};
    final selectedKinds = <InsightKind>{};
    void add(Insight? insight) {
      if (insight == null ||
          selected.length >= 3 ||
          !selectedKinds.add(insight.kind)) {
        return;
      }
      if (!selectedCategories.add(insight.subjectId)) {
        selectedKinds.remove(insight.kind);
        return;
      }
      selected.add(insight);
    }

    final attention = [
      rolled[InsightKind.pace],
      rolled[InsightKind.unbudgeted],
    ].whereType<Insight>().toList()..sort((a, b) => _compare(a, b, current));
    if (attention.isNotEmpty) add(attention.first);
    add(rolled[InsightKind.biggestMover]);
    add(rolled[InsightKind.win]);
    for (final insight
        in rolled.values.toList()..sort((a, b) => _compare(a, b, current))) {
      add(insight);
    }
    return selected;
  }

  int _categorySpend(Report report, String categoryId) {
    for (final category in report.categories) {
      if (category.category.id == categoryId) return category.spentMinor;
    }
    return 0;
  }

  String _categoryName(Report report, String categoryId) {
    for (final category in report.categories) {
      if (category.category.id == categoryId) return category.category.name;
    }
    return '';
  }

  InsightVendorSpend? _topVendor(
    List<({String categoryId, InsightVendorSpend vendor})> spend,
    String categoryId,
  ) {
    final vendors =
        spend
            .where((item) => item.categoryId == categoryId)
            .map((item) => item.vendor)
            .toList()
          ..sort((a, b) {
            final amount = b.amountMinor.compareTo(a.amountMinor);
            if (amount != 0) return amount;
            final name = a.vendorName.compareTo(b.vendorName);
            if (name != 0) return name;
            return a.vendorId.compareTo(b.vendorId);
          });
    return vendors.isEmpty ? null : vendors.first;
  }

  int _daysElapsed(InsightPeriod period) {
    final report = period.report;
    final start = DateTime.utc(
      report.start.year,
      report.start.month,
      report.start.day,
    );
    final asOf = period.asOf ?? report.end;
    final end = DateTime.utc(asOf.year, asOf.month, asOf.day);
    if (end.isBefore(start)) return 0;
    final elapsed = end.difference(start).inDays + 1;
    final periodDays = report.end.difference(start).inDays + 1;
    return elapsed > periodDays ? periodDays : elapsed;
  }

  String _periodKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';
}
