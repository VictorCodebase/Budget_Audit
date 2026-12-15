import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/v2_format.dart';
import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';

class V2TransactionsPage extends StatefulWidget {
  const V2TransactionsPage({
    required this.store,
    this.categoryId,
    this.vendorId,
    this.period,
    this.unbudgetedOnly = false,
    super.key,
  });

  final V2Store store;
  final String? categoryId;
  final String? vendorId;
  final String? period;
  final bool unbudgetedOnly;

  @override
  State<V2TransactionsPage> createState() => _V2TransactionsPageState();
}

class _V2TransactionsPageState extends State<V2TransactionsPage> {
  late String? _categoryId = widget.categoryId;
  late String? _vendorId = widget.vendorId;
  late String? _period = widget.period ?? _periodKey(DateTime.now());
  late Future<_TransactionData> _data = _load();

  @override
  void didUpdateWidget(covariant V2TransactionsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categoryId != widget.categoryId ||
        oldWidget.vendorId != widget.vendorId ||
        oldWidget.period != widget.period ||
        oldWidget.unbudgetedOnly != widget.unbudgetedOnly) {
      _categoryId = widget.categoryId;
      _vendorId = widget.vendorId;
      _period = widget.period ?? _periodKey(DateTime.now());
      _data = _load();
    }
  }

  Future<_TransactionData> _load() async {
    final period = _parsePeriod(_period);
    final start = DateTime.utc(period.year, period.month);
    final end = DateTime.utc(
      period.year,
      period.month + 1,
    ).subtract(const Duration(days: 1));
    final categories = await widget.store.categories(includeArchived: true);
    final transactions = await widget.store.transactions(
      start: start,
      end: end,
    );
    final selectedCategoryId =
        categories.any((category) => category.id == _categoryId)
        ? _categoryId
        : null;
    final selectedVendorId =
        transactions.any((transaction) => transaction.vendorId == _vendorId)
        ? _vendorId
        : null;
    final budgets = <BudgetVersion>[];
    if (widget.unbudgetedOnly) {
      for (final budget in await widget.store.budgets()) {
        final lines = await widget.store.budgetLines(budget.id);
        budgets.add(
          BudgetVersion(
            id: budget.id,
            effectiveFrom: DateTime.fromMillisecondsSinceEpoch(
              budget.effectiveFrom,
              isUtc: true,
            ),
            archived: budget.archivedAt != null,
            lines: [
              for (final line in lines)
                ReportBudgetLine(
                  categoryId: line.categoryId,
                  amountMinor: line.amountMinor,
                ),
            ],
          ),
        );
      }
    }
    final categoriesById = {
      for (final category in categories) category.id: category,
    };
    final filtered = transactions.where((transaction) {
      if (selectedCategoryId != null &&
          transaction.categoryId != selectedCategoryId) {
        return false;
      }
      if (selectedVendorId != null &&
          transaction.vendorId != selectedVendorId) {
        return false;
      }
      if (widget.unbudgetedOnly) {
        final category = categoriesById[transaction.categoryId];
        if (category == null || category.isSaving) return false;
        final activeBudget = const BudgetResolver().resolve(
          date: transaction.date,
          budgets: budgets,
        );
        final hasBudget =
            activeBudget?.lines.any(
              (line) => line.categoryId == category.id && line.amountMinor > 0,
            ) ??
            false;
        if (hasBudget) return false;
      }
      return true;
    }).toList();
    return _TransactionData(
      categories: categories,
      transactions: filtered,
      allTransactions: transactions,
      currencyCode: await widget.store.currencyCode(),
      categoryId: selectedCategoryId,
      vendorId: selectedVendorId,
    );
  }

  DateTime _parsePeriod(String? value) {
    if (value == null) return DateTime.now();
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(value);
    if (match == null) throw const FormatException('Choose a valid month.');
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    if (month < 1 || month > 12) {
      throw const FormatException('Choose a valid month.');
    }
    return DateTime.utc(year, month);
  }

  String _periodKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  void _reload() {
    setState(() {
      _data = _load();
    });
  }

  void _setFilter({String? categoryId, String? vendorId, String? period}) {
    setState(() {
      if (categoryId != null || _categoryId != null) _categoryId = categoryId;
      if (vendorId != null || _vendorId != null) _vendorId = vendorId;
      if (period != null) _period = period;
      _data = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return V2PageFrame(
      title: 'Transactions',
      child: FutureBuilder<_TransactionData>(
        future: _data,
        builder: (context, result) {
          if (result.hasError) {
            return V2ErrorState(
              message: result.error is FormatException
                  ? 'Choose a valid month to see its transactions.'
                  : 'Your transactions could not be loaded.',
              onRetry: _reload,
            );
          }
          if (!result.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _TransactionList(
            data: result.requireData,
            categoryId: result.requireData.categoryId,
            vendorId: result.requireData.vendorId,
            period: _period!,
            onCategoryChanged: (value) => _setFilter(categoryId: value),
            onVendorChanged: (value) => _setFilter(vendorId: value),
            onPeriodChanged: (value) => _setFilter(period: value),
            onRecategorize: (transaction, categoryId) async {
              try {
                await widget.store.recategorizeTransaction(
                  transactionId: transaction.id,
                  categoryId: categoryId,
                );
                _reload();
              } on StateError {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'That transaction or category is no longer available.',
                    ),
                  ),
                );
              }
            },
          );
        },
      ),
    );
  }
}

