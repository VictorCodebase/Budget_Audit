import 'package:ba_data/ba_data.dart';
import 'package:flutter/material.dart';

import '../../app/v2_format.dart';
import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';
import '../shared/v2_snapshot_view.dart';

class V2BudgetPage extends StatelessWidget {
  const V2BudgetPage({required this.store, super.key});

  final V2Store store;

  @override
  Widget build(BuildContext context) {
    return V2PageFrame(
      title: 'Budget',
      child: V2SnapshotView(
        store: store,
        builder: (context, snapshot, reload) {
          if (snapshot.activeBudget == null) {
            return V2EmptyState(
              title: 'Your first budget starts here',
              message:
                  'Choose a starting point, then set the amounts that feel right.',
              actionLabel: 'Create a budget',
              onAction: () => _createBudget(context, snapshot, reload),
            );
          }
          return _BudgetContent(
            store: store,
            snapshot: snapshot,
            onCreate: () => _createBudget(context, snapshot, reload),
          );
        },
      ),
    );
  }

  Future<void> _createBudget(
    BuildContext context,
    V2Snapshot snapshot,
    VoidCallback reload,
  ) async {
    final saved = await V2ResponsiveModal.show<bool>(
      context,
      child: _BudgetEditor(store: store, snapshot: snapshot),
    );
    if (saved == true && context.mounted) {
      reload();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your new budget version is ready.')),
      );
    }
  }
}

class _BudgetContent extends StatelessWidget {
  const _BudgetContent({
    required this.store,
    required this.snapshot,
    required this.onCreate,
  });

