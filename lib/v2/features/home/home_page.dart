import 'package:ba_core/ba_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/v2_format.dart';
import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';
import '../shared/v2_snapshot_view.dart';

class V2HomePage extends StatefulWidget {
  const V2HomePage({required this.store, super.key});

  final V2Store store;

  @override
  State<V2HomePage> createState() => _V2HomePageState();
}

class _V2HomePageState extends State<V2HomePage> {
  DateTime _month = v2MonthStart(DateTime.now());

  DateTime get _asOf {
    final today = DateTime.now();
    if (_month.year == today.year && _month.month == today.month) return today;
    return v2MonthEnd(_month);
  }

  void _changeMonth(int offset) {
    setState(() {
      _month = DateTime.utc(_month.year, _month.month + offset);
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final isCurrentMonth =
        _month.year == today.year && _month.month == today.month;
    return V2PageFrame(
      title: v2MonthName(_month),
      header: LayoutBuilder(
        builder: (context, constraints) {
          final monthLabel = Text(
            v2MonthName(_month),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineLarge,
          );
          final previousMonthButton = IconButton(
            tooltip: 'Previous month',
            visualDensity: VisualDensity.compact,
            onPressed: () => _changeMonth(-1),
            icon: const Icon(Icons.chevron_left),
          );
          final nextMonthButton = IconButton(
            tooltip: 'Next month',
            visualDensity: VisualDensity.compact,
            onPressed: isCurrentMonth ? null : () => _changeMonth(1),
            icon: const Icon(Icons.chevron_right),
          );
          final narrow = constraints.maxWidth < 640;
          final dateSelector = Row(
            mainAxisSize: narrow ? MainAxisSize.max : MainAxisSize.min,
            children: [
              if (narrow) Expanded(child: monthLabel) else monthLabel,
              previousMonthButton,
              nextMonthButton,
            ],
          );
          final addStatement = FilledButton.icon(
            onPressed: () => context.go('/import'),
            icon: const Icon(Icons.add),
            label: const Text('Add statement'),
          );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                dateSelector,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: addStatement),
              ],
            );
          }
          return Row(children: [dateSelector, const Spacer(), addStatement]);
        },
      ),
      child: V2SnapshotView(
        key: ValueKey('${_month.year}-${_month.month}'),
        store: widget.store,
        at: _asOf,
        builder: (context, snapshot, reload) {
          if (snapshot.transactions.isEmpty) {
            return _FirstRunHome(hasBudget: snapshot.activeBudget != null);
          }
          return _HomeContent(
            snapshot: snapshot,
            isCurrentMonth: isCurrentMonth,
          );
        },
      ),
    );
  }
}

class _FirstRunHome extends StatelessWidget {
  const _FirstRunHome({required this.hasBudget});

  final bool hasBudget;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          _HomeEmptyCard(hasBudget: hasBudget),
          const SizedBox(height: 20),
          const Wrap(
            spacing: 20,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              _FirstRunStep(number: '1', label: 'Add a statement'),
              _FirstRunStep(number: '2', label: 'Sort your vendors'),
              _FirstRunStep(number: '3', label: 'See what to change'),
            ],
          ),
        ],
      ),
    );
  }
}

class _HomeEmptyCard extends StatelessWidget {
  const _HomeEmptyCard({required this.hasBudget});

  final bool hasBudget;

