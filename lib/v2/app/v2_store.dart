import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../services/setup/setup_service.dart';
import 'v1_cutover.dart';
import 'v2_format.dart';

class V2Store {
  static const _importReviewDraftKey = 'import_review_draft';

  V2Store(this.database, {required this.insightTemplates, Uuid? uuid})
    : uuid = uuid ?? const Uuid(),
      setup = SetupService(database);

  final AppDatabase database;
  final InsightTemplatePack insightTemplates;
  final Uuid uuid;
  final SetupService setup;

  static Future<V2Store> open() async {
    final support = await getApplicationSupportDirectory();
    final databasePath = path.join(support.path, 'budget_audit_v2.sqlite');
    final database = AppDatabase(NativeDatabase(File(databasePath)));
    final templateJson = await rootBundle.loadString(
      'assets/copy/insights.en.json',
    );
    final templates = InsightTemplatePack.decode(templateJson);
    final store = V2Store(database, insightTemplates: templates);
    await V1Cutover(
      applicationSupportDirectory: support.path,
      destination: database,
      setup: store.setup,
    ).run();
    return store;
  }

  Future<void> close() => database.close();

  Future<String?> loadImportReviewDraft() async {
    final row = await (database.select(
      database.meta,
    )..where((item) => item.key.equals(_importReviewDraftKey))).getSingleOrNull();
    return row?.value;
  }

  Future<void> saveImportReviewDraft(String value) async {
    await database
        .into(database.meta)
        .insertOnConflictUpdate(
          MetaCompanion.insert(key: _importReviewDraftKey, value: value),
        );
  }

  Future<void> clearImportReviewDraft() async {
    await (database.delete(
      database.meta,
    )..where((item) => item.key.equals(_importReviewDraftKey))).go();
  }