  final V2Store store;
  final V2Snapshot snapshot;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final budget = snapshot.activeBudget!;
    final amounts = {
      for (final line in snapshot.activeBudgetLines)
        line.categoryId: line.amountMinor,
    };
    final categories = snapshot.categories
        .where((category) => category.archivedAt == null)
        .toList();
    final categoriesById = {
      for (final category in categories) category.id: category,
    };
    final groupsById = {for (final group in snapshot.groups) group.id: group};
    final categoryGroups = <String, List<Category>>{};
    for (final category in categories.where(
      (category) => amounts.containsKey(category.id),
    )) {
      final groupId = category.groupId ?? '';
      categoryGroups.putIfAbsent(groupId, () => []).add(category);
    }
    final total = amounts.values.fold<int>(0, (sum, amount) => sum + amount);
    final oldBudgets =
        snapshot.budgets
            .where(
              (version) =>
                  version.id != budget.id && version.archivedAt == null,
            )
            .toList()
          ..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1000;
              final active = _activeBudgetCard(
                context,
                budget,
                categoriesById,
                amounts,
                categoryGroups,
                groupsById,
                total,
                snapshot.currencyCode,
              );
              final history = _historyCard(
                context,
                store,
                oldBudgets,
                categoriesById,
                snapshot,
              );
              if (!wide) {
                return Column(
                  children: [active, const SizedBox(height: 16), history],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: active),
                  const SizedBox(width: 16),
                  Expanded(child: history),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _activeBudgetCard(
    BuildContext context,
    Budget budget,
    Map<String, Category> categoriesById,
    Map<String, int> amounts,
    Map<String, List<Category>> categoryGroups,
    Map<String, Group> groupsById,
    int total,
    String currencyCode,
  ) {
    final palette = V2Palette.of(context);
    final effective = DateTime.fromMillisecondsSinceEpoch(
      budget.effectiveFrom,
      isUtc: true,
    );
    final lines = <Widget>[];
    for (final entry in categoryGroups.entries) {
      final group = groupsById[entry.key];
      final groupTotal = entry.value.fold<int>(
        0,
        (sum, category) => sum + (amounts[category.id] ?? 0),
      );
      lines.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: V2DisclosureCard(
            title: group?.name ?? 'Ungrouped',
            summary: formatV2Money(groupTotal, currencyCode),
            initiallyExpanded: true,
            child: Column(
              children: [
                for (final category in entry.value)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(child: Text(category.name)),
                        if (category.isSaving) ...[
                          V2StatusChip(
                            label: 'Set aside',
                            color: palette.onTrack,
                          ),
                          const SizedBox(width: 12),
                        ],
                        Text(
                          formatV2Money(
                            amounts[category.id] ?? 0,
                            currencyCode,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V2SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${v2MonthName(effective)} budget',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const V2StatusChip(label: 'Current'),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${formatV2Money(total, currencyCode)} across '
                '${amounts.length} categories',
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add),
                  label: const Text('Create a new version'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...lines,
      ],
    );
  }

  Widget _historyCard(
    BuildContext context,
    V2Store store,
    List<Budget> history,
    Map<String, Category> categoriesById,
    V2Snapshot snapshot,
  ) {
    return V2SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Budget history', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('Past budgets are kept so your history stays accurate.'),
          const SizedBox(height: 12),
          if (history.isEmpty)
            const Text('Older versions will appear here.')
          else
            for (final budget in history)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(budget.name),
                subtitle: Text(_budgetDateRange(budget, history)),
                trailing: TextButton(
                  onPressed: () => _showBudgetVersion(
                    context,
                    store,
                    budget,
                    categoriesById,
                    snapshot.currencyCode,
                  ),
                  child: const Text('View'),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _showBudgetVersion(
    BuildContext context,
    V2Store store,
    Budget budget,
    Map<String, Category> categoriesById,
    String currencyCode,
  ) async {
    final lines = await store.budgetLines(budget.id);
    if (!context.mounted) return;
    await V2ResponsiveModal.show<void>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(budget.name, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      categoriesById[line.categoryId]?.name ??
                          'Archived category',
                    ),
                  ),
                  Text(formatV2Money(line.amountMinor, currencyCode)),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    );
  }

  String _budgetDateRange(Budget budget, List<Budget> history) {
    final from = DateTime.fromMillisecondsSinceEpoch(
      budget.effectiveFrom,
      isUtc: true,
    );
    final next = history
        .where((item) => item.effectiveFrom > budget.effectiveFrom)
        .map(
          (item) => DateTime.fromMillisecondsSinceEpoch(
            item.effectiveFrom,
            isUtc: true,
          ),
        )
        .fold<DateTime?>(null, (nearest, date) {
          if (nearest == null || date.isBefore(nearest)) return date;
          return nearest;
        });
    final end = next?.subtract(const Duration(days: 1));
    return end == null
        ? 'From ${v2MonthName(from)}'
        : '${v2MonthName(from)} to ${v2MonthName(end)}';
  }
}

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({required this.store, required this.snapshot});

  final V2Store store;
  final V2Snapshot snapshot;

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  final _nameController = TextEditingController();
  final _totalController = TextEditingController();
  final _amountControllers = <String, TextEditingController>{};
  String _shape = 'copy';
  DateTime _effectiveFrom = DateTime.now();
  String? _error;
  bool _saving = false;
  bool _historyHasSpending = true;
  final Set<String> _includedCategoryIds = {};

  List<Category> get _categories => widget.snapshot.categories
      .where((category) => category.archivedAt == null)
      .toList();

  Map<String, int> get _currentAmounts => {
    for (final line in widget.snapshot.activeBudgetLines)
      line.categoryId: line.amountMinor,
  };

  @override
  void initState() {
    super.initState();
    _nameController.text =
        'Budget ${v2MonthName(DateTime.now()).split(' ').join(' ')}';
    for (final category in _categories) {
      final amount = _currentAmounts[category.id] ?? 0;
      _amountControllers[category.id] = TextEditingController(
        text: (amount / 100).toStringAsFixed(amount % 100 == 0 ? 0 : 2),
      );
    }
    if (widget.snapshot.activeBudget == null) {
      _includedCategoryIds.addAll(_categories.map((category) => category.id));
    } else {
      _includedCategoryIds.addAll(
        _currentAmounts.keys.where(
          (categoryId) =>
              _categories.any((category) => category.id == categoryId),
        ),
      );
    }
    _totalController.text =
        (_currentAmounts.values.fold<int>(0, (sum, amount) => sum + amount) /
                100)
            .toStringAsFixed(0);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _totalController.dispose();
    for (final controller in _amountControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _selectShape(String shape) async {
    Map<String, int> historyAmounts = const {};
    if (shape == 'history') {
      try {
        historyAmounts = await widget.store.averageMonthlySpendByCategory();
      } on Exception {
        if (mounted) {
          setState(
            () => _error = 'Recent spending could not be loaded. Try again.',
          );
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _shape = shape;
      _error = null;
      if (shape == 'blank') {
        _includedCategoryIds
          ..clear()
          ..addAll(_categories.map((category) => category.id));
        for (final controller in _amountControllers.values) {
          controller.text = '0';
        }
      } else if (shape == 'copy') {
        _includedCategoryIds
          ..clear()
          ..addAll(
            _currentAmounts.keys.where(
              (categoryId) =>
                  _categories.any((category) => category.id == categoryId),
            ),
          );
        for (final category in _categories) {
          final amount = _currentAmounts[category.id] ?? 0;
          _amountControllers[category.id]!.text = (amount / 100)
              .toStringAsFixed(amount % 100 == 0 ? 0 : 2);
        }
      } else if (shape == 'history') {
        _historyHasSpending = historyAmounts.values.any((amount) => amount > 0);
        _includedCategoryIds
          ..clear()
          ..addAll(
            historyAmounts.entries
                .where((entry) => entry.value > 0)
                .map((entry) => entry.key),
          );
        for (final category in _categories) {
          final amount = historyAmounts[category.id] ?? 0;
          _amountControllers[category.id]!.text = (amount / 100)
              .toStringAsFixed(amount % 100 == 0 ? 0 : 2);
        }
      } else {
        _includedCategoryIds
          ..clear()
          ..addAll(_categories.map((category) => category.id));
        _applyFiftyThirtyTwenty();
      }
    });
  }

  void _applyFiftyThirtyTwenty() {
    final totalMinor = parseMoneyInput(_totalController.text) ?? 0;
    final groups = [...widget.snapshot.groups]
      ..sort((a, b) => a.sort.compareTo(b.sort));
    final shareByGroup = <String, int>{
      for (var index = 0; index < groups.length && index < 3; index++)
        groups[index].id: const [50, 30, 20][index],
    };
    final categoriesByGroup = <String, List<Category>>{};
    for (final category in _categories) {
      final groupId = category.groupId ?? '';
      categoriesByGroup.putIfAbsent(groupId, () => []).add(category);
    }
    for (final category in _categories) {
      final groupId = category.groupId ?? '';
      final members = categoriesByGroup[groupId]!;
      final groupAmount = (totalMinor * (shareByGroup[groupId] ?? 0) / 100)
          .round();
      final each = members.isEmpty ? 0 : groupAmount ~/ members.length;
      _amountControllers[category.id]!.text = (each / 100).toStringAsFixed(
        each % 100 == 0 ? 0 : 2,
      );
    }
  }

  Future<void> _pickEffectiveDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _effectiveFrom,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null) setState(() => _effectiveFrom = date);
  }

  Future<void> _save() async {
    final amounts = <String, int>{};
    for (final category in _categories) {
      if (!_includedCategoryIds.contains(category.id)) continue;
      final amount = parseMoneyInput(_amountControllers[category.id]!.text);
      if (amount == null) {
        setState(() => _error = 'Enter a valid amount for every category.');
        return;
      }
      amounts[category.id] = amount;
    }
    if (amounts.isEmpty || amounts.values.every((amount) => amount == 0)) {
      setState(
        () => _error =
            'Include at least one category and set an amount above zero.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.createBudget(
        name: _nameController.text,
        effectiveFrom: _effectiveFrom,
        categoryAmountsMinor: amounts,
      );
      if (mounted) Navigator.pop(context, true);
    } on ArgumentError {
      setState(
        () => _error = 'Check the budget name and amounts, then try again.',
      );
    } on StateError {
      setState(
        () => _error = 'One of these categories is no longer available.',
      );
    } on Exception {
      setState(() => _error = 'The new budget version could not be saved.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = _categories;
    final categoryGroups = <String, List<Category>>{};
    for (final category in categories) {
      categoryGroups
          .putIfAbsent(category.groupId ?? '', () => [])
          .add(category);
    }
    final groups = {
      for (final group in widget.snapshot.groups) group.id: group,
    };
    final totalMinor = _categories.fold<int>(
      0,
      (sum, category) =>
          sum +
          (_includedCategoryIds.contains(category.id)
              ? parseMoneyInput(_amountControllers[category.id]!.text) ?? 0
              : 0),
    );
    final leftToAllocateMinor =
        (parseMoneyInput(_totalController.text) ?? 0) - totalMinor;
    final allocationLabel = _shape == 'split'
        ? 'Left to allocate ${formatV2Money(leftToAllocateMinor, widget.snapshot.currencyCode)}'
        : 'Total ${formatV2Money(totalMinor, widget.snapshot.currencyCode)}';
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: 720,
        height: constraints.hasBoundedHeight
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  Text(
                    'Create a new budget version',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(labelText: 'Budget name'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Starts ${_effectiveFrom.year}-'
                          '${_effectiveFrom.month.toString().padLeft(2, '0')}-'
                          '${_effectiveFrom.day.toString().padLeft(2, '0')}',
                        ),
                      ),
                      TextButton(
                        onPressed: _pickEffectiveDate,
                        child: const Text('Change date'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (id, label) in const [
                        ('blank', 'Start blank'),
                        ('copy', 'Copy last month'),
                        ('split', '50/30/20 by group'),
                        ('history', 'From my spending'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _shape == id,
                          onSelected:
                              id == 'copy' &&
                                  widget.snapshot.activeBudget == null
                              ? null
                              : (_) => _selectShape(id),
                        ),
                    ],
                  ),
                  if (_shape == 'split') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _totalController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText:
                            'Monthly total (${widget.snapshot.currencyCode})',
                      ),
                      onChanged: (_) => setState(_applyFiftyThirtyTwenty),
                    ),
                  ],
                  if (_shape == 'history') ...[
                    const SizedBox(height: 8),
                    Text(
                      _historyHasSpending
                          ? 'Uses the average for the last 3 complete months. '
                                'Months with no recorded spending count as zero.'
                          : 'No categorized spending was found in the last 3 '
                                'complete months. You can still add amounts.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 12),
                  for (final entry in categoryGroups.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: V2DisclosureCard(
                        title: groups[entry.key]?.name ?? 'Ungrouped',
                        initiallyExpanded: true,
                        child: Column(
                          children: [
                            for (final category in entry.value)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Checkbox(
                                          value: _includedCategoryIds.contains(
                                            category.id,
                                          ),
                                          onChanged: _saving
                                              ? null
                                              : (included) => setState(() {
                                                  if (included == true) {
                                                    _includedCategoryIds.add(
                                                      category.id,
                                                    );
                                                  } else {
                                                    _includedCategoryIds.remove(
                                                      category.id,
                                                    );
                                                  }
                                                }),
                                        ),
                                        Expanded(
                                          child: Text(
                                            category.name,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleSmall,
                                          ),
                                        ),
                                      ],
                                    ),
                                    TextField(
                                      controller:
                                          _amountControllers[category.id],
                                      enabled:
                                          !_saving &&
                                          _includedCategoryIds.contains(
                                            category.id,
                                          ),
                                      scrollPadding: EdgeInsets.only(
                                        bottom:
                                            MediaQuery.viewInsetsOf(
                                              context,
                                            ).bottom +
                                            24,
                                      ),
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      decoration: InputDecoration(
                                        labelText: widget.snapshot.currencyCode,
                                        isDense: true,
                                      ),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: V2Palette.of(context).over),
              ),
            ],
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final total = Text(
                  allocationLabel,
                  style: Theme.of(context).textTheme.titleMedium,
                );
                final cancel = TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                );
                if (constraints.maxWidth < 460) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      total,
                      Row(
                        children: [
                          cancel,
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed: _saving ? null : _save,
                              child: Text(_saving ? 'Saving…' : 'Save'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: total),
                    cancel,
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving…' : 'Save as new version'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