  static const double _compactBreakpoint = 560;
  static const double _artAspect = 0.45;
  static const double _topInset = 12;
  static const double _rightBleedFactor = 0.03;
  static const double _heightFactor = 0.34;
  static const double _minHeroHeight = 240;
  static const double _maxHeroHeight = 380;
  static const double _wideOverscale = 1.18;
  // Compact
  static const double _compactArtWidthFactor =
      1.0; // art height vs card width (was 0.55)
  static const double _minCompactArt = 260; // was 180
  static const double _maxCompactArt = 440; // was 280
  static const double _compactVisible = 0.86; // fraction of art shown (ankles)
  static const double _compactRise =
      64; // how far she climbs beside the text button

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.surfaceLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final compact = width < _compactBreakpoint;
          return compact ? _compact(context, width) : _wide(context, width);
        },
      ),
    );
  }

  Widget _content(BuildContext context, {bool stackButtons = false}) {
    final theme = Theme.of(context);
    final palette = V2Palette.of(context);
    final buttons = [
      FilledButton.icon(
        onPressed: () => context.go('/import'),
        icon: const Icon(Icons.add),
        label: const Text('Add your first statement'),
      ),
      TextButton(
        onPressed: () => context.go('/budget'),
        child: Text(
          hasBudget ? 'View my budget first' : 'Set up my budget first',
        ),
      ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Let's find out where your money goes",
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          "Add a bank or M-PESA statement and I'll read it right "
          'here on your device. Nothing leaves it.',
          style: theme.textTheme.bodyLarge?.copyWith(color: palette.textMuted),
        ),
        const SizedBox(height: 20),
        stackButtons
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: buttons,
              )
            : Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: buttons,
              ),
      ],
    );
  }

  Widget _art(double height) => IgnorePointer(
    child: ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: const V2Illustration(name: 'moving-in'),
      ),
    ),
  );

  Widget _wide(BuildContext context, double width) {
    final heroHeight = (width * _heightFactor)
        .clamp(_minHeroHeight, _maxHeroHeight)
        .toDouble();
    final artHeight = heroHeight * _wideOverscale;
    final artWidth = artHeight * _artAspect;
    final bleed = artHeight * _rightBleedFactor;

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: heroHeight),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(top: _topInset, right: -bleed, child: _art(artHeight)),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 24, (artWidth - bleed) + 24, 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: _content(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compact(BuildContext context, double w) {
    final artH = (w * _compactArtWidthFactor)
        .clamp(_minCompactArt, _maxCompactArt)
        .toDouble();
    final stripH = artH * _compactVisible; // visible part of her
    final crop = artH - stripH; // cut off below the card edge (ankles)
    final bleed = artH * _rightBleedFactor;

    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Padding(
          // Space under the content so she has room; she rises by _compactRise.
          padding: EdgeInsets.fromLTRB(20, 24, 20, stripH - _compactRise),
          child: _content(context, stackButtons: true),
        ),
        Positioned(right: -bleed, bottom: -crop, child: _art(artH)),
      ],
    );
  }
}

