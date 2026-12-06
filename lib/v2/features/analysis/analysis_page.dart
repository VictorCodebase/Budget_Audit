import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/v2_format.dart';
import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';
import '../shared/v2_snapshot_view.dart';

class V2AnalysisPage extends StatelessWidget {
  const V2AnalysisPage({required this.store, super.key});

  final V2Store store;

  @override
  Widget build(BuildContext context) {
    return V2PageFrame(
      title: 'Analysis',
      child: V2SnapshotView(
        store: store,
        builder: (context, snapshot, reload) =>
            _AnalysisContent(snapshot: snapshot, store: store),
      ),
    );
  }
}

class _AnalysisContent extends StatefulWidget {
  const _AnalysisContent({required this.snapshot, required this.store});

  final V2Snapshot snapshot;
  final V2Store store;

  @override
  State<_AnalysisContent> createState() => _AnalysisContentState();
}

class _AnalysisContentState extends State<_AnalysisContent> {
  late Future<_AnalysisData> _data;
  _AnalysisPeriodSelection? _selection;

  @override
  void initState() {
    super.initState();
    _data = _loadData();
  }

  @override
  void didUpdateWidget(covariant _AnalysisContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store ||
        oldWidget.snapshot.generatedAt != widget.snapshot.generatedAt) {
      _data = _loadData();
    }
  }

  Future<_AnalysisData> _loadData() async {
    final categories = await widget.store.categories(includeArchived: true);
    final budgets = await widget.store.budgets();
    final transactionDetails = await widget.store.transactions();
    final budgetLines = await Future.wait(
      budgets.map((budget) => widget.store.budgetLines(budget.id)),
    );
    final linesByBudget = <String, List<ReportBudgetLine>>{};
    for (var index = 0; index < budgets.length; index++) {
      linesByBudget[budgets[index].id] = [
        for (final line in budgetLines[index])
          ReportBudgetLine(
            categoryId: line.categoryId,
            amountMinor: line.amountMinor,
          ),
      ];
    }
    final data = _AnalysisData(
      categories: [
        for (final category in categories)
          ReportCategory(
            id: category.id,
            name: category.name,
            groupId: category.groupId,
            isSaving: category.isSaving,
            archived: category.archivedAt != null,
          ),
      ],
      budgets: [
        for (final budget in budgets)
          BudgetVersion(
            id: budget.id,
            effectiveFrom: DateTime.fromMillisecondsSinceEpoch(
              budget.effectiveFrom,
              isUtc: true,
            ),
            archived: budget.archivedAt != null,
            lines: linesByBudget[budget.id] ?? const [],
          ),
      ],
      transactions: transactionDetails,
    );
    _selection ??= _defaultSelection(data, widget.snapshot.generatedAt);
    return data;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AnalysisData>(
      future: _data,
      builder: (context, result) {
        if (result.hasError) {
          return V2ErrorState(
            message: 'Analysis data could not be loaded.',
            onRetry: () => setState(() => _data = _loadData()),
          );
        }
        if (!result.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return _buildAnalysis(context, result.requireData);
      },
    );
  }

  Widget _buildAnalysis(BuildContext context, _AnalysisData data) {
    final snapshot = widget.snapshot;
    final selection = _selection!;
    final range = _periodRange(
      selection: selection,
      now: snapshot.generatedAt,
      transactions: data.transactions,
      budgets: data.budgets,
    );
    final hasRange = !range.end.isBefore(range.start);
    final periodTransactions = hasRange
        ? data.transactions
              .where(
                (transaction) =>
                    !transaction.date.isBefore(range.start) &&
                    !transaction.date.isAfter(range.end),
              )
              .toList()
        : <ReportTransactionDetail>[];
    final report = const ReportBuilder().build(
      start: range.start,
      end: hasRange ? range.end : range.start,
      categories: data.categories,
      budgets: data.budgets,
      transactions: hasRange
          ? [
              for (final transaction in data.transactions)
                ReportTransaction(
                  id: transaction.id,
                  date: transaction.date,
                  categoryId: transaction.categoryId,
                  amountMinor: transaction.amountMinor,
                  deleted: transaction.deleted,
                ),
            ]
          : const [],
    );
    final grouped = <String, List<CategoryReport>>{};
    for (final category in report.categories) {
      if (category.category.isSaving) continue;
      grouped
          .putIfAbsent(category.category.groupId ?? '', () => [])
          .add(category);
    }
    final groupsById = {for (final group in snapshot.groups) group.id: group};
    final categoriesById = {
      for (final category in snapshot.categories) category.id: category,
    };
    final vendorSpend = <String, int>{};
    final vendorCounts = <String, int>{};
    final vendorNames = <String, String>{};
    for (final transaction in periodTransactions) {
      if (categoriesById[transaction.categoryId]?.isSaving == true) continue;
      vendorSpend.update(
        transaction.vendorId,
        (value) => value + transaction.amountMinor,
        ifAbsent: () => transaction.amountMinor,
      );
      vendorCounts.update(
        transaction.vendorId,
        (value) => value + 1,
        ifAbsent: () => 1,
      );
      vendorNames[transaction.vendorId] = transaction.vendorName;
    }
    final topBySpend = vendorSpend.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topByFrequency = vendorCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final monthlyTotals = hasRange
        ? const ReportReadModels().monthlyTotals(
            start: range.start,
            end: range.end,
            transactions: periodTransactions,
          )
        : const <MonthlySpendTotal>[];
    final dailyTrend = hasRange && range.monthCount == 1
        ? const ReportReadModels().dailyCumulativeSpend(
            start: range.start,
            end: range.end,
            transactions: periodTransactions,
          )
        : const <DailyCumulativePoint>[];
    final isCurrentMonth =
        range.monthCount == 1 &&
        range.start.year == snapshot.generatedAt.year &&
        range.start.month == snapshot.generatedAt.month;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  range.label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: const Text('Period'),
                onPressed: () => _selectPeriod(context, data),
              ),
            ],
          ),
          if (range.usesCurrentBudgetBackfill)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: Text(
                'Based on your current budget',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: V2Palette.of(context).textMuted,
                ),
              ),
            )
          else
            const SizedBox(height: 12),
          if (range.includesCurrentMonthSoFar &&
              selection.preset != _AnalysisPreset.thisMonth)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Including this month so far',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: V2Palette.of(context).textMuted,
                ),
              ),
            ),
          if (periodTransactions.isEmpty)
            V2EmptyState(
              title: 'No data for this period',
              message:
                  'Import a statement to see your spending and set-aside here.',
              actionLabel: 'Import a statement',
              onAction: () => context.go('/import'),
            )
          else ...[
            if (snapshot.analysisInsights.isNotEmpty) ...[
              v2SectionTitle(context, "What I'd look at today"),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900 ? 2 : 1;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final insight in snapshot.analysisInsights)
                        SizedBox(
                          width: columns == 2
                              ? (constraints.maxWidth - 12) / 2
                              : constraints.maxWidth,
                          child: V2InsightCard(
                            insight: insight.formatted,
                            kind: insight.kind,
                            onPressed: () =>
                                _openTarget(context, insight, range),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
            ] else if (!snapshot.comparisonsAvailable) ...[
              V2SectionCard(
                child: Text(
                  "I'll have comparisons after one more month.",
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 24),
            ],
            V2SectionCard(
              child: Row(
                children: [
                  Expanded(
                    child: _PeriodTotal(
                      label: 'Spent',
                      amountMinor: report.spentMinor,
                      currencyCode: snapshot.currencyCode,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PeriodTotal(
                      label: 'Set aside',
                      amountMinor: report.setAsideMinor,
                      currencyCode: snapshot.currencyCode,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            v2SectionTitle(context, 'Where it went'),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'The strip shows each group’s share of spending. Category bars '
                'compare spending with that category’s own budget.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: V2Palette.of(context).textMuted,
                ),
              ),
            ),
            _GroupBreakdown(
              grouped: grouped,
              groupsById: groupsById,
              currencyCode: snapshot.currencyCode,
            ),
            const SizedBox(height: 24),
            v2SectionTitle(context, 'Trend'),
            _SpendTrend(
              report: report,
              dailyTrend: dailyTrend,
              monthlyTotals: monthlyTotals,
              currencyCode: snapshot.currencyCode,
              isCurrentMonth: isCurrentMonth,
            ),
            const SizedBox(height: 24),
            v2SectionTitle(context, 'Vendors'),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 840;
                final spent = _VendorList(
                  title: 'Most spent',
                  entries: topBySpend.take(5).toList(),
                  values: vendorNames,
                  formatValue: (entry) =>
                      formatV2Money(entry.value, snapshot.currencyCode),
                );
                final frequent = _VendorList(
                  title: 'Most frequent',
                  entries: topByFrequency.take(5).toList(),
                  values: vendorNames,
                  formatValue: (entry) => '${entry.value} payments',
                );
                if (compact) {
                  return Column(
                    children: [spent, const SizedBox(height: 12), frequent],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: spent),
                    const SizedBox(width: 12),
                    Expanded(child: frequent),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _selectPeriod(BuildContext context, _AnalysisData data) async {
    final next = await _showPeriodSheet(
      context,
      initial: _selection!,
      earliestTransaction: data.transactions.isEmpty
          ? null
          : data.transactions
                .map((transaction) => transaction.date)
                .reduce((a, b) => a.isBefore(b) ? a : b),
      now: widget.snapshot.generatedAt,
    );
    if (next != null && mounted) {
      setState(() => _selection = next);
    }
  }

  void _openTarget(
    BuildContext context,
    V2FormattedInsight insight,
    _AnalysisPeriodRange range,
  ) {
    final target = insight.formatted.target;
    if (target.kind == InsightTargetKind.trend) {
      context.go('/analysis');
      return;
    }
    final period =
        '${range.start.year}-'
        '${range.start.month.toString().padLeft(2, '0')}';
    context.go(
      Uri(
        path: '/transactions',
        queryParameters: {
          if (target.categoryId != null) 'category': target.categoryId!,
          if (target.vendorId != null) 'vendor': target.vendorId!,
          if (target.kind == InsightTargetKind.unbudgetedTransactions)
            'unbudgeted': 'true',
          'period': period,
        },
      ).toString(),
    );
  }
}

class _GroupBreakdown extends StatelessWidget {
  const _GroupBreakdown({
    required this.grouped,
    required this.groupsById,
    required this.currencyCode,
  });

  final Map<String, List<CategoryReport>> grouped;
  final Map<String, Group> groupsById;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final totals = <String, int>{
      for (final entry in grouped.entries)
        entry.key: entry.value.fold<int>(
          0,
          (sum, category) => sum + category.spentMinor,
        ),
    };
    final entries = totals.entries.where((entry) => entry.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (entries.isEmpty) {
      return const V2EmptyState(
        title: 'No spending to break down',
        message:
            'Once you add transactions, groups and categories will appear here.',
        centerIllustration: true,
        illustrationScale: 1.7,
      );
    }
    return Column(
      children: [
        V2SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 16,
                  child: Row(
                    children: [
                      for (final entry in entries)
                        Expanded(
                          flex: entry.value,
                          child: ColoredBox(
                            color: _groupColor(
                              groupsById[entry.key]?.color,
                              V2Palette.of(context).brand,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(groupsById[entry.key]?.name ?? 'Ungrouped'),
                      ),
                      Text(formatV2Money(entry.value, currencyCode)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final entry in entries)
          V2DisclosureCard(
            title: groupsById[entry.key]?.name ?? 'Ungrouped',
            summary: formatV2Money(entry.value, currencyCode),
            child: Column(
              children: [
                for (final category
                    in (grouped[entry.key]!.toList()
                      ..sort((a, b) => b.spentMinor.compareTo(a.spentMinor))))
                  V2CategoryBar(
                    name: category.category.name,
                    spentMinor: category.spentMinor,
                    budgetMinor: category.budgetMinor,
                    currencyCode: currencyCode,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SpendTrend extends StatelessWidget {
  const _SpendTrend({
    required this.report,
    required this.dailyTrend,
    required this.monthlyTotals,
    required this.currencyCode,
    required this.isCurrentMonth,
  });

  final Report report;
  final List<DailyCumulativePoint> dailyTrend;
  final List<MonthlySpendTotal> monthlyTotals;
  final String currencyCode;
  final bool isCurrentMonth;

  @override
  Widget build(BuildContext context) {
    if (dailyTrend.isEmpty) {
      return _MonthlyTotals(totals: monthlyTotals);
    }
    final palette = V2Palette.of(context);
    final trend = dailyTrend;
    final daysInMonth = DateTime(report.end.year, report.end.month + 1, 0).day;
    final elapsedDays = trend.length;
    final actualSpots = [
      for (var index = 0; index < trend.length; index++)
        FlSpot((index + 1).toDouble(), trend[index].cumulativeSpendMinor / 100),
    ];
    final budget = report.budgetMinor / 100;
    final paceSpots = [
      FlSpot(1, budget / daysInMonth),
      FlSpot(daysInMonth.toDouble(), budget),
    ];
    final projected = elapsedDays == 0 || !isCurrentMonth
        ? 0.0
        : trend.last.cumulativeSpendMinor * daysInMonth / elapsedDays / 100;
    final projectionSpots = isCurrentMonth && elapsedDays < daysInMonth
        ? [
            FlSpot(
              elapsedDays.toDouble(),
              trend.isEmpty ? 0 : trend.last.cumulativeSpendMinor / 100,
            ),
            FlSpot(daysInMonth.toDouble(), projected),
          ]
        : const <FlSpot>[];
    final maxY = [
      budget,
      projected,
      if (trend.isNotEmpty) trend.last.cumulativeSpendMinor / 100,
    ].fold<double>(1, (maximum, value) => value > maximum ? value : maximum);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V2SectionCard(
          child: SizedBox(
            height: 260,
            child: trend.isEmpty
                ? const Center(child: Text('No daily spending data yet.'))
                : LineChart(
                    LineChartData(
                      minX: 1,
                      maxX: daysInMonth.toDouble(),
                      minY: 0,
                      maxY: maxY * 1.15,
                      gridData: const FlGridData(
                        show: true,
                        drawVerticalLine: false,
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 56,
                            getTitlesWidget: (value, meta) => Text(
                              formatV2Money(
                                (value * 100).round(),
                                currencyCode,
                              ),
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: (daysInMonth / 5).ceilToDouble(),
                            getTitlesWidget: (value, meta) => Text(
                              value.round().toString(),
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: actualSpots,
                          color: palette.brand,
                          barWidth: 3,
                          isCurved: false,
                          dotData: const FlDotData(show: false),
                        ),
                        LineChartBarData(
                          spots: paceSpots,
                          color: palette.textMuted,
                          barWidth: 2,
                          dashArray: [6, 4],
                          dotData: const FlDotData(show: false),
                        ),
                        if (projectionSpots.isNotEmpty)
                          LineChartBarData(
                            spots: projectionSpots,
                            color: palette.over.withValues(alpha: 0.7),
                            barWidth: 2,
                            dashArray: [4, 4],
                            dotData: const FlDotData(show: false),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          isCurrentMonth
              ? 'Solid: spent · dashed: budget pace · light dashed: projection'
              : 'Solid: spent · dashed: budget pace',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
        ),
        if (isCurrentMonth && trend.isNotEmpty)
          Text(
            projected > budget
                ? 'On this pace you may finish about '
                      '${formatV2Money(((projected - budget) * 100).round(), currencyCode)} over.'
                : 'The current pace is within this month’s budget.',
          ),
      ],
    );
  }
}

class _MonthlyTotals extends StatelessWidget {
  const _MonthlyTotals({required this.totals});

  final List<MonthlySpendTotal> totals;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    if (totals.isEmpty) return const SizedBox.shrink();
    final maxY = totals
        .map((item) => item.spentMinor / 100)
        .fold<double>(1, (maximum, value) => value > maximum ? value : maximum);
    return V2SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Monthly totals',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 180,
            child: BarChart(
              BarChartData(
                maxY: maxY * 1.15,
                barGroups: [
                  for (var index = 0; index < totals.length; index++)
                    BarChartGroupData(
                      x: index,
                      barRods: [
                        BarChartRodData(
                          toY: totals[index].spentMinor / 100,
                          color: palette.brand,
                          width: 18,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                    ),
                ],
                borderData: FlBorderData(show: false),
                gridData: const FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= totals.length) {
                          return const SizedBox.shrink();
                        }
                        final month = DateTime.utc(
                          totals[index].year,
                          totals[index].month,
                        );
                        return Text(
                          '${month.month}/${month.year % 100}',
                          style: Theme.of(context).textTheme.labelSmall,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VendorList extends StatelessWidget {
  const _VendorList({
    required this.title,
    required this.entries,
    required this.values,
    required this.formatValue,
  });

  final String title;
  final List<MapEntry<String, int>> entries;
  final Map<String, String> values;
  final String Function(MapEntry<String, int>) formatValue;

  @override
  Widget build(BuildContext context) {
    return V2SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            const Text('Vendors will appear after a statement is added.')
          else
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(values[entry.key] ?? 'Unknown vendor'),
                    ),
                    Text(formatValue(entry)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

Color _groupColor(String? value, Color fallback) {
  if (value == null || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value)) {
    return fallback;
  }
  return Color(int.parse('FF${value.substring(1)}', radix: 16));
}

class _AnalysisData {
  const _AnalysisData({
    required this.categories,
    required this.budgets,
    required this.transactions,
  });

  final List<ReportCategory> categories;
  final List<BudgetVersion> budgets;
  final List<ReportTransactionDetail> transactions;
}

class _PeriodTotal extends StatelessWidget {
  const _PeriodTotal({
    required this.label,
    required this.amountMinor,
    required this.currencyCode,
  });

  final String label;
  final int amountMinor;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          formatV2Money(amountMinor, currencyCode),
          style: Theme.of(context).textTheme.titleMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

enum _AnalysisPreset { lastThree, lastSix, allHistory, thisMonth, month }

class _AnalysisPeriodSelection {
  const _AnalysisPeriodSelection({
    required this.preset,
    required this.includeCurrentMonth,
    required this.month,
  });

  final _AnalysisPreset preset;
  final bool includeCurrentMonth;
  final DateTime month;
}

class _AnalysisPeriodRange {
  const _AnalysisPeriodRange({
    required this.start,
    required this.end,
    required this.label,
    required this.monthCount,
    required this.usesCurrentBudgetBackfill,
    required this.includesCurrentMonthSoFar,
  });

  final DateTime start;
  final DateTime end;
  final String label;
  final int monthCount;
  final bool usesCurrentBudgetBackfill;
  final bool includesCurrentMonthSoFar;
}

_AnalysisPeriodSelection _defaultSelection(_AnalysisData data, DateTime now) {
  final currentMonth = DateTime.utc(now.year, now.month);
  final completeMonths = data.transactions
      .map(
        (transaction) =>
            DateTime.utc(transaction.date.year, transaction.date.month),
      )
      .where((month) => month.isBefore(currentMonth))
      .toSet();
  return _AnalysisPeriodSelection(
    preset: completeMonths.length < 2
        ? _AnalysisPreset.allHistory
        : _AnalysisPreset.lastThree,
    includeCurrentMonth: false,
    month: currentMonth,
  );
}

_AnalysisPeriodRange _periodRange({
  required _AnalysisPeriodSelection selection,
  required DateTime now,
  required List<ReportTransactionDetail> transactions,
  required List<BudgetVersion> budgets,
}) {
  final currentMonth = DateTime.utc(now.year, now.month);
  final todayEnd = DateTime.utc(now.year, now.month, now.day, 23, 59, 59, 999);
  final previousMonthEnd = DateTime.utc(
    now.year,
    now.month,
  ).subtract(const Duration(milliseconds: 1));
  late final DateTime start;
  late final DateTime end;
  switch (selection.preset) {
    case _AnalysisPreset.lastThree:
      start = DateTime.utc(now.year, now.month - 3);
      end = selection.includeCurrentMonth ? todayEnd : previousMonthEnd;
    case _AnalysisPreset.lastSix:
      start = DateTime.utc(now.year, now.month - 6);
      end = selection.includeCurrentMonth ? todayEnd : previousMonthEnd;
    case _AnalysisPreset.allHistory:
      start = transactions.isEmpty
          ? currentMonth
          : transactions
                .map(
                  (transaction) => DateTime.utc(
                    transaction.date.year,
                    transaction.date.month,
                  ),
                )
                .reduce((a, b) => a.isBefore(b) ? a : b);
      end = selection.includeCurrentMonth ? todayEnd : previousMonthEnd;
    case _AnalysisPreset.thisMonth:
      start = currentMonth;
      end = todayEnd;
    case _AnalysisPreset.month:
      start = DateTime.utc(selection.month.year, selection.month.month);
      end = selection.includeCurrentMonth && !start.isAfter(currentMonth)
          ? todayEnd
          : DateTime.utc(
              start.year,
              start.month + 1,
            ).subtract(const Duration(milliseconds: 1));
  }
  final hasRange = !end.isBefore(start);
  final monthCount = hasRange
      ? (end.year - start.year) * 12 + end.month - start.month + 1
      : 0;
  final label = !hasRange
      ? 'No complete months yet'
      : _periodLabel(start, end, monthCount, now);
  final activeBudgets = budgets.where((budget) => !budget.archived).toList();
  final earliestBudget = activeBudgets.isEmpty
      ? null
      : activeBudgets
            .map((budget) => budget.effectiveFrom)
            .reduce((a, b) => a.isBefore(b) ? a : b);
  return _AnalysisPeriodRange(
    start: start,
    end: end,
    label: label,
    monthCount: monthCount,
    usesCurrentBudgetBackfill:
        hasRange && earliestBudget != null && start.isBefore(earliestBudget),
    includesCurrentMonthSoFar:
        hasRange && end.year == now.year && end.month == now.month,
  );
}

String _periodLabel(
  DateTime start,
  DateTime end,
  int monthCount,
  DateTime now,
) {
  if (start.year == now.year && start.month == now.month) {
    return '${_monthName(start.month)} ${start.year} so far';
  }
  if (monthCount == 1) return '${_monthName(start.month)} ${start.year}';
  if (start.year == end.year) {
    return '${_monthName(start.month)} to ${_monthName(end.month)}, '
        '$monthCount months';
  }
  return '${_monthName(start.month)} ${start.year} to '
      '${_monthName(end.month)} ${end.year}, $monthCount months';
}

String _monthName(int month) => const [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
][month - 1];

Future<_AnalysisPeriodSelection?> _showPeriodSheet(
  BuildContext context, {
  required _AnalysisPeriodSelection initial,
  required DateTime? earliestTransaction,
  required DateTime now,
}) {
  var preset = initial.preset;
  var includeCurrentMonth = initial.includeCurrentMonth;
  var selectedMonth = initial.month;
  final today = DateTime.utc(now.year, now.month, now.day);
  final firstDate = earliestTransaction == null
      ? DateTime.utc(1900)
      : DateTime.utc(
          earliestTransaction.year,
          earliestTransaction.month,
          earliestTransaction.day,
        ).isAfter(today)
      ? today
      : DateTime.utc(
          earliestTransaction.year,
          earliestTransaction.month,
          earliestTransaction.day,
        );
  return showModalBottomSheet<_AnalysisPeriodSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Choose a period',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final option in const [
                  (_AnalysisPreset.lastThree, 'Last 3 months'),
                  (_AnalysisPreset.lastSix, 'Last 6 months'),
                  (_AnalysisPreset.allHistory, 'All history'),
                  (_AnalysisPreset.thisMonth, 'This month so far'),
                ])
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      preset == option.$1
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    title: Text(option.$2),
                    onTap: () => setSheetState(() {
                      preset = option.$1;
                      if (preset == _AnalysisPreset.thisMonth) {
                        includeCurrentMonth = true;
                      }
                    }),
                  ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    preset == _AnalysisPreset.month
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                  ),
                  title: Text(
                    preset == _AnalysisPreset.month
                        ? '${_monthName(selectedMonth.month)} ${selectedMonth.year}'
                        : 'Choose a month',
                  ),
                  onTap: () async {
                    final currentSelection = DateTime.utc(
                      selectedMonth.year,
                      selectedMonth.month,
                      1,
                    );
                    final initialDate = currentSelection.isBefore(firstDate)
                        ? firstDate
                        : currentSelection.isAfter(today)
                        ? today
                        : currentSelection;
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: initialDate,
                      firstDate: firstDate,
                      lastDate: today,
                      currentDate: today,
                      helpText: 'Select a month',
                    );
                    if (picked != null) {
                      setSheetState(() {
                        preset = _AnalysisPreset.month;
                        selectedMonth = DateTime.utc(picked.year, picked.month);
                        if (selectedMonth.year == now.year &&
                            selectedMonth.month == now.month) {
                          includeCurrentMonth = true;
                        }
                      });
                    }
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Include this month so far'),
                  value:
                      preset == _AnalysisPreset.thisMonth ||
                      includeCurrentMonth,
                  onChanged: preset == _AnalysisPreset.thisMonth
                      ? null
                      : (value) =>
                            setSheetState(() => includeCurrentMonth = value),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    _AnalysisPeriodSelection(
                      preset: preset,
                      includeCurrentMonth:
                          preset == _AnalysisPreset.thisMonth ||
                          includeCurrentMonth,
                      month: selectedMonth,
                    ),
                  ),
                  child: const Text('Apply period'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