class _TransactionData {
  const _TransactionData({
    required this.categories,
    required this.transactions,
    required this.allTransactions,
    required this.currencyCode,
    required this.categoryId,
    required this.vendorId,
  });

  final List<Category> categories;
  final List<ReportTransactionDetail> transactions;
  final List<ReportTransactionDetail> allTransactions;
  final String currencyCode;
  final String? categoryId;
  final String? vendorId;
}

class _TransactionList extends StatelessWidget {
  const _TransactionList({
    required this.data,
    required this.categoryId,
    required this.vendorId,
    required this.period,
    required this.onCategoryChanged,
    required this.onVendorChanged,
    required this.onPeriodChanged,
    required this.onRecategorize,
  });

  final _TransactionData data;
  final String? categoryId;
  final String? vendorId;
  final String period;
  final ValueChanged<String?> onCategoryChanged;
  final ValueChanged<String?> onVendorChanged;
  final ValueChanged<String?> onPeriodChanged;
  final Future<void> Function(
    ReportTransactionDetail transaction,
    String categoryId,
  )
  onRecategorize;

  @override
  Widget build(BuildContext context) {
    final activeCategories = data.categories
        .where((category) => category.archivedAt == null)
        .toList();
    final vendors = <String, String>{
      for (final transaction in data.allTransactions)
        transaction.vendorId: transaction.vendorName,
    };
    final currentPeriod = _readPeriod(period);
    final months = List.generate(
      12,
      (index) => DateTime.utc(currentPeriod.year, currentPeriod.month - index),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 180,
              child: DropdownButtonFormField<String>(
                initialValue: period,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Month'),
                items: [
                  for (final month in months)
                    DropdownMenuItem(
                      value:
                          '${month.year}-${month.month.toString().padLeft(2, '0')}',
                      child: Text(
                        v2MonthName(month),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: onPeriodChanged,
              ),
            ),
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<String?>(
                initialValue: categoryId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'All categories',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (final category in data.categories)
                    DropdownMenuItem<String?>(
                      value: category.id,
                      enabled: category.archivedAt == null,
                      child: Text(
                        category.archivedAt == null
                            ? category.name
                            : '${category.name} (archived)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: onCategoryChanged,
              ),
            ),
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<String?>(
                initialValue: vendorId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Vendor'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'All vendors',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (final entry in vendors.entries)
                    DropdownMenuItem<String?>(
                      value: entry.key,
                      child: Text(entry.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: onVendorChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: data.transactions.isEmpty
              ? const V2EmptyState(
                  title: 'No transactions here',
                  message: 'Try another month or clear one of the filters.',
                )
              : ListView.separated(
                  itemCount: data.transactions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final transaction = data.transactions[index];
                    return _TransactionTile(
                      transaction: transaction,
                      categories: activeCategories,
                      allCategories: data.categories,
                      currencyCode: data.currencyCode,
                      onCategoryChanged: (categoryId) {
                        if (categoryId != null) {
                          onRecategorize(transaction, categoryId);
                        }
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.transaction,
    required this.categories,
    required this.allCategories,
    required this.currencyCode,
    required this.onCategoryChanged,
  });

  final ReportTransactionDetail transaction;
  final List<Category> categories;
  final List<Category> allCategories;
  final String currencyCode;
  final ValueChanged<String?> onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    final current = allCategories
        .where((category) => category.id == transaction.categoryId)
        .firstOrNull;
    final choices = [
      if (current != null) current,
      ...categories.where((category) => category.id != current?.id),
    ];
    return V2SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                transaction.vendorName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '${DateFormat.yMMMd().format(transaction.date.toLocal())}'
                '${transaction.note.isEmpty ? '' : ' · ${transaction.note}'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: V2Palette.of(context).textMuted,
                ),
              ),
            ],
          );
          final categoryMenu = DropdownButtonFormField<String>(
            initialValue: current?.id,
            decoration: const InputDecoration(
              labelText: 'Category',
              isDense: true,
            ),
            items: [
              for (final category in choices)
                DropdownMenuItem(
                  value: category.id,
                  enabled: category.archivedAt == null,
                  child: Text(
                    category.archivedAt == null
                        ? category.name
                        : '${category.name} (archived)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            isExpanded: true,
            onChanged: onCategoryChanged,
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: details),
                    const SizedBox(width: 8),
                    Text(
                      formatV2Money(transaction.amountMinor, currencyCode),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                categoryMenu,
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 4, child: details),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: categoryMenu),
              const SizedBox(width: 16),
              Text(
                formatV2Money(transaction.amountMinor, currencyCode),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          );
        },
      ),
    );
  }
}

DateTime _readPeriod(String value) {
  final parts = value.split('-');
  return DateTime.utc(int.parse(parts[0]), int.parse(parts[1]));
}