class _FirstRunStep extends StatelessWidget {
  const _FirstRunStep({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return Text(
      '$number  $label',
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
    );
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent({required this.snapshot, required this.isCurrentMonth});

  final V2Snapshot snapshot;
  final bool isCurrentMonth;

  @override
  Widget build(BuildContext context) {
    final report = snapshot.report;
    final daysLeft = isCurrentMonth
        ? DateTime(report.end.year, report.end.month + 1, 0).day -
              DateTime.now().day
        : 0;
    final categories =
        report.categories
            .where(
              (category) =>
                  !category.category.isSaving && category.spentMinor > 0,
            )
            .toList()
          ..sort((a, b) => b.spentMinor.compareTo(a.spentMinor));
    final topCategories = categories.take(5).toList();
    final unbudgeted = report.unbudgetedSpendMinor;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final count = constraints.maxWidth >= 900 ? 3 : 1;
              if (count == 1) {
                return Column(
                  children: [
                    _statTile(
                      label: 'Spent',
                      value: report.spentMinor,
                      currencyCode: snapshot.currencyCode,
                      height: 188,
                      supportingText:
                          'of ${formatV2Money(report.budgetMinor, snapshot.currencyCode)} budget',
                      progress: report.budgetMinor <= 0
                          ? null
                          : report.spentMinor / report.budgetMinor,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _statTile(
                            label: 'Set aside',
                            value: report.setAsideMinor,
                            currencyCode: snapshot.currencyCode,
                            height: 188,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _statTile(
                            label: 'Left to spend',
                            value: report.remainingMinor,
                            currencyCode: snapshot.currencyCode,
                            height: 188,
                            supportingText: '$daysLeft days left',
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(
                    child: _statTile(
                      label: 'Spent',
                      value: report.spentMinor,
                      currencyCode: snapshot.currencyCode,
                      height: 188,
                      supportingText:
                          'of ${formatV2Money(report.budgetMinor, snapshot.currencyCode)} budget',
                      progress: report.budgetMinor <= 0
                          ? null
                          : report.spentMinor / report.budgetMinor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _statTile(
                      label: 'Set aside',
                      value: report.setAsideMinor,
                      currencyCode: snapshot.currencyCode,
                      height: 188,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _statTile(
                      label: 'Left to spend',
                      value: report.remainingMinor,
                      currencyCode: snapshot.currencyCode,
                      height: 188,
                      supportingText: '$daysLeft days left',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          if (snapshot.homeInsights.isNotEmpty) ...[
            v2SectionTitle(context, 'Worth a look'),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 840) {
                  return SizedBox(
                    height: 208,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: snapshot.homeInsights.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, index) {
                        final insight = snapshot.homeInsights[index];
                        return SizedBox(
                          width: 300,
                          child: _insightCard(context, insight),
                        );
                      },
                    ),
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (
                      var index = 0;
                      index < snapshot.homeInsights.length;
                      index++
                    ) ...[
                      if (index > 0) const SizedBox(width: 12),
                      Expanded(
                        child: _insightCard(
                          context,
                          snapshot.homeInsights[index],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
          ],
          v2SectionTitle(context, "Where it's going"),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              "Each bar compares spending with that category's own budget.",
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: V2Palette.of(context).textMuted,
              ),
            ),
          ),
          V2SectionCard(
            child: Column(
              children: [
                if (topCategories.isEmpty)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('No spending categories yet.'),
                  )
                else
                  for (final category in topCategories)
                    V2CategoryBar(
                      name: category.category.name,
                      spentMinor: category.spentMinor,
                      budgetMinor: category.budgetMinor,
                      currencyCode: snapshot.currencyCode,
                      onTap: () => context.go(
                        _transactionTarget(
                          category.category.id,
                          snapshot.report.start,
                        ),
                      ),
                    ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => context.go('/analysis'),
                    icon: const Icon(Icons.query_stats),
                    label: const Text('See full analysis'),
                  ),
                ),
              ],
            ),
          ),
          if (unbudgeted > 0) ...[
            const SizedBox(height: 16),
            V2SectionCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${formatV2Money(unbudgeted, snapshot.currencyCode)} '
                          'was spent on categories without an active budget '
                          'at the time.',
                        ),
                        const SizedBox(height: 6),
                       
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go(
                      Uri(
                        path: '/transactions',
                        queryParameters: {
                          'period': _periodKey(snapshot.report.start),
                          'unbudgeted': 'true',
                        },
                      ).toString(),
                    ),
                    child: const Text('See what'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'Encrypted on this device.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: V2Palette.of(context).textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statTile({
    required String label,
    required int value,
    required String currencyCode,
    required double height,
    String? supportingText,
    double? progress,
  }) {
    return V2StatTile(
      label: label,
      value: formatV2Money(value, currencyCode),
      height: height,
      supportingText: supportingText,
      progress: progress,
    );
  }

  Widget _insightCard(BuildContext context, V2FormattedInsight insight) {
    return V2InsightCard(
      insight: insight.formatted,
      kind: insight.kind,
      onPressed: () {
        final target = insight.formatted.target;
        if (target.kind == InsightTargetKind.trend) {
          context.go('/analysis');
          return;
        }
        context.go(
          Uri(
            path: '/transactions',
            queryParameters: {
              if (target.categoryId != null) 'category': target.categoryId!,
              if (target.vendorId != null) 'vendor': target.vendorId!,
              'period': _periodKey(snapshot.report.start),
              if (target.kind == InsightTargetKind.unbudgetedTransactions)
                'unbudgeted': 'true',
            },
          ).toString(),
        );
      },
    );
  }

  String _transactionTarget(String categoryId, DateTime period) => Uri(
    path: '/transactions',
    queryParameters: {'category': categoryId, 'period': _periodKey(period)},
  ).toString();

  String _periodKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';
}