  Future<String> currencyCode() async {
    final row = await (database.select(
      database.meta,
    )..where((item) => item.key.equals('currency'))).getSingleOrNull();
    final value = row?.value;
    if (value == null) return 'KES';
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(value)) {
      throw StateError('Saved currency setting is invalid');
    }
    return value;
  }

  Future<void> setCurrencyCode(String value) async {
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(value)) {
      throw ArgumentError.value(value, 'value', 'Must be a three-letter code');
    }
    await database
        .into(database.meta)
        .insertOnConflictUpdate(
          MetaCompanion.insert(key: 'currency', value: value),
        );
  }

  Future<List<Group>> groups({bool includeArchived = false}) {
    final query = database.select(database.groups)
      ..where(
        (row) =>
            includeArchived ? const Constant(true) : row.archivedAt.isNull(),
      )
      ..orderBy([(row) => OrderingTerm.asc(row.sort)]);
    return query.get();
  }

  Future<List<Category>> categories({bool includeArchived = false}) {
    final query = database.select(database.categories)
      ..where(
        (row) =>
            includeArchived ? const Constant(true) : row.archivedAt.isNull(),
      )
      ..orderBy([(row) => OrderingTerm.asc(row.name)]);
    return query.get();
  }

  Future<void> saveGroup({
    String? id,
    required String name,
    required String color,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError.value(name, 'name');
    final existing = await groups();
    if (existing.any(
      (group) =>
          group.id != id && group.name.toLowerCase() == cleanName.toLowerCase(),
    )) {
      throw StateError('A group with that name already exists');
    }
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    if (id == null) {
      await database
          .into(database.groups)
          .insert(
            GroupsCompanion.insert(
              id: uuid.v4(),
              name: cleanName,
              sort: existing.length,
              color: color,
              updatedAt: now,
            ),
          );
    } else {
      await (database.update(
        database.groups,
      )..where((row) => row.id.equals(id))).write(
        GroupsCompanion(name: Value(cleanName), updatedAt: Value(now)),
      );
    }
  }

  Future<void> archiveGroup(String id) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (database.update(database.groups)..where((row) => row.id.equals(id)))
        .write(GroupsCompanion(archivedAt: Value(now), updatedAt: Value(now)));
  }

  Future<String> saveCategory({
    String? id,
    required String name,
    required String color,
    String? groupId,
    required bool isSaving,
    String? budgetId,
    int? budgetAmountMinor,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError.value(name, 'name');
    if (budgetAmountMinor != null && budgetAmountMinor < 0) {
      throw ArgumentError.value(budgetAmountMinor, 'budgetAmountMinor');
    }
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final categoryId = id ?? uuid.v4();
    await database.transaction(() async {
      final existing = await categories();
      if (existing.any(
        (category) =>
            category.id != id &&
            category.name.toLowerCase() == cleanName.toLowerCase(),
      )) {
        throw StateError('A category with that name already exists');
      }

      if (id == null) {
        await database
            .into(database.categories)
            .insert(
              CategoriesCompanion.insert(
                id: categoryId,
                groupId: Value(groupId),
                name: cleanName,
                isSaving: isSaving,
                color: color,
                updatedAt: now,
              ),
            );
      } else {
        await (database.update(
          database.categories,
        )..where((row) => row.id.equals(id))).write(
          CategoriesCompanion(
            groupId: Value(groupId),
            name: Value(cleanName),
            isSaving: Value(isSaving),
            color: Value(color),
            updatedAt: Value(now),
          ),
        );
      }

      if (budgetId != null) {
        final budgets = await this.budgets(includeArchived: false);
        final latest = budgets
            .where(
              (budget) =>
                  budget.effectiveFrom <=
                  v2MonthEnd(DateTime.now()).millisecondsSinceEpoch,
            )
            .firstOrNull;
        if (latest?.id != budgetId) {
          throw StateError('The current budget is no longer available');
        }

        if (budgetAmountMinor == null) {
          await (database.delete(database.budgetLines)
                ..where((line) => line.budgetId.equals(budgetId))
                ..where((line) => line.categoryId.equals(categoryId)))
              .go();
        } else {
          await database
              .into(database.budgetLines)
              .insertOnConflictUpdate(
                BudgetLinesCompanion.insert(
                  budgetId: budgetId,
                  categoryId: categoryId,
                  amountMinor: budgetAmountMinor,
                ),
              );
        }
      }
    });
    return categoryId;
  }

  Future<void> archiveCategory(String id) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (database.update(
      database.categories,
    )..where((row) => row.id.equals(id))).write(
      CategoriesCompanion(archivedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<List<Budget>> budgets({bool includeArchived = true}) {
    final query = database.select(database.budgets)
      ..where(
        (row) =>
            includeArchived ? const Constant(true) : row.archivedAt.isNull(),
      )
      ..orderBy([(row) => OrderingTerm.desc(row.effectiveFrom)]);
    return query.get();
  }

  Future<List<BudgetLine>> budgetLines(String budgetId) {
    return (database.select(
      database.budgetLines,
    )..where((row) => row.budgetId.equals(budgetId))).get();
  }

  Future<void> createBudget({
    required String name,
    required DateTime effectiveFrom,
    required Map<String, int> categoryAmountsMinor,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError.value(name, 'name');
    if (categoryAmountsMinor.isEmpty ||
        categoryAmountsMinor.values.every((amount) => amount == 0) ||
        categoryAmountsMinor.values.any((amount) => amount < 0)) {
      throw ArgumentError.value(
        categoryAmountsMinor,
        'categoryAmountsMinor',
        'At least one non-negative budget amount must be greater than zero',
      );
    }
    final activeCategories = (await categories())
        .map((category) => category.id)
        .toSet();
    if (categoryAmountsMinor.keys.any(
      (categoryId) => !activeCategories.contains(categoryId),
    )) {
      throw StateError('Budget includes a category that is not active');
    }
    final existing = await budgets(includeArchived: false);
    final current = existing.isEmpty ? null : existing.first;
    await database.transaction(() async {
      final id = uuid.v4();
      final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch;
      await database
          .into(database.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: id,
              name: cleanName,
              period: 'monthly',
              effectiveFrom: effectiveFrom.toUtc().millisecondsSinceEpoch,
              supersedesId: current == null
                  ? const Value.absent()
                  : Value(current.id),
              updatedAt: timestamp,
            ),
          );
      for (final entry in categoryAmountsMinor.entries) {
        await database
            .into(database.budgetLines)
            .insert(
              BudgetLinesCompanion.insert(
                budgetId: id,
                categoryId: entry.key,
                amountMinor: entry.value,
              ),
            );
      }
    });
  }

  Future<void> addManualSaving({
    required String categoryId,
    required int amountMinor,
    required DateTime date,
    required String note,
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError.value(amountMinor, 'amountMinor');
    }
    final category = await (database.select(
      database.categories,
    )..where((row) => row.id.equals(categoryId))).getSingleOrNull();
    if (category == null || !category.isSaving || category.archivedAt != null) {
      throw StateError('Choose an active Set aside category');
    }
    final vendors = await (database.select(
      database.vendors,
    )..where((row) => row.name.equals('Manual entry'))).getSingleOrNull();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final vendorId = vendors?.id ?? uuid.v4();
    await database.transaction(() async {
      if (vendors == null) {
        await database
            .into(database.vendors)
            .insert(
              VendorsCompanion.insert(
                id: vendorId,
                name: 'Manual entry',
                updatedAt: now,
              ),
            );
      }
      await database
          .into(database.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: uuid.v4(),
              date: date.toUtc().millisecondsSinceEpoch,
              vendorId: vendorId,
              categoryId: categoryId,
              amountMinor: amountMinor,
              note: note.trim(),
              isManual: true,
              updatedAt: now,
            ),
          );
    });
  }

  Future<List<VendorDefaultView>> vendorDefaults() async {
    final rows = await database
        .customSelect(
          'SELECT vd.vendor_id, v.name AS vendor_name, vd.category_id, '
          'c.name AS category_name '
          'FROM vendor_defaults vd '
          'JOIN vendors v ON v.id = vd.vendor_id '
          'JOIN categories c ON c.id = vd.category_id '
          'ORDER BY v.name COLLATE NOCASE',
        )
        .get();
    return List.unmodifiable(
      rows.map(
        (row) => VendorDefaultView(
          vendorId: row.read<String>('vendor_id'),
          vendorName: row.read<String>('vendor_name'),
          categoryId: row.read<String>('category_id'),
          categoryName: row.read<String>('category_name'),
        ),
      ),
    );
  }

  Future<void> setVendorDefault({
    required String vendorId,
    required String categoryId,
  }) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final current = await (database.select(
      database.vendorDefaults,
    )..where((row) => row.vendorId.equals(vendorId))).getSingleOrNull();
    await database
        .into(database.vendorDefaults)
        .insertOnConflictUpdate(
          VendorDefaultsCompanion.insert(
            vendorId: vendorId,
            categoryId: categoryId,
            useCount: current == null ? 1 : current.useCount + 1,
            lastUsed: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> removeVendorDefault(String vendorId) async {
    await (database.delete(
      database.vendorDefaults,
    )..where((row) => row.vendorId.equals(vendorId))).go();
  }

  Future<void> recategorizeTransaction({
    required String transactionId,
    required String categoryId,
  }) async {
    final transaction = await (database.select(
      database.transactions,
    )..where((row) => row.id.equals(transactionId))).getSingleOrNull();
    if (transaction == null || transaction.deletedAt != null) {
      throw StateError('That transaction is no longer available');
    }
    final category = await (database.select(
      database.categories,
    )..where((row) => row.id.equals(categoryId))).getSingleOrNull();
    if (category == null || category.archivedAt != null) {
      throw StateError('Choose an active category');
    }
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await database.transaction(() async {
      await (database.update(
        database.transactions,
      )..where((row) => row.id.equals(transactionId))).write(
        TransactionsCompanion(
          categoryId: Value(categoryId),
          updatedAt: Value(now),
        ),
      );
      await setVendorDefault(
        vendorId: transaction.vendorId,
        categoryId: categoryId,
      );
    });
  }

  Future<List<ReportTransactionDetail>> transactions({
    DateTime? start,
    DateTime? end,
    String? categoryId,
    String? vendorId,
  }) async {
    final conditions = <String>['t.deleted_at IS NULL'];
    final variables = <Variable<Object>>[];
    if (start != null) {
      conditions.add('t.date >= ?');
      variables.add(
        Variable<int>(
          DateTime.utc(
            start.year,
            start.month,
            start.day,
          ).millisecondsSinceEpoch,
        ),
      );
    }
    if (end != null) {
      conditions.add('t.date < ?');
      variables.add(
        Variable<int>(
          DateTime.utc(
            end.year,
            end.month,
            end.day,
          ).add(const Duration(days: 1)).millisecondsSinceEpoch,
        ),
      );
    }
    if (categoryId != null) {
      conditions.add('t.category_id = ?');
      variables.add(Variable<String>(categoryId));
    }
    if (vendorId != null) {
      conditions.add('t.vendor_id = ?');
      variables.add(Variable<String>(vendorId));
    }
    final rows = await database
        .customSelect(
          'SELECT t.id, t.date, t.category_id, c.name AS category_name, '
          'c.archived_at AS category_archived_at, t.vendor_id, '
          'v.name AS vendor_name, t.amount_minor, t.note '
          'FROM transactions t '
          'JOIN categories c ON c.id = t.category_id '
          'JOIN vendors v ON v.id = t.vendor_id '
          'WHERE ${conditions.join(' AND ')} '
          'ORDER BY t.date DESC, t.id ASC',
          variables: variables,
        )
        .get();
    return List.unmodifiable(
      rows.map(
        (row) => ReportTransactionDetail(
          id: row.read<String>('id'),
          date: DateTime.fromMillisecondsSinceEpoch(
            row.read<int>('date'),
            isUtc: true,
          ),
          categoryId: row.read<String>('category_id'),
          categoryName: row.read<String>('category_name'),
          categoryArchived: row.read<int?>('category_archived_at') != null,
          vendorId: row.read<String>('vendor_id'),
          vendorName: row.read<String>('vendor_name'),
          amountMinor: row.read<int>('amount_minor'),
          note: row.read<String>('note'),
        ),
      ),
    );
  }

  Future<V2Snapshot> loadSnapshot({DateTime? at}) async {
    final now = at ?? DateTime.now();
    final currentStart = v2MonthStart(now);
    final currentEnd = v2MonthEnd(now);
    final historyStart = DateTime.utc(now.year, now.month - 5);
    final currency = await currencyCode();
    final allGroups = await groups(includeArchived: true);
    final allCategories = await categories(includeArchived: true);
    final allBudgets = await budgets();
    final allVendorDefaults = await vendorDefaults();
    final allLines = <BudgetLine>[];
    for (final budget in allBudgets) {
      allLines.addAll(await budgetLines(budget.id));
    }
    final details = await transactions(start: historyStart, end: now);
    final categoryModels = allCategories
        .map(
          (category) => ReportCategory(
            id: category.id,
            name: category.name,
            groupId: category.groupId,
            isSaving: category.isSaving,
            archived: category.archivedAt != null,
          ),
        )
        .toList();
    final linesByBudget = <String, List<ReportBudgetLine>>{};
    for (final line in allLines) {
      linesByBudget
          .putIfAbsent(line.budgetId, () => [])
          .add(
            ReportBudgetLine(
              categoryId: line.categoryId,
              amountMinor: line.amountMinor,
            ),
          );
    }
    final budgetModels = allBudgets
        .map(
          (budget) => BudgetVersion(
            id: budget.id,
            effectiveFrom: DateTime.fromMillisecondsSinceEpoch(
              budget.effectiveFrom,
              isUtc: true,
            ),
            archived: budget.archivedAt != null,
            lines: linesByBudget[budget.id] ?? const [],
          ),
        )
        .toList();
    final reportTransactions = details
        .map(
          (transaction) => ReportTransaction(
            id: transaction.id,
            date: transaction.date,
            categoryId: transaction.categoryId,
            amountMinor: transaction.amountMinor,
          ),
        )
        .toList();
    Report makeReport(DateTime start, DateTime end) {
      return const ReportBuilder().build(
        start: start,
        end: end,
        categories: categoryModels,
        budgets: budgetModels,
        transactions: reportTransactions,
      );
    }

    InsightPeriod insightPeriod(DateTime start, DateTime end) {
      final report = makeReport(start, end);
      final periodDetails = details
          .where(
            (detail) =>
                !detail.date.isBefore(start) && !detail.date.isAfter(end),
          )
          .toList();
      final lastActivity = <String, DateTime>{};
      final vendorTotals = <(String, String), int>{};
      final vendorNames = <String, String>{};
      for (final detail in periodDetails) {
        final latest = lastActivity[detail.categoryId];
        if (latest == null || detail.date.isAfter(latest)) {
          lastActivity[detail.categoryId] = detail.date;
        }
        final key = (detail.categoryId, detail.vendorId);
        vendorTotals.update(
          key,
          (value) => value + detail.amountMinor,
          ifAbsent: () => detail.amountMinor,
        );
        vendorNames[detail.vendorId] = detail.vendorName;
      }
      final unbudgeted = <String, int>{
        for (final category in report.categories)
          if (category.isUnbudgeted) category.category.id: category.spentMinor,
      };
      final vendorSpend = vendorTotals.entries
          .map(
            (entry) => (
              categoryId: entry.key.$1,
              vendor: InsightVendorSpend(
                vendorId: entry.key.$2,
                vendorName: vendorNames[entry.key.$2]!,
                amountMinor: entry.value,
              ),
            ),
          )
          .toList();
      return InsightPeriod(
        report: report,
        complete: false,
        asOf: now,
        unbudgetedByCategory: unbudgeted,
        lastActivityByCategory: lastActivity,
        vendorSpend: vendorSpend,
      );
    }

    final currentReport = makeReport(currentStart, currentEnd);
    final currentInsightPeriod = insightPeriod(currentStart, currentEnd);
    final history = List<InsightPeriod>.generate(3, (index) {
      final month = DateTime.utc(now.year, now.month - index - 1);
      final start = v2MonthStart(month);
      return insightPeriod(start, v2MonthEnd(month));
    });
    final insightResult = const InsightEngine().build(
      current: currentInsightPeriod,
      history: history,
    );
    List<V2FormattedInsight> formatInsights(List<Insight> insights) =>
        List.unmodifiable(
          insights.map((insight) {
            return V2FormattedInsight(
              kind: insight.kind,
              formatted: const InsightFormatter().format(
                insight: insight,
                pack: insightTemplates,
                currencyCode: currency,
              ),
            );
          }),
        );
    final allHistoryStart = DateTime.utc(now.year, now.month - 5);
    final monthly = const ReportReadModels().monthlyTotals(
      start: allHistoryStart,
      end: now,
      transactions: details,
    );
    final trend = const ReportReadModels().dailyCumulativeSpend(
      start: currentStart,
      end: now,
      transactions: details,
    );
    final liveBudget =
        budgetModels
            .where(
              (budget) =>
                  !budget.archived && !budget.effectiveFrom.isAfter(currentEnd),
            )
            .toList()
          ..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));
    final activeBudget = liveBudget.isEmpty ? null : liveBudget.first;
    return V2Snapshot(
      groups: List.unmodifiable(allGroups),
      categories: List.unmodifiable(allCategories),
      budgets: List.unmodifiable(allBudgets),
      vendorDefaults: List.unmodifiable(allVendorDefaults),
      activeBudget: activeBudget == null
          ? null
          : allBudgets.firstWhere((budget) => budget.id == activeBudget.id),
      activeBudgetLines: activeBudget == null
          ? const []
          : List.unmodifiable(
              allLines.where((line) => line.budgetId == activeBudget.id),
            ),
      report: currentReport,
      transactions: List.unmodifiable(details),
      homeInsights: formatInsights(insightResult.home),
      analysisInsights: formatInsights(insightResult.analysis),
      comparisonsAvailable: insightResult.comparisonsAvailable,
      trend: List.unmodifiable(trend),
      monthlyTotals: List.unmodifiable(monthly),
      currencyCode: currency,
      generatedAt: now,
    );
  }
}

class VendorDefaultView {
  const VendorDefaultView({
    required this.vendorId,
    required this.vendorName,
    required this.categoryId,
    required this.categoryName,
  });

  final String vendorId;
  final String vendorName;
  final String categoryId;
  final String categoryName;
}

class V2FormattedInsight {
  const V2FormattedInsight({required this.kind, required this.formatted});

  final InsightKind kind;
  final FormattedInsight formatted;
}

class V2Snapshot {
  const V2Snapshot({
    required this.groups,
    required this.categories,
    required this.budgets,
    required this.vendorDefaults,
    required this.activeBudget,
    required this.activeBudgetLines,
    required this.report,
    required this.transactions,
    required this.homeInsights,
    required this.analysisInsights,
    required this.comparisonsAvailable,
    required this.trend,
    required this.monthlyTotals,
    required this.currencyCode,
    required this.generatedAt,
  });

  final List<Group> groups;
  final List<Category> categories;
  final List<Budget> budgets;
  final List<VendorDefaultView> vendorDefaults;
  final Budget? activeBudget;
  final List<BudgetLine> activeBudgetLines;
  final Report report;
  final List<ReportTransactionDetail> transactions;
  final List<V2FormattedInsight> homeInsights;
  final List<V2FormattedInsight> analysisInsights;
  final bool comparisonsAvailable;
  final List<DailyCumulativePoint> trend;
  final List<MonthlySpendTotal> monthlyTotals;
  final String currencyCode;
  final DateTime generatedAt;
}
