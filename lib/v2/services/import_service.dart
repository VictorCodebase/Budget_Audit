import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../adapters/pdf_positioned_words.dart';

class StatementImportDocument {
  final List<PositionedWord>? positionedWords;
  final CsvDocument? csv;
  final OfxDocument? ofx;

  const StatementImportDocument.positionedWords(this.positionedWords)
    : csv = null,
      ofx = null;

  const StatementImportDocument.csv(this.csv)
    : positionedWords = null,
      ofx = null;

  const StatementImportDocument.ofx(this.ofx)
    : positionedWords = null,
      csv = null;
}

abstract class StatementImportAdapter {
  StatementImportDocument adapt(File file, {String? password});
}

class BuiltInStatementImportAdapter implements StatementImportAdapter {
  const BuiltInStatementImportAdapter();

  Future<StatementImportDocument> adaptAsync(
    File file, {
    String? password,
    void Function(int completedPages, int totalPages)? onPdfProgress,
  }) async {
    final extension = file.path.split('.').last.toLowerCase();
    if (extension == 'pdf') {
      final words = await PdfPositionedWordAdapter().extractAsync(
        file,
        password: password,
        onProgress: onPdfProgress,
      );
      return StatementImportDocument.positionedWords(words);
    }
    await Future<void>.delayed(Duration.zero);
    return adapt(file, password: password);
  }

  @override
  StatementImportDocument adapt(File file, {String? password}) {
    final extension = file.path.split('.').last.toLowerCase();
    if (extension == 'csv') {
      return StatementImportDocument.csv(
        const CsvExtractor().extractFile(file),
      );
    }
    if (extension == 'ofx' || extension == 'qfx') {
      return StatementImportDocument.ofx(
        const OfxExtractor().extractFile(file),
      );
    }
    return StatementImportDocument.positionedWords(
      PdfPositionedWordAdapter().extract(file, password: password),
    );
  }
}

class VendorSuggestion {
  final String vendorName;
  final String? categoryId;

  const VendorSuggestion({required this.vendorName, this.categoryId});
}

class ImportResult {
  final ReconciliationResult reconciliation;
  final int importedCount;
  final int duplicateCount;
  final int skippedCreditCount;
  final int ignoredTransactionCount;
  final List<String> parseErrors;
  final List<VendorSuggestion> suggestions;

  const ImportResult({
    required this.reconciliation,
    required this.importedCount,
    required this.duplicateCount,
    required this.skippedCreditCount,
    required this.ignoredTransactionCount,
    required this.parseErrors,
    required this.suggestions,
  });
}

class ImportAllocationSplit {
  const ImportAllocationSplit({
    required this.categoryId,
    required this.amountMinor,
  });

  final String categoryId;
  final int amountMinor;
}

class ImportService {
  ImportService({
    required this.database,
    this.adapter = const BuiltInStatementImportAdapter(),
    this.ruleEngine = const RuleEngine(),
    this.reconciler = const Reconciler(),
    Uuid? uuid,
  }) : uuid = uuid ?? const Uuid();

  final AppDatabase database;
  final StatementImportAdapter adapter;
  final RuleEngine ruleEngine;
  final Reconciler reconciler;
  final Uuid uuid;

  Future<ImportResult> importFixture({
    required File file,
    required BankRule rule,
    String? defaultCategoryId,
    int? openingBalanceMinor,
    int? endingBalanceMinor,
    ReconciliationLevel reconciliationLevel = ReconciliationLevel.full,
  }) async {
    final document = adapter.adapt(file);
    final execution = _execute(rule, document);
    final reconciliation = reconciler.reconcile(
      execution.rows,
      openingBalanceMinor: openingBalanceMinor,
      endingBalanceMinor: endingBalanceMinor,
      level: reconciliationLevel,
    );

    var importedCount = 0;
    var duplicateCount = 0;
    var skippedCreditCount = 0;
    final suggestions = <VendorSuggestion>[];

    for (var index = 0; index < execution.rows.length; index++) {
      final row = execution.rows[index];
      if (row.direction == TransactionDirection.credit) {
        skippedCreditCount++;
        continue;
      }

      final vendorName = ruleEngine.normalizeVendor(rule, row.vendorRaw);
      final vendor = await _findOrCreateVendor(vendorName);
      final referenceCategory = row.referenceRaw == null
          ? null
          : await _referenceDefaultCategory(vendor.id, row.referenceRaw!);
      final defaultCategory =
          referenceCategory ?? await _vendorDefaultCategory(vendor.id);
      final categoryId = defaultCategory ?? defaultCategoryId;
      suggestions.add(
        VendorSuggestion(vendorName: vendorName, categoryId: categoryId),
      );
      if (categoryId == null) {
        continue;
      }

      final category = await (database.select(
        database.categories,
      )..where((row) => row.id.equals(categoryId))).getSingleOrNull();
      if (category == null) {
        continue;
      }

      final sourceRef =
          row.sourceRef ??
          'import:${file.path}:${row.date.millisecondsSinceEpoch}:'
              '$vendorName:${row.amountMinor}:$index';
      final existing = await (database.select(
        database.transactions,
      )..where((row) => row.sourceRef.equals(sourceRef))).getSingleOrNull();
      if (existing != null) {
        duplicateCount++;
        continue;
      }

      await database
          .into(database.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: uuid.v4(),
              date: row.date.millisecondsSinceEpoch,
              vendorId: vendor.id,
              categoryId: categoryId,
              amountMinor: row.amountMinor.abs(),
              note: row.referenceRaw ?? row.vendorRaw,
              referenceRaw: Value(row.referenceRaw),
              sourceRef: Value(sourceRef),
              isManual: false,
              updatedAt: row.date.millisecondsSinceEpoch,
            ),
          );
      importedCount++;
    }

