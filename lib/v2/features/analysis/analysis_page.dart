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
            _AnalysisContent(snapshot: snapshot),
      ),
    );
  }
}

class _AnalysisContent extends StatelessWidget {
  const _AnalysisContent({required this.snapshot});

  final V2Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<CategoryReport>>{};
    for (final category in snapshot.report.categories) {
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
    for (final transaction in snapshot.transactions) {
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
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (snapshot.analysisInsights.isNotEmpty) ...[
            v2SectionTitle(context, "What I'd look at"),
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
                          onPressed: () => _openTarget(context, insight),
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
          _SpendTrend(snapshot: snapshot),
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
      ),
    );
  }

  void _openTarget(BuildContext context, V2FormattedInsight insight) {
    final target = insight.formatted.target;
    if (target.kind == InsightTargetKind.trend) {
      context.go('/analysis');
      return;
    }
    final period =
        '${snapshot.report.start.year}-'
        '${snapshot.report.start.month.toString().padLeft(2, '0')}';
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
  const _SpendTrend({required this.snapshot});

  final V2Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final trend = snapshot.trend;
    final daysInMonth = DateTime(
      snapshot.report.end.year,
      snapshot.report.end.month + 1,
      0,
    ).day;
    final elapsedDays = trend.length;
    final actualSpots = [
      for (var index = 0; index < trend.length; index++)
        FlSpot((index + 1).toDouble(), trend[index].cumulativeSpendMinor / 100),
    ];
    final budget = snapshot.report.budgetMinor / 100;
    final paceSpots = [
      FlSpot(1, budget / daysInMonth),
      FlSpot(daysInMonth.toDouble(), budget),
    ];
    final projected = elapsedDays == 0
        ? 0.0
        : trend.last.cumulativeSpendMinor * daysInMonth / elapsedDays / 100;
    final projectionSpots = elapsedDays < daysInMonth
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
                                snapshot.currencyCode,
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
          'Solid: spent · dashed: budget pace · light dashed: projection',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
        ),
        if (trend.isNotEmpty)
          Text(
            projected > budget
                ? 'On this pace you may finish about '
                      '${formatV2Money(((projected - budget) * 100).round(), snapshot.currencyCode)} over.'
                : 'The current pace is within this month’s budget.',
          ),
        const SizedBox(height: 16),
        _MonthlyTotals(snapshot: snapshot),
      ],
    );
  }
}

class _MonthlyTotals extends StatelessWidget {
  const _MonthlyTotals({required this.snapshot});

  final V2Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final totals = snapshot.monthlyTotals;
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