    return ImportResult(
      reconciliation: reconciliation,
      importedCount: importedCount,
      duplicateCount: duplicateCount,
      skippedCreditCount: skippedCreditCount,
      ignoredTransactionCount: 0,
      parseErrors: execution.errors,
      suggestions: suggestions,
    );
  }

  Future<ImportResult> importDocument({
    required StatementImportDocument document,
    required BankRule rule,
    String sourceName = 'document',
    String? defaultCategoryId,
    Map<String, String> vendorCategoryIds = const {},
    Map<int, String> transactionCategoryIds = const {},
    Set<int> ignoredTransactionIndexes = const {},
    Map<int, List<ImportAllocationSplit>> transactionSplits = const {},
    int? openingBalanceMinor,
    int? endingBalanceMinor,
    ReconciliationLevel reconciliationLevel = ReconciliationLevel.full,
  }) {
    return _importDocument(
      document: document,
      sourceName: sourceName,
      rule: rule,
      defaultCategoryId: defaultCategoryId,
      vendorCategoryIds: vendorCategoryIds,
      transactionCategoryIds: transactionCategoryIds,
      ignoredTransactionIndexes: ignoredTransactionIndexes,
      transactionSplits: transactionSplits,
      openingBalanceMinor: openingBalanceMinor,
      endingBalanceMinor: endingBalanceMinor,
      reconciliationLevel: reconciliationLevel,
    );
  }

  Future<ImportResult> importExecution({
    required RuleExecutionResult execution,
    required BankRule rule,
    String sourceName = 'document',
    String? defaultCategoryId,
    Map<String, String> vendorCategoryIds = const {},
    Map<int, String> transactionCategoryIds = const {},
    Set<int> ignoredTransactionIndexes = const {},
    Map<int, List<ImportAllocationSplit>> transactionSplits = const {},
    int? openingBalanceMinor,
    int? endingBalanceMinor,
    ReconciliationLevel reconciliationLevel = ReconciliationLevel.full,
  }) {
    return _importExecution(
      execution: execution,
      sourceName: sourceName,
      rule: rule,
      defaultCategoryId: defaultCategoryId,
      vendorCategoryIds: vendorCategoryIds,
      transactionCategoryIds: transactionCategoryIds,
      ignoredTransactionIndexes: ignoredTransactionIndexes,
      transactionSplits: transactionSplits,
      openingBalanceMinor: openingBalanceMinor,
      endingBalanceMinor: endingBalanceMinor,
      reconciliationLevel: reconciliationLevel,
    );
  }

  RuleExecutionResult _execute(
    BankRule rule,
    StatementImportDocument document,
  ) {
    if (document.positionedWords != null) {
      return ruleEngine.interpretPositionedWords(
        rule,
        document.positionedWords!,
      );
    }
    if (document.csv != null) {
      return ruleEngine.interpretCsv(rule, document.csv!);
    }
    if (document.ofx != null) {
      return ruleEngine.interpretOfx(rule, document.ofx!);
    }
    return const RuleExecutionResult(
      rows: [],
      errors: ['Unsupported statement'],
    );
  }

  Future<ImportResult> _importDocument({
    required StatementImportDocument document,
    required String sourceName,
    required BankRule rule,
    required String? defaultCategoryId,
    required Map<String, String> vendorCategoryIds,
    required Map<int, String> transactionCategoryIds,
    required Set<int> ignoredTransactionIndexes,
    required Map<int, List<ImportAllocationSplit>> transactionSplits,
    required int? openingBalanceMinor,
    required int? endingBalanceMinor,
    required ReconciliationLevel reconciliationLevel,
  }) async {
    return _importExecution(
      execution: _execute(rule, document),
      sourceName: sourceName,
      rule: rule,
      defaultCategoryId: defaultCategoryId,
      vendorCategoryIds: vendorCategoryIds,
      transactionCategoryIds: transactionCategoryIds,
      ignoredTransactionIndexes: ignoredTransactionIndexes,
      transactionSplits: transactionSplits,
      openingBalanceMinor: openingBalanceMinor,
      endingBalanceMinor: endingBalanceMinor,
      reconciliationLevel: reconciliationLevel,
    );
  }

  Future<ImportResult> _importExecution({
    required RuleExecutionResult execution,
    required String sourceName,
    required BankRule rule,
    required String? defaultCategoryId,
    required Map<String, String> vendorCategoryIds,
    required Map<int, String> transactionCategoryIds,
    required Set<int> ignoredTransactionIndexes,
    required Map<int, List<ImportAllocationSplit>> transactionSplits,
    required int? openingBalanceMinor,
    required int? endingBalanceMinor,
    required ReconciliationLevel reconciliationLevel,
  }) async {
    final reconciliation = reconciler.reconcile(
      execution.rows,
      openingBalanceMinor: openingBalanceMinor,
      endingBalanceMinor: endingBalanceMinor,
      level: reconciliationLevel,
    );

    var importedCount = 0;
    var duplicateCount = 0;
    var skippedCreditCount = 0;
    var ignoredTransactionCount = 0;
    final suggestions = <VendorSuggestion>[];
    final appliedDefaults = <String, String>{};

    final activeCategoryIds = (await database.select(database.categories).get())
        .where((category) => category.archivedAt == null)
        .map((category) => category.id)
        .toSet();
    final rowIndexes = execution.rows.asMap().keys.toSet();
    if (transactionCategoryIds.keys.any(
          (index) => !rowIndexes.contains(index),
        ) ||
        ignoredTransactionIndexes.any((index) => !rowIndexes.contains(index)) ||
        transactionSplits.keys.any((index) => !rowIndexes.contains(index))) {
      throw ArgumentError('An import allocation refers to an unknown row');
    }
    for (final categoryId in [
      ...vendorCategoryIds.values,
      ...transactionCategoryIds.values,
      ...transactionSplits.values.expand(
        (splits) => splits.map((split) => split.categoryId),
      ),
    ]) {
      if (!activeCategoryIds.contains(categoryId)) {
        throw StateError('Choose an active category for every transaction');
      }
    }
    for (final entry in transactionSplits.entries) {
      final row = execution.rows[entry.key];
      final splits = entry.value;
      if (row.direction != TransactionDirection.debit ||
          splits.length < 2 ||
          splits.any((split) => split.amountMinor <= 0) ||
          splits.fold<int>(0, (sum, split) => sum + split.amountMinor) !=
              row.amountMinor.abs()) {
        throw ArgumentError('Split amounts must add up to the transaction');
      }
    }

    await database.transaction(() async {
      for (var index = 0; index < execution.rows.length; index++) {
        final row = execution.rows[index];
        if (row.direction == TransactionDirection.credit) {
          skippedCreditCount++;
          continue;
        }
        if (ignoredTransactionIndexes.contains(index)) {
          ignoredTransactionCount++;
          continue;
        }
        final vendorName = ruleEngine.normalizeVendor(rule, row.vendorRaw);
        final vendor = await _findOrCreateVendor(vendorName);
        final defaultCategory = await _vendorDefaultCategory(vendor.id);
        final referenceCategory = row.referenceRaw == null
            ? null
            : await _referenceDefaultCategory(vendor.id, row.referenceRaw!);
        final assignedCategory = vendorCategoryIds[vendorName];
        final rowCategory = transactionCategoryIds[index];
        final categoryId =
            rowCategory ??
            assignedCategory ??
            referenceCategory ??
            defaultCategory ??
            defaultCategoryId;
        suggestions.add(
          VendorSuggestion(vendorName: vendorName, categoryId: categoryId),
        );
        if (categoryId == null) continue;

        if (assignedCategory != null &&
            appliedDefaults[vendor.id] != assignedCategory) {
          await _setVendorDefault(vendor.id, assignedCategory);
          appliedDefaults[vendor.id] = assignedCategory;
        }
        if (rowCategory != null &&
            row.referenceRaw != null &&
            rowCategory != referenceCategory) {
          await _setReferenceDefault(vendor.id, row.referenceRaw!, rowCategory);
        }

        final baseRef =
            row.sourceRef ??
            'import:$sourceName:${row.date.millisecondsSinceEpoch}:'
                '$vendorName:${row.amountMinor}:$index';
        final splitRefPrefix = '$baseRef:split:';
        final existingReferences = await database
            .customSelect(
              'SELECT id FROM transactions '
              'WHERE source_ref = ? OR substr(source_ref, 1, length(?)) = ?',
              variables: [
                Variable<String>(baseRef),
                Variable<String>(splitRefPrefix),
                Variable<String>(splitRefPrefix),
              ],
            )
            .get();
        if (existingReferences.isNotEmpty) {
          duplicateCount += existingReferences.length;
          continue;
        }

        final splits = transactionSplits[index];
        final allocations =
            splits ??
            [
              ImportAllocationSplit(
                categoryId: categoryId,
                amountMinor: row.amountMinor.abs(),
              ),
            ];
        for (
          var splitIndex = 0;
          splitIndex < allocations.length;
          splitIndex++
        ) {
          final allocation = allocations[splitIndex];
          final sourceRef = splits == null
              ? baseRef
              : '$baseRef:split:$splitIndex';
          await database
              .into(database.transactions)
              .insert(
                TransactionsCompanion.insert(
                  id: uuid.v4(),
                  note: row.referenceRaw ?? row.vendorRaw,
                  referenceRaw: Value(row.referenceRaw),
                  date: row.date.millisecondsSinceEpoch,
                  vendorId: vendor.id,
                  categoryId: allocation.categoryId,
                  amountMinor: allocation.amountMinor,
                  sourceRef: Value(sourceRef),
                  isManual: false,
                  updatedAt: row.date.millisecondsSinceEpoch,
                ),
              );
          importedCount++;
        }
      }
    });

    return ImportResult(
      reconciliation: reconciliation,
      importedCount: importedCount,
      duplicateCount: duplicateCount,
      skippedCreditCount: skippedCreditCount,
      ignoredTransactionCount: ignoredTransactionCount,
      parseErrors: execution.errors,
      suggestions: suggestions,
    );
  }

  Future<Vendor> _findOrCreateVendor(String name) async {
    final alias =
        await (database.select(database.vendorAliases)
              ..where((row) => row.aliasName.equals(name.trim().toLowerCase())))
            .getSingleOrNull();
    if (alias != null) {
      final vendor = await (database.select(
        database.vendors,
      )..where((row) => row.id.equals(alias.vendorId))).getSingleOrNull();
      if (vendor == null) {
        throw StateError('A saved vendor alias points to a missing vendor');
      }
      return vendor;
    }
    final vendors = await database.select(database.vendors).get();
    for (final vendor in vendors) {
      if (vendor.name.toLowerCase() == name.toLowerCase()) return vendor;
    }
    final id = uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    await database
        .into(database.vendors)
        .insert(VendorsCompanion.insert(id: id, name: name, updatedAt: now));
    return (await (database.select(
      database.vendors,
    )..where((row) => row.id.equals(id))).getSingle());
  }

  Future<String?> _vendorDefaultCategory(String vendorId) async {
    final defaultRow = await (database.select(
      database.vendorDefaults,
    )..where((row) => row.vendorId.equals(vendorId))).getSingleOrNull();
    return defaultRow?.categoryId;
  }

  Future<String?> _referenceDefaultCategory(
    String vendorId,
    String referenceRaw,
  ) async {
    final defaultRow =
        await (database.select(database.referenceDefaults)..where(
              (row) =>
                  row.vendorId.equals(vendorId) &
                  row.referenceRaw.equals(referenceRaw.trim()),
            ))
            .getSingleOrNull();
    return defaultRow?.categoryId;
  }

  Future<void> _setReferenceDefault(
    String vendorId,
    String referenceRaw,
    String categoryId,
  ) async {
    final key = referenceRaw.trim();
    if (key.isEmpty) return;
    final current =
        await (database.select(database.referenceDefaults)..where(
              (row) =>
                  row.vendorId.equals(vendorId) & row.referenceRaw.equals(key),
            ))
            .getSingleOrNull();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await database
        .into(database.referenceDefaults)
        .insertOnConflictUpdate(
          ReferenceDefaultsCompanion.insert(
            vendorId: vendorId,
            referenceRaw: key,
            categoryId: categoryId,
            useCount: current == null ? 1 : current.useCount + 1,
            lastUsed: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> _setVendorDefault(String vendorId, String categoryId) async {
    final current = await (database.select(
      database.vendorDefaults,
    )..where((row) => row.vendorId.equals(vendorId))).getSingleOrNull();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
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
}
