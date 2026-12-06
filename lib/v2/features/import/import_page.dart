import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/v2_format.dart';
import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';
import '../../services/import_service.dart';
import '../shared/v2_snapshot_view.dart';

class V2ImportPage extends StatefulWidget {
  const V2ImportPage({
    required this.store,
    this.embedded = false,
    this.onComplete,
    super.key,
  });

  final V2Store store;
  final bool embedded;
  final ValueChanged<int>? onComplete;

  @override
  State<V2ImportPage> createState() => _V2ImportPageState();
}

class _V2ImportPageState extends State<V2ImportPage> {
  final _passwordController = TextEditingController();
  final _vendorQueryController = TextEditingController();
  final _ruleEngine = const RuleEngine();
  final _adapter = const BuiltInStatementImportAdapter();
  int _step = 0;
  File? _file;
  String? _fileName;
  String? _error;
  bool _busy = false;
  bool _restoringDraft = true;
  String? _readProgressLabel;
  bool _draftSaving = false;
  String? _draftSaveError;
  Future<void> _draftSaveQueue = Future<void>.value();
  int _draftSaveRevision = 0;
  bool _passwordRequired = false;
  List<BankRule> _rules = const [];
  BankRule? _selectedRule;
  _ImportPreview? _preview;
  Map<String, String?> _vendorCategories = {};
  Map<int, String> _transactionCategories = {};
  Map<int, int> _transactionCategoryRevisions = {};
  Map<String, int> _vendorCategoryRevisions = {};
  Set<int> _ignoredTransactions = {};
  Map<int, List<ImportAllocationSplit>> _transactionSplits = {};
  bool _showNeedsReviewOnly = false;
  bool _showStatementInfo = false;
  Set<String> _expandedVendors = {};
  Set<String> _expandedReferenceVendors = {};
  List<Category> _categories = const [];
  Map<String, String> _suggestions = const {};
  ImportResult? _result;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreImportDraft());
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _vendorQueryController.dispose();
    super.dispose();
  }

  Future<void> _restoreImportDraft() async {
    try {
      final serialized = await widget.store.loadImportReviewDraft();
      if (serialized == null) return;
      final draft = _ImportReviewDraft.decode(serialized);
      if (!mounted) return;
      setState(() => _fileName = draft.fileName);
      await _loadRulesForFile();
      final rule = _rules
          .where((candidate) => candidate.institution == draft.institution)
          .firstOrNull;
      if (rule == null) {
        throw const FormatException(
          'The saved statement institution is no longer available.',
        );
      }
      final prepared = await _preparePreview(rule, draft.execution);
      if (!mounted) return;
      setState(() {
        _selectedRule = rule;
        _categories = prepared.categories;
        _suggestions = prepared.suggestions;
        _vendorCategories = draft.vendorCategories;
        _transactionCategories = draft.transactionCategories;
        _ignoredTransactions = draft.ignoredTransactions;
        _transactionSplits = draft.transactionSplits;
        _preview = prepared.preview;
        _expandedReferenceVendors = {};
        _step = 1;
        _draftSaving = false;
        _draftSaveError = null;
      });
    } on FormatException {
      if (mounted) {
        setState(
          () => _error =
              'Your saved review could not be restored. Choose the statement again.',
        );
      }
    } on Exception catch (error, stackTrace) {
      _reportImportError(
        error,
        stackTrace,
        'restore the saved statement review',
      );
      if (mounted) {
        setState(
          () => _error =
              'Your saved review could not be loaded. Try again or choose the statement again.',
        );
      }
    } finally {
      if (mounted) setState(() => _restoringDraft = false);
    }
  }

  Future<void> _chooseFile() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final selection = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'csv', 'ofx', 'qfx'],
      );
      if (selection.isEmpty) return;
      final selected = selection.single;
      if (selected.path == null) {
        setState(() => _error = "I couldn't open that file on this device.");
        return;
      }
      _draftSaveRevision++;
      await _draftSaveQueue;
      await widget.store.clearImportReviewDraft();
      setState(() {
        _file = File(selected.path!);
        _fileName = selected.name;
        _passwordRequired = false;
        _passwordController.clear();
        _draftSaveError = null;
        _preview = null;
        _selectedRule = null;
        _vendorCategories = {};
        _transactionCategories = {};
        _transactionCategoryRevisions = {};
        _vendorCategoryRevisions = {};
        _ignoredTransactions = {};
        _transactionSplits = {};
        _expandedVendors = {};
        _expandedReferenceVendors = {};
        _showNeedsReviewOnly = false;
        _showStatementInfo = false;
        _vendorQueryController.clear();
        _step = 0;
      });
      await _loadRulesForFile();
    } on PlatformException {
      setState(
        () => _error = 'The file picker could not be opened. Try again.',
      );
    } on FileSystemException {
      setState(
        () => _error = "I couldn't access that file. Choose another one.",
      );
    } on Exception catch (error, stackTrace) {
      _reportImportError(
        error,
        stackTrace,
        'replace the saved statement review',
      );
      setState(
        () => _error = 'The saved review could not be cleared. Try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadRulesForFile() async {
    final extension = _extension;
    final paths = switch (extension) {
      'csv' => ['assets/rules/csv_generic.json'],
      'ofx' || 'qfx' => ['assets/rules/ofx_generic.json'],
      _ => ['assets/rules/mpesa.json', 'assets/rules/equity.json'],
    };
    final rules = <BankRule>[];
    for (final path in paths) {
      rules.add(loadRuleJson(await rootBundle.loadString(path)));
    }
    if (!mounted) return;
    setState(() {
      _rules = rules;
      _selectedRule = rules.length == 1 ? rules.first : null;
    });
  }

  String get _extension => (_fileName ?? '').split('.').last.toLowerCase();

  Future<void> _readStatement() async {
    final file = _file;
    var rule = _selectedRule;
    if (file == null || _rules.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _readProgressLabel = 'Preparing to read statement…';
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      StatementImportDocument? document = await _adapter.adaptAsync(
        file,
        password: _passwordRequired ? _passwordController.text : null,
        onPdfProgress: (completedPages, totalPages) {
          if (!mounted) return;
          setState(() {
            _readProgressLabel = totalPages == 0
                ? 'Reading statement…'
                : completedPages == 0
                ? 'Reading $totalPages pages…'
                : 'Reading page $completedPages of $totalPages…';
          });
        },
      );
      if (rule == null && document.positionedWords != null) {
        final content = document.positionedWords!
            .map((word) => word.text)
            .join(' ')
            .toLowerCase();
        final matches = _rules.where((candidate) {
          final markers = candidate.detect['markers'];
          if (markers is! List) return false;
          final matched = markers
              .whereType<String>()
              .where((marker) => content.contains(marker.toLowerCase()))
              .length;
          return matched >= 2;
        }).toList();
        if (matches.length == 1) {
          rule = matches.single;
        } else {
          setState(() => _error = 'Choose the bank shown on your statement.');
          return;
        }
      }
      if (rule == null) {
        setState(() => _error = 'Choose the bank shown on your statement.');
        return;
      }
      final execution = _execute(rule, document);
      document = null;
      if (execution.rows.isEmpty) {
        setState(
          () => _error = execution.errors.isEmpty
              ? "I couldn't find any transactions in that statement."
              : "I couldn't read the transactions. Check the statement format or choose a different bank.",
        );
        return;
      }
      final prepared = await _preparePreview(rule, execution);
      if (!mounted) return;
      setState(() {
        _selectedRule = rule;
        _categories = prepared.categories;
        _suggestions = prepared.suggestions;
        _vendorCategories = prepared.vendorCategories;
        _transactionCategories = prepared.transactionCategories;
        _transactionCategoryRevisions = {};
        _vendorCategoryRevisions = {};
        _ignoredTransactions = {};
        _transactionSplits = {};
        _showNeedsReviewOnly = false;
        _showStatementInfo = false;
        _expandedVendors = {};
        _expandedReferenceVendors = {};
        _preview = prepared.preview;
        _step = 1;
      });
      _queueDraftSave();
    } on ArgumentError catch (error) {
      final message = error.message.toString();
      if (_extension == 'pdf' && message.contains('encrypted')) {
        setState(() {
          _passwordRequired = true;
          _error = _passwordController.text.isEmpty
              ? 'This PDF is locked. Enter its password to read it.'
              : 'That password did not open the PDF. Try again.';
        });
      } else {
        setState(() {
          _error =
              "I couldn't read this statement. Check it's from a supported bank, or try another format.";
        });
      }
    } on FileSystemException {
      setState(() => _error = "I couldn't access that file. Choose it again.");
    } on FormatException {
      setState(() {
        _error =
            "I couldn't read this statement. Check it's from a supported bank, or try another format.";
      });
    } on RuleValidationException {
      setState(() => _error = 'The statement reader could not be loaded.');
    } on Exception catch (error, stackTrace) {
      _reportImportError(error, stackTrace, 'read the statement');
      setState(
        () => _error =
            "I couldn't read this statement. Try another supported file or try again.",
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _readProgressLabel = null;
        });
      }
    }
  }

  Future<_PreparedImport> _preparePreview(
    BankRule rule,
    RuleExecutionResult execution,
  ) async {
    final level = execution.rows.every((row) => row.balanceMinor != null)
        ? ReconciliationLevel.full
        : ReconciliationLevel.none;
    final reconciliation = const Reconciler().reconcile(
      execution.rows,
      level: level,
    );
    final activeCategories = await widget.store.categories();
    final names = {
      for (final category in activeCategories) category.id: category.name,
    };
    final defaults = await widget.store.importVendorDefaultCategoryMap();
    final referenceDefaults = await widget.store.referenceDefaultCategoryMap();
    final activeIds = activeCategories.map((category) => category.id).toSet();
    final suggestions = <String, String>{};
    final transactionCategories = <int, String>{};
    final vendors = <String, List<_IndexedImportRow>>{};
    final indexedRows = <_IndexedImportRow>[];
    for (var index = 0; index < execution.rows.length; index++) {
      final row = execution.rows[index];
      if (row.direction != TransactionDirection.debit) continue;
      final name = _ruleEngine.normalizeVendor(rule, row.vendorRaw);
      final indexed = _IndexedImportRow(
        index: index,
        vendorName: name,
        row: row,
      );
      indexedRows.add(indexed);
      vendors.putIfAbsent(name, () => []).add(indexed);
      final vendorDefault = defaults[name.toLowerCase()];
      if (vendorDefault != null && activeIds.contains(vendorDefault)) {
        suggestions[name] = vendorDefault;
      }
      final reference = row.referenceRaw?.trim();
      if (reference != null && reference.isNotEmpty) {
        final referenceDefault =
            referenceDefaults[(name.toLowerCase(), reference)];
        if (referenceDefault != null && activeIds.contains(referenceDefault)) {
          transactionCategories[index] = referenceDefault;
        }
      }
    }
    final currencyCode = await widget.store.currencyCode();
    final assignments = <String, String?>{
      for (final vendor in vendors.keys) vendor: suggestions[vendor],
    };
    return _PreparedImport(
      categories: activeCategories,
      suggestions: suggestions,
      transactionCategories: transactionCategories,
      vendorCategories: assignments,
      preview: _ImportPreview(
        execution: execution,
        reconciliation: reconciliation,
        vendors: vendors,
        rows: indexedRows,
        categoryNames: names,
        currencyCode: currencyCode,
        debitCount: vendors.values.fold<int>(
          0,
          (sum, rows) => sum + rows.length,
        ),
        spendMinor: execution.rows
            .where((row) => row.direction == TransactionDirection.debit)
            .fold<int>(0, (sum, row) => sum + row.amountMinor.abs()),
        reconciliationLevel: level,
      ),
    );
  }

  void _queueDraftSave() {
    final preview = _preview;
    final rule = _selectedRule;
    final fileName = _fileName;
    if (preview == null || rule == null || fileName == null) return;
    final revision = ++_draftSaveRevision;
    final serialized = _ImportReviewDraft(
      institution: rule.institution,
      fileName: fileName,
      execution: preview.execution,
      vendorCategories: _vendorCategories,
      transactionCategories: _transactionCategories,
      ignoredTransactions: _ignoredTransactions,
      transactionSplits: _transactionSplits,
    ).encode();
    if (mounted) setState(() => _draftSaving = true);
    _draftSaveQueue = _draftSaveQueue.then((_) async {
      if (revision != _draftSaveRevision) return;
      try {
        await widget.store.saveImportReviewDraft(serialized);
        if (mounted && revision == _draftSaveRevision) {
          setState(() {
            _draftSaving = false;
            _draftSaveError = null;
          });
        }
      } on Exception catch (error, stackTrace) {
        _reportImportError(error, stackTrace, 'save the statement review');
        if (mounted && revision == _draftSaveRevision) {
          setState(() {
            _draftSaving = false;
            _draftSaveError =
                'Your review could not be saved on this device. Keep this page open until it is saved.';
          });
        }
      }
    });
  }

  void _reportImportError(
    Object error,
    StackTrace stackTrace,
    String operation,
  ) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'budget audit import',
        context: ErrorDescription('while trying to $operation'),
      ),
    );
  }

  RuleExecutionResult _execute(
    BankRule rule,
    StatementImportDocument document,
  ) {
    if (document.positionedWords != null) {
      return _ruleEngine.interpretPositionedWords(
        rule,
        document.positionedWords!,
      );
    }
    if (document.csv != null) {
      return _ruleEngine.interpretCsv(rule, document.csv!);
    }
    if (document.ofx != null) {
      return _ruleEngine.interpretOfx(rule, document.ofx!);
    }
    return const RuleExecutionResult(
      rows: [],
      errors: ['Unsupported statement'],
    );
  }

  Future<void> _saveTransactions() async {
    final rule = _selectedRule;
    final preview = _preview;
    if (rule == null || preview == null) return;
    if (preview.execution.errors.isNotEmpty) {
      setState(() => _error = 'Review the unreadable rows before saving.');
      return;
    }
    if (_unassignedTransactionCount(preview) > 0) {
      setState(() => _error = 'Choose a category for every transaction first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _draftSaveQueue;
      final result = await ImportService(database: widget.store.database)
          .importExecution(
            execution: preview.execution,
            rule: rule,
            sourceName: _fileName ?? 'statement',
            vendorCategoryIds: {
              for (final entry in _vendorCategories.entries)
                if (entry.value != null) entry.key: entry.value!,
            },
            transactionCategoryIds: {
              for (final entry in _transactionCategories.entries)
                if (!_ignoredTransactions.contains(entry.key))
                  entry.key: entry.value,
            },
            ignoredTransactionIndexes: _ignoredTransactions,
            transactionSplits: _transactionSplits,
            reconciliationLevel: preview.reconciliationLevel,
          );
      String? draftWarning;
      try {
        await widget.store.clearImportReviewDraft();
      } on Exception catch (error, stackTrace) {
        _reportImportError(
          error,
          stackTrace,
          'clear the imported statement review',
        );
        draftWarning =
            'Transactions were imported, but the saved review could not be cleared.';
      }
      if (!mounted) return;
      setState(() {
        _result = result;
        _step = 2;
        _error = draftWarning;
        _draftSaving = false;
        _draftSaveError = null;
      });
    } on StateError {
      setState(
        () =>
            _error = 'The selected category or vendor is no longer available.',
      );
    } on ArgumentError {
      setState(
        () => _error = 'Check the statement and categories, then try again.',
      );
    } on Exception catch (error, stackTrace) {
      _reportImportError(error, stackTrace, 'import the reviewed transactions');
      setState(
        () => _error =
            'The transactions could not be imported. Your saved review is still available; try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int _unassignedTransactionCount(_ImportPreview preview) {
    final activeCategoryIds = _categories
        .map((category) => category.id)
        .toSet();
    return preview.rows.where((item) {
      if (_ignoredTransactions.contains(item.index)) {
        return false;
      }
      final splits = _transactionSplits[item.index];
      if (splits != null) {
        return splits.any(
          (split) => !activeCategoryIds.contains(split.categoryId),
        );
      }
      final categoryId =
          _transactionCategories[item.index] ??
          _vendorCategories[item.vendorName];
      return categoryId == null || !activeCategoryIds.contains(categoryId);
    }).length;
  }

  Future<void> _changeVendorCategory(String vendor, String? categoryId) async {
    final preview = _preview;
    if (preview == null) return;
    final rows = preview.vendors[vendor] ?? const <_IndexedImportRow>[];
    final hasIndividualChanges = rows.any(
      (row) =>
          _transactionCategories.containsKey(row.index) ||
          _transactionSplits.containsKey(row.index),
    );
    if (categoryId != null && hasIndividualChanges) {
      final categoryName = _categories
          .where((category) => category.id == categoryId)
          .firstOrNull
          ?.name;
      final apply = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Apply this category to the whole vendor?'),
          content: Text(
            'This will replace individual categories and remove any splits '
            'for $vendor with ${categoryName ?? 'the selected category'}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Apply to all'),
            ),
          ],
        ),
      );
      if (apply != true || !mounted) {
        if (mounted) {
          setState(() {
            _vendorCategoryRevisions[vendor] =
                (_vendorCategoryRevisions[vendor] ?? 0) + 1;
          });
        }
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _vendorCategoryRevisions[vendor] =
          (_vendorCategoryRevisions[vendor] ?? 0) + 1;
      if (categoryId == null) {
        _vendorCategories.remove(vendor);
        return;
      }
      _vendorCategories[vendor] = categoryId;
      for (final row in rows) {
        _transactionCategories.remove(row.index);
        _transactionSplits.remove(row.index);
      }
    });
    _queueDraftSave();
  }

  void _changeReferenceCategory(
    List<_IndexedImportRow> rows,
    String? categoryId,
  ) {
    setState(() {
      for (final row in rows) {
        if (categoryId == null) {
          _transactionCategories.remove(row.index);
        } else {
          _transactionCategories[row.index] = categoryId;
        }
        _transactionSplits.remove(row.index);
        _transactionCategoryRevisions[row.index] =
            (_transactionCategoryRevisions[row.index] ?? 0) + 1;
      }
    });
    _queueDraftSave();
  }

  Future<void> _chooseTransactionCategory(
    _IndexedImportRow row,
    String? categoryId,
  ) async {
    final vendorRows =
        _preview?.vendors[row.vendorName] ?? const <_IndexedImportRow>[];
    if (categoryId == null || vendorRows.length <= 1) {
      if (!mounted) return;
      setState(() {
        if (categoryId == null) {
          _transactionCategories.remove(row.index);
        } else {
          _transactionCategories[row.index] = categoryId;
        }
        _transactionSplits.remove(row.index);
        _transactionCategoryRevisions[row.index] =
            (_transactionCategoryRevisions[row.index] ?? 0) + 1;
      });
      _queueDraftSave();
      return;
    }

    final categoryName = _categories
        .where((category) => category.id == categoryId)
        .firstOrNull
        ?.name;
    final hasIndividualChanges = vendorRows.any(
      (item) =>
          _transactionCategories.containsKey(item.index) ||
          _transactionSplits.containsKey(item.index),
    );
    final applyToVendor = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apply this category to other purchases?'),
        content: Text(
          'Use ${categoryName ?? 'this category'} just for this expense, or '
          'for all ${vendorRows.length} expenses from ${row.vendorName}?'
          '${hasIndividualChanges ? ' Applying it to all replaces individual categories and removes existing splits.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Just this expense'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apply to all'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() {
      if (applyToVendor == true) {
        _vendorCategories[row.vendorName] = categoryId;
        for (final item in vendorRows) {
          _transactionCategories.remove(item.index);
          _transactionSplits.remove(item.index);
          _transactionCategoryRevisions[item.index] =
              (_transactionCategoryRevisions[item.index] ?? 0) + 1;
        }
        _vendorCategoryRevisions[row.vendorName] =
            (_vendorCategoryRevisions[row.vendorName] ?? 0) + 1;
      } else if (applyToVendor == false) {
        _transactionCategories[row.index] = categoryId;
        _transactionSplits.remove(row.index);
        _transactionCategoryRevisions[row.index] =
            (_transactionCategoryRevisions[row.index] ?? 0) + 1;
      } else {
        _transactionCategoryRevisions[row.index] =
            (_transactionCategoryRevisions[row.index] ?? 0) + 1;
      }
    });
    _queueDraftSave();
  }

  Future<void> _splitTransaction(_IndexedImportRow item) async {
    final initialCategory =
        _transactionCategories[item.index] ??
        _vendorCategories[item.vendorName];
    final splits = await V2ResponsiveModal.show<List<ImportAllocationSplit>>(
      context,
      child: _SplitTransactionDialog(
        row: item.row,
        categories: _categories,
        initialCategoryId: initialCategory,
        currencyCode: _preview!.currencyCode,
      ),
    );
    if (splits == null || !mounted) return;
    setState(() {
      _transactionSplits[item.index] = splits;
      _transactionCategories[item.index] = splits.first.categoryId;
      _ignoredTransactions.remove(item.index);
    });
    _queueDraftSave();
  }

  void _setRule(String? institution) {
    if (institution == null) return;
    setState(() {
      _selectedRule = _rules
          .where((rule) => rule.institution == institution)
          .firstOrNull;
      _preview = null;
      _step = 0;
      _error = null;
    });
  }

  Future<void> _startAnotherImport() async {
    final revision = ++_draftSaveRevision;
    await _draftSaveQueue;
    try {
      await widget.store.clearImportReviewDraft();
    } on Exception catch (error, stackTrace) {
      _reportImportError(
        error,
        stackTrace,
        'clear the completed statement review',
      );
      if (mounted) {
        setState(
          () =>
              _error = 'The completed review could not be cleared. Try again.',
        );
      }
      return;
    }
    if (!mounted || revision != _draftSaveRevision) return;
    setState(() {
      _step = 0;
      _file = null;
      _fileName = null;
      _preview = null;
      _result = null;
      _selectedRule = null;
      _error = null;
      _vendorCategories = {};
      _transactionCategories = {};
      _transactionCategoryRevisions = {};
      _vendorCategoryRevisions = {};
      _ignoredTransactions = {};
      _transactionSplits = {};
      _expandedVendors = {};
      _expandedReferenceVendors = {};
      _showNeedsReviewOnly = false;
      _showStatementInfo = false;
      _vendorQueryController.clear();
      _draftSaving = false;
      _draftSaveError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final flow = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded) ...[
          _ImportProgress(step: _step),
          const SizedBox(height: 20),
        ],
        Expanded(
          child: switch (_step) {
            0 => _AddStatementStep(
              fileName: _fileName,
              rules: _rules,
              selectedRule: _selectedRule,
              passwordRequired: _passwordRequired,
              passwordController: _passwordController,
              embedded: widget.embedded,
              hasFile: _file != null,
              error: _error,
              busy: _busy || _restoringDraft,
              progressLabel: _readProgressLabel,
              onChooseFile: _chooseFile,
              onRuleChanged: _setRule,
              onRead: _readStatement,
            ),
            1 => _ReviewStatementStep(
              preview: _preview!,
              categories: _categories,
              vendorCategories: _vendorCategories,
              vendorCategoryRevisions: _vendorCategoryRevisions,
              transactionCategories: _transactionCategories,
              transactionCategoryRevisions: _transactionCategoryRevisions,
              ignoredTransactions: _ignoredTransactions,
              transactionSplits: _transactionSplits,
              suggestions: _suggestions,
              error: _error,
              busy: _busy,
              draftSaving: _draftSaving,
              draftSaveError: _draftSaveError,
              showNeedsReviewOnly: _showNeedsReviewOnly,
              showStatementInfo: _showStatementInfo,
              expandedVendors: _expandedVendors,
              expandedReferenceVendors: _expandedReferenceVendors,
              unassignedCount: _unassignedTransactionCount(_preview!),
              vendorQueryController: _vendorQueryController,
              onVendorQueryChanged: (_) => setState(() {}),
              onInfoChanged: (value) =>
                  setState(() => _showStatementInfo = value),
              onVendorCategoryChanged: (vendor, category) =>
                  unawaited(_changeVendorCategory(vendor, category)),
              onTransactionCategoryChanged: _chooseTransactionCategory,
              onReferenceCategoryChanged: _changeReferenceCategory,
              onVendorExpanded: (vendor, expanded) {
                setState(() {
                  if (expanded) {
                    _expandedVendors.add(vendor);
                  } else {
                    _expandedVendors.remove(vendor);
                  }
                });
              },
              onReferenceGroupsExpanded: (vendor, expanded) {
                setState(() {
                  if (expanded) {
                    _expandedReferenceVendors.add(vendor);
                  } else {
                    _expandedReferenceVendors.remove(vendor);
                  }
                });
              },
              onIgnoredChanged: (index, ignored) {
                setState(() {
                  if (ignored) {
                    _ignoredTransactions.add(index);
                    _transactionSplits.remove(index);
                  } else {
                    _ignoredTransactions.remove(index);
                  }
                });
                _queueDraftSave();
              },
              onSplitTransaction: _splitTransaction,
              onClearSplit: (index) {
                setState(() => _transactionSplits.remove(index));
                _queueDraftSave();
              },
              onShowNeedsReviewChanged: (value) {
                setState(() => _showNeedsReviewOnly = value);
              },
              onBack: () => setState(() => _step = 0),
              onSave: _saveTransactions,
            ),
            _ => _ImportDoneStep(
              result: _result!,
              warning: _error,
              onHome: () {
                if (widget.embedded) {
                  widget.onComplete?.call(_result!.importedCount);
                } else {
                  context.go('/home');
                }
              },
              onAnother: () => unawaited(_startAnotherImport()),
            ),
          },
        ),
      ],
    );
    if (widget.embedded) {
      return flow;
    }
    return V2PageFrame(title: 'Import', child: flow);
  }
}

class _ImportProgress extends StatelessWidget {
  const _ImportProgress({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final value = (step + 1) / 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 4,
            backgroundColor: palette.surfaceHigh,
            color: palette.brand,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _ProgressLabel(label: 'Add', active: step == 0),
            _ProgressLabel(label: 'Review & sort', active: step == 1),
            _ProgressLabel(label: 'Done', active: step == 2),
          ],
        ),
      ],
    );
  }
}

class _PreparedImport {
  const _PreparedImport({
    required this.categories,
    required this.suggestions,
    required this.transactionCategories,
    required this.vendorCategories,
    required this.preview,
  });

  final List<Category> categories;
  final Map<String, String> suggestions;
  final Map<int, String> transactionCategories;
  final Map<String, String?> vendorCategories;
  final _ImportPreview preview;
}

class _ImportReviewDraft {
  const _ImportReviewDraft({
    required this.institution,
    required this.fileName,
    required this.execution,
    required this.vendorCategories,
    required this.transactionCategories,
    required this.ignoredTransactions,
    required this.transactionSplits,
  });

  final String institution;
  final String fileName;
  final RuleExecutionResult execution;
  final Map<String, String?> vendorCategories;
  final Map<int, String> transactionCategories;
  final Set<int> ignoredTransactions;
  final Map<int, List<ImportAllocationSplit>> transactionSplits;

  String encode() {
    return jsonEncode({
      'version': 1,
      'institution': institution,
      'fileName': fileName,
      'rows': [
        for (final row in execution.rows)
          {
            'ref': row.ref,
            'referenceRaw': row.referenceRaw,
            'date': row.date.toUtc().millisecondsSinceEpoch,
            'vendorRaw': row.vendorRaw,
            'amountMinor': row.amountMinor,
            'direction': row.direction.name,
            'balanceMinor': row.balanceMinor,
          },
      ],
      'errors': execution.errors,
      'vendorCategories': vendorCategories,
      'transactionCategories': {
        for (final entry in transactionCategories.entries)
          entry.key.toString(): entry.value,
      },
      'ignoredTransactions': ignoredTransactions.toList(),
      'transactionSplits': {
        for (final entry in transactionSplits.entries)
          entry.key.toString(): [
            for (final split in entry.value)
              {
                'categoryId': split.categoryId,
                'amountMinor': split.amountMinor,
              },
          ],
      },
    });
  }

  factory _ImportReviewDraft.decode(String serialized) {
    final decoded = jsonDecode(serialized);
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      throw const FormatException('Unknown statement review format.');
    }
    final institution = decoded['institution'];
    final fileName = decoded['fileName'];
    final rowsValue = decoded['rows'];
    final errorsValue = decoded['errors'];
    if (institution is! String ||
        institution.isEmpty ||
        fileName is! String ||
        fileName.isEmpty ||
        rowsValue is! List ||
        errorsValue is! List ||
        errorsValue.any((error) => error is! String)) {
      throw const FormatException('Invalid statement review metadata.');
    }
    final rows = <ParsedRow>[];
    for (final value in rowsValue) {
      if (value is! Map<String, dynamic> ||
          value['vendorRaw'] is! String ||
          value['direction'] is! String) {
        throw const FormatException('Invalid transaction in saved review.');
      }
      final direction = TransactionDirection.values
          .where((item) => item.name == value['direction'])
          .firstOrNull;
      final ref = value['ref'];
      final referenceRaw = value['referenceRaw'];
      final balance = value['balanceMinor'];
      if (direction == null ||
          (ref != null && ref is! String) ||
          (referenceRaw != null && referenceRaw is! String) ||
          (balance != null && balance is! int)) {
        throw const FormatException('Invalid transaction in saved review.');
      }
      rows.add(
        ParsedRow(
          ref: ref as String?,
          referenceRaw: referenceRaw as String?,
          date: DateTime.fromMillisecondsSinceEpoch(
            _readInt(value['date'], 'date'),
            isUtc: true,
          ),
          vendorRaw: value['vendorRaw'] as String,
          amountMinor: _readInt(value['amountMinor'], 'amount'),
          direction: direction,
          balanceMinor: balance as int?,
        ),
      );
    }
    if (rows.isEmpty) {
      throw const FormatException('The saved review has no transactions.');
    }
    final vendorCategories = <String, String?>{};
    final vendorCategoriesValue = decoded['vendorCategories'];
    if (vendorCategoriesValue is! Map<String, dynamic>) {
      throw const FormatException('Invalid saved vendor categories.');
    }
    for (final entry in vendorCategoriesValue.entries) {
      if (entry.value != null && entry.value is! String) {
        throw const FormatException('Invalid saved vendor category.');
      }
      vendorCategories[entry.key] = entry.value as String?;
    }
    final transactionCategories = _readIndexMap(
      decoded['transactionCategories'],
    );
    final ignoredTransactions = _readIndexSet(decoded['ignoredTransactions']);
    final transactionSplits = _readSplits(decoded['transactionSplits']);
    if (transactionCategories.keys.any((index) => index >= rows.length) ||
        ignoredTransactions.any((index) => index >= rows.length) ||
        transactionSplits.keys.any((index) => index >= rows.length)) {
      throw const FormatException('Invalid transaction index in saved review.');
    }
    return _ImportReviewDraft(
      institution: institution,
      fileName: fileName,
      execution: RuleExecutionResult(
        rows: rows,
        errors: List<String>.from(errorsValue),
      ),
      vendorCategories: vendorCategories,
      transactionCategories: transactionCategories,
      ignoredTransactions: ignoredTransactions,
      transactionSplits: transactionSplits,
    );
  }

  static int _readInt(Object? value, String field) {
    if (value is! int) {
      throw FormatException('Invalid $field in saved review.');
    }
    return value;
  }

  static Map<int, String> _readIndexMap(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid saved transaction categories.');
    }
    final result = <int, String>{};
    for (final entry in value.entries) {
      final index = int.tryParse(entry.key);
      if (index == null || index < 0 || entry.value is! String) {
        throw const FormatException('Invalid saved transaction category.');
      }
      result[index] = entry.value as String;
    }
    return result;
  }

  static Set<int> _readIndexSet(Object? value) {
    if (value is! List || value.any((item) => item is! int || item < 0)) {
      throw const FormatException('Invalid saved ignored transactions.');
    }
    return value.cast<int>().toSet();
  }

  static Map<int, List<ImportAllocationSplit>> _readSplits(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid saved transaction splits.');
    }
    final result = <int, List<ImportAllocationSplit>>{};
    for (final entry in value.entries) {
      final index = int.tryParse(entry.key);
      final values = entry.value;
      if (index == null || index < 0 || values is! List || values.isEmpty) {
        throw const FormatException('Invalid saved transaction split.');
      }
      final splits = <ImportAllocationSplit>[];
      for (final item in values) {
        if (item is! Map<String, dynamic> ||
            item['categoryId'] is! String ||
            item['categoryId'] == '' ||
            item['amountMinor'] is! int ||
            (item['amountMinor'] as int) <= 0) {
          throw const FormatException('Invalid saved split amount.');
        }
        splits.add(
          ImportAllocationSplit(
            categoryId: item['categoryId'] as String,
            amountMinor: item['amountMinor'] as int,
          ),
        );
      }
      result[index] = splits;
    }
    return result;
  }
}

class _ProgressLabel extends StatelessWidget {
  const _ProgressLabel({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: active ? palette.brand : palette.textMuted,
        fontWeight: active ? FontWeight.w700 : FontWeight.w400,
      ),
    );
  }
}

class _AddStatementStep extends StatelessWidget {
  const _AddStatementStep({
    required this.fileName,
    required this.rules,
    required this.selectedRule,
    required this.passwordRequired,
    required this.passwordController,
    required this.embedded,
    required this.hasFile,
    required this.error,
    required this.busy,
    required this.progressLabel,
    required this.onChooseFile,
    required this.onRuleChanged,
    required this.onRead,
  });

  final String? fileName;
  final List<BankRule> rules;
  final BankRule? selectedRule;
  final bool passwordRequired;
  final TextEditingController passwordController;
  final bool embedded;
  final bool hasFile;
  final String? error;
  final bool busy;
  final String? progressLabel;
  final VoidCallback onChooseFile;
  final ValueChanged<String?> onRuleChanged;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!embedded) ...[
                      Text(
                        'Add a statement',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                    ],
                    V2SectionCard(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              color: palette.surfaceLow,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Icon(
                              Icons.upload_file_outlined,
                              size: 44,
                              color: palette.brand,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            fileName == null
                                ? 'Choose a statement file'
                                : fileName!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'PDF, CSV and OFX files are supported. File type is detected '
                            'automatically, and we identify M-PESA or Bank statements '
                            'from their contents.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.textMuted),
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () async {
                                final opened = await launchUrl(
                                  Uri.parse(
                                    'https://victorcodebase-remote.vercel.app/docs/budget-audit#',
                                  ),
                                  mode: LaunchMode.externalApplication,
                                );
                                if (!opened && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'The statement guide could not be opened.',
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.help_outline),
                              label: const Text(
                                "Where do I get my transaction's statement?",
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            onPressed: busy ? null : onChooseFile,
                            icon: const Icon(Icons.folder_open_outlined),
                            label: Text(
                              fileName == null
                                  ? 'Choose a statement'
                                  : 'Change file',
                            ),
                          ),
                          if (fileName != null && selectedRule != null) ...[
                            const SizedBox(height: 18),
                            V2StatusChip(
                              label: 'Marked as ${selectedRule!.institution}',
                              color: palette.onTrack,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (fileName != null && rules.length > 1) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedRule?.institution,
                        decoration: const InputDecoration(
                          labelText: 'Choose document institution',
                        ),
                        items: [
                          for (final rule in rules)
                            DropdownMenuItem(
                              value: rule.institution,
                              child: Text(rule.institution),
                            ),
                        ],
                        onChanged: busy ? null : onRuleChanged,
                      ),
                    ],
                    if (fileName != null && !hasFile) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Your saved review is available. The original file is not '
                        'needed unless you choose to start over.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                    if (passwordRequired) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: passwordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'This PDF is locked. Enter its password',
                        ),
                        onSubmitted: (_) {
                          if (!busy) onRead();
                        },
                      ),
                    ],
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        error!,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: palette.over),
                      ),
                    ],
                    Text(
                      'Your statement is read on this device.',
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (busy && progressLabel != null) ...[
                  Text(
                    progressLabel!,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                  ),
                  const SizedBox(height: 8),
                ],
                FilledButton(
                  onPressed:
                      busy || !hasFile || fileName == null || rules.isEmpty
                      ? null
                      : onRead,
                  child: busy
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text('Reading…'),
                          ],
                        )
                      : const Text('Read statement'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ImportPreview {
  const _ImportPreview({
    required this.execution,
    required this.reconciliation,
    required this.vendors,
    required this.rows,
    required this.categoryNames,
    required this.currencyCode,
    required this.debitCount,
    required this.spendMinor,
    required this.reconciliationLevel,
  });

  final RuleExecutionResult execution;
  final ReconciliationResult reconciliation;
  final Map<String, List<_IndexedImportRow>> vendors;
  final List<_IndexedImportRow> rows;
  final Map<String, String> categoryNames;
  final String currencyCode;
  final int debitCount;
  final int spendMinor;
  final ReconciliationLevel reconciliationLevel;
}

class _IndexedImportRow {
  const _IndexedImportRow({
    required this.index,
    required this.vendorName,
    required this.row,
  });

  final int index;
  final String vendorName;
  final ParsedRow row;
}

class _ReviewStatementStep extends StatelessWidget {
  const _ReviewStatementStep({
    required this.preview,
    required this.categories,
    required this.vendorCategories,
    required this.vendorCategoryRevisions,
    required this.transactionCategories,
    required this.transactionCategoryRevisions,
    required this.ignoredTransactions,
    required this.transactionSplits,
    required this.suggestions,
    required this.error,
    required this.busy,
    required this.draftSaving,
    required this.draftSaveError,
    required this.showNeedsReviewOnly,
    required this.showStatementInfo,
    required this.expandedVendors,
    required this.expandedReferenceVendors,
    required this.unassignedCount,
    required this.vendorQueryController,
    required this.onVendorQueryChanged,
    required this.onInfoChanged,
    required this.onVendorCategoryChanged,
    required this.onTransactionCategoryChanged,
    required this.onReferenceCategoryChanged,
    required this.onVendorExpanded,
    required this.onReferenceGroupsExpanded,
    required this.onIgnoredChanged,
    required this.onSplitTransaction,
    required this.onClearSplit,
    required this.onShowNeedsReviewChanged,
    required this.onBack,
    required this.onSave,
  });

  final _ImportPreview preview;
  final List<Category> categories;
  final Map<String, String?> vendorCategories;
  final Map<String, int> vendorCategoryRevisions;
  final Map<int, String> transactionCategories;
  final Map<int, int> transactionCategoryRevisions;
  final Set<int> ignoredTransactions;
  final Map<int, List<ImportAllocationSplit>> transactionSplits;
  final Map<String, String> suggestions;
  final String? error;
  final bool busy;
  final bool draftSaving;
  final String? draftSaveError;
  final bool showNeedsReviewOnly;
  final bool showStatementInfo;
  final Set<String> expandedVendors;
  final Set<String> expandedReferenceVendors;
  final int unassignedCount;
  final TextEditingController vendorQueryController;
  final ValueChanged<String> onVendorQueryChanged;
  final ValueChanged<bool> onInfoChanged;
  final void Function(String vendor, String? categoryId)
  onVendorCategoryChanged;
  final Future<void> Function(_IndexedImportRow row, String? categoryId)
  onTransactionCategoryChanged;
  final void Function(List<_IndexedImportRow> rows, String? categoryId)
  onReferenceCategoryChanged;
  final void Function(String vendor, bool expanded) onVendorExpanded;
  final void Function(String vendor, bool expanded) onReferenceGroupsExpanded;
  final void Function(int index, bool ignored) onIgnoredChanged;
  final Future<void> Function(_IndexedImportRow row) onSplitTransaction;
  final void Function(int index) onClearSplit;
  final ValueChanged<bool> onShowNeedsReviewChanged;
  final VoidCallback onBack;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final allSorted = unassignedCount == 0 && preview.execution.errors.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: AbsorbPointer(
            absorbing: busy,
            child: _VendorReviewList(
              preview: preview,
              categories: categories,
              vendorCategories: vendorCategories,
              vendorCategoryRevisions: vendorCategoryRevisions,
              transactionCategories: transactionCategories,
              transactionCategoryRevisions: transactionCategoryRevisions,
              ignoredTransactions: ignoredTransactions,
              transactionSplits: transactionSplits,
              suggestions: suggestions,
              showNeedsReviewOnly: showNeedsReviewOnly,
              showStatementInfo: showStatementInfo,
              expandedVendors: expandedVendors,
              expandedReferenceVendors: expandedReferenceVendors,
              unassignedCount: unassignedCount,
              query: vendorQueryController.text,
              vendorQueryController: vendorQueryController,
              onVendorQueryChanged: onVendorQueryChanged,
              onInfoChanged: onInfoChanged,
              onVendorCategoryChanged: onVendorCategoryChanged,
              onTransactionCategoryChanged: onTransactionCategoryChanged,
              onReferenceCategoryChanged: (rows, categoryId) =>
                  onReferenceCategoryChanged(rows, categoryId),
              onVendorExpanded: onVendorExpanded,
              onReferenceGroupsExpanded: onReferenceGroupsExpanded,
              onIgnoredChanged: onIgnoredChanged,
              onSplitTransaction: onSplitTransaction,
              onClearSplit: onClearSplit,
              onShowNeedsReviewChanged: onShowNeedsReviewChanged,
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: TextStyle(color: V2Palette.of(context).over)),
        ],
        const SizedBox(height: 8),
        if (draftSaveError != null)
          Text(
            draftSaveError!,
            style: TextStyle(color: V2Palette.of(context).over),
          )
        else
          Row(
            children: [
              if (draftSaving) ...[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
              ] else ...[
                Icon(
                  Icons.check_circle_outline,
                  size: 16,
                  color: V2Palette.of(context).onTrack,
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  draftSaving
                      ? 'Saving your review on this device…'
                      : 'Review saved on this device',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: V2Palette.of(context).textMuted,
                  ),
                ),
              ),
            ],
          ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final backButton = TextButton.icon(
              onPressed: busy ? null : onBack,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back'),
            );
            final importButton = FilledButton(
              onPressed: busy || !allSorted ? null : onSave,
              child: Text(
                busy ? 'Saving…' : 'Import ${preview.debitCount} expenses',
              ),
            );
            if (constraints.maxWidth < 420) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(alignment: Alignment.centerLeft, child: backButton),
                  importButton,
                ],
              );
            }
            return Row(children: [backButton, const Spacer(), importButton]);
          },
        ),
      ],
    );
  }
}

class _VendorReviewList extends StatelessWidget {
  const _VendorReviewList({
    required this.preview,
    required this.categories,
    required this.vendorCategories,
    required this.vendorCategoryRevisions,
    required this.transactionCategories,
    required this.transactionCategoryRevisions,
    required this.ignoredTransactions,
    required this.transactionSplits,
    required this.suggestions,
    required this.showNeedsReviewOnly,
    required this.showStatementInfo,
    required this.expandedVendors,
    required this.expandedReferenceVendors,
    required this.unassignedCount,
    required this.query,
    required this.vendorQueryController,
    required this.onVendorQueryChanged,
    required this.onInfoChanged,
    required this.onVendorCategoryChanged,
    required this.onTransactionCategoryChanged,
    required this.onReferenceCategoryChanged,
    required this.onVendorExpanded,
    required this.onReferenceGroupsExpanded,
    required this.onIgnoredChanged,
    required this.onSplitTransaction,
    required this.onClearSplit,
    required this.onShowNeedsReviewChanged,
  });

  final _ImportPreview preview;
  final List<Category> categories;
  final Map<String, String?> vendorCategories;
  final Map<String, int> vendorCategoryRevisions;
  final Map<int, String> transactionCategories;
  final Map<int, int> transactionCategoryRevisions;
  final Set<int> ignoredTransactions;
  final Map<int, List<ImportAllocationSplit>> transactionSplits;
  final Map<String, String> suggestions;
  final bool showNeedsReviewOnly;
  final bool showStatementInfo;
  final Set<String> expandedVendors;
  final Set<String> expandedReferenceVendors;
  final int unassignedCount;
  final String query;
  final TextEditingController vendorQueryController;
  final ValueChanged<String> onVendorQueryChanged;
  final ValueChanged<bool> onInfoChanged;
  final void Function(String vendor, String? categoryId)
  onVendorCategoryChanged;
  final Future<void> Function(_IndexedImportRow row, String? categoryId)
  onTransactionCategoryChanged;
  final void Function(List<_IndexedImportRow> rows, String? categoryId)
  onReferenceCategoryChanged;
  final void Function(String vendor, bool expanded) onVendorExpanded;
  final void Function(String vendor, bool expanded) onReferenceGroupsExpanded;
  final void Function(int index, bool ignored) onIgnoredChanged;
  final Future<void> Function(_IndexedImportRow row) onSplitTransaction;
  final void Function(int index) onClearSplit;
  final ValueChanged<bool> onShowNeedsReviewChanged;

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = query.trim().toLowerCase();
    final entries = preview.vendors.entries.where((entry) {
      final vendorMatches = entry.key.toLowerCase().contains(normalizedQuery);
      final matchingRows = entry.value.where((item) {
        return normalizedQuery.isEmpty ||
            vendorMatches ||
            item.row.vendorRaw.toLowerCase().contains(normalizedQuery);
      }).toList();
      if (matchingRows.isEmpty) {
        return false;
      }
      if (!showNeedsReviewOnly) return true;
      return matchingRows.any((item) {
        return !ignoredTransactions.contains(item.index) &&
            !transactionSplits.containsKey(item.index) &&
            transactionCategories[item.index] == null &&
            vendorCategories[entry.key] == null;
      });
    }).toList();
    final incomingCount = preview.execution.rows
        .where((row) => row.direction == TransactionDirection.credit)
        .length;
    final completed = preview.rows.length - unassignedCount;
    final reconciliationText = switch (preview.reconciliationLevel) {
      ReconciliationLevel.none => 'Balance check unavailable',
      _ when preview.reconciliation.passed => 'Balances line up',
      _ => 'Balance mismatch found',
    };
    final palette = V2Palette.of(context);
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Review and sort',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: showStatementInfo
                          ? 'Hide statement details'
                          : 'Statement details',
                      onPressed: () => onInfoChanged(!showStatementInfo),
                      icon: Icon(
                        showStatementInfo ? Icons.close : Icons.info_outline,
                      ),
                    ),
                  ],
                ),
                V2SectionCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          V2StatusChip(
                            label: '${preview.rows.length} expenses',
                            color: palette.onTrack,
                          ),
                          V2StatusChip(
                            label: reconciliationText,
                            color:
                                preview.reconciliationLevel ==
                                    ReconciliationLevel.none
                                ? palette.close
                                : preview.reconciliation.passed
                                ? palette.onTrack
                                : palette.over,
                          ),
                          Text(
                            '${formatV2Money(preview.spendMinor, preview.currencyCode)} to sort',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$completed of ${preview.rows.length} reviewed',
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ),
                          Text(
                            '$unassignedCount left',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: unassignedCount == 0
                                      ? palette.onTrack
                                      : palette.over,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: preview.rows.isEmpty
                              ? 1
                              : completed / preview.rows.length,
                          minHeight: 8,
                          backgroundColor: palette.surfaceHigh,
                          color: unassignedCount == 0
                              ? palette.onTrack
                              : palette.brand,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  alignment: Alignment.topCenter,
                  child: showStatementInfo
                      ? Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: V2SectionCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  preview.reconciliationLevel ==
                                          ReconciliationLevel.none
                                      ? 'This statement has no usable running balances, so we could not verify the extracted transactions.'
                                      : preview.reconciliation.passed
                                      ? 'The extracted transactions match the statement balances.'
                                      : 'The statement balance does not match the extracted transactions. A payment may be missing or misread; review the rows before importing.',
                                ),
                                if (incomingCount > 0) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    '$incomingCount incoming payments are excluded from spending totals; this budget tracks money going out.',
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                if (preview.execution.errors.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${preview.execution.errors.length} rows could not be read. Fix the file or choose another statement before saving.',
                      style: TextStyle(color: palette.over),
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: vendorQueryController,
                  decoration: const InputDecoration(
                    labelText: 'Search vendors or transactions',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: onVendorQueryChanged,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tooltip(
                      message: showNeedsReviewOnly
                          ? 'Show all transactions'
                          : 'Show only transactions that still need a category',
                      child: FilterChip(
                        label: Text(
                          showNeedsReviewOnly
                              ? 'Show all'
                              : 'Categorise ($unassignedCount)',
                        ),
                        selected: showNeedsReviewOnly,
                        onSelected: onShowNeedsReviewChanged,
                      ),
                    ),
                    Text(
                      'Choose by vendor, or open one for exceptions, splits and ignores.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (entries.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: V2EmptyState(
                title: showNeedsReviewOnly
                    ? 'Nothing left to sort'
                    : 'No expenses',
                message: showNeedsReviewOnly
                    ? 'Every expense has a category or has been ignored.'
                    : 'No spending transactions were found in this statement.',
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final entry = entries[index];
                final vendorMatches = entry.key.toLowerCase().contains(
                  normalizedQuery,
                );
                final matchingRows = entry.value.where((item) {
                  return normalizedQuery.isEmpty ||
                      vendorMatches ||
                      item.row.vendorRaw.toLowerCase().contains(
                        normalizedQuery,
                      );
                }).toList();
                final vendorTotal = entry.value.fold<int>(
                  0,
                  (sum, item) => sum + item.row.amountMinor.abs(),
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _VendorAssignment(
                    key: ValueKey('vendor-${entry.key}'),
                    name: entry.key,
                    rows: matchingRows,
                    referenceRows: entry.value,
                    vendorRowCount: entry.value.length,
                    vendorTotalMinor: vendorTotal,
                    categoryId: vendorCategories[entry.key],
                    categoryRevision: vendorCategoryRevisions[entry.key] ?? 0,
                    suggestedCategoryId: suggestions[entry.key],
                    categories: categories,
                    transactionCategories: transactionCategories,
                    transactionCategoryRevisions: transactionCategoryRevisions,
                    ignoredTransactions: ignoredTransactions,
                    transactionSplits: transactionSplits,
                    expanded: expandedVendors.contains(entry.key),
                    referencesExpanded: expandedReferenceVendors.contains(
                      entry.key,
                    ),
                    currencyCode: preview.currencyCode,
                    onChanged: (value) =>
                        onVendorCategoryChanged(entry.key, value),
                    onExpanded: (value) => onVendorExpanded(entry.key, value),
                    onReferenceGroupsExpanded: (value) =>
                        onReferenceGroupsExpanded(entry.key, value),
                    onTransactionCategoryChanged: onTransactionCategoryChanged,
                    onReferenceCategoryChanged: onReferenceCategoryChanged,
                    onIgnoredChanged: onIgnoredChanged,
                    onSplitTransaction: onSplitTransaction,
                    onClearSplit: onClearSplit,
                  ),
                );
              }, childCount: entries.length),
            ),
          ),
      ],
    );
  }
}

class _TransactionReviewList extends StatelessWidget {
  const _TransactionReviewList({
    required this.rows,
    required this.categories,
    required this.vendorCategories,
    required this.transactionCategories,
    required this.transactionCategoryRevisions,
    required this.ignoredTransactions,
    required this.transactionSplits,
    required this.currencyCode,
    required this.onCategoryChanged,
    required this.onIgnoredChanged,
    required this.onSplitTransaction,
    required this.onClearSplit,
  });

  final List<_IndexedImportRow> rows;
  final List<Category> categories;
  final Map<String, String?> vendorCategories;
  final Map<int, String> transactionCategories;
  final Map<int, int> transactionCategoryRevisions;
  final Set<int> ignoredTransactions;
  final Map<int, List<ImportAllocationSplit>> transactionSplits;
  final String currencyCode;
  final Future<void> Function(_IndexedImportRow row, String? categoryId)
  onCategoryChanged;
  final void Function(int index, bool ignored) onIgnoredChanged;
  final Future<void> Function(_IndexedImportRow row) onSplitTransaction;
  final void Function(int index) onClearSplit;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final item in rows)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _TransactionAssignment(
              key: ValueKey('transaction-${item.index}'),
              item: item,
              categories: categories,
              categoryId:
                  transactionCategories[item.index] ??
                  vendorCategories[item.vendorName],
              categoryRevision: transactionCategoryRevisions[item.index] ?? 0,
              ignored: ignoredTransactions.contains(item.index),
              splits: transactionSplits[item.index],
              currencyCode: currencyCode,
              onCategoryChanged: (value) => onCategoryChanged(item, value),
              onIgnoredChanged: (value) => onIgnoredChanged(item.index, value),
              onSplit: () => onSplitTransaction(item),
              onClearSplit: () => onClearSplit(item.index),
            ),
          ),
      ],
    );
  }
}

class _TransactionAssignment extends StatelessWidget {
  const _TransactionAssignment({
    super.key,
    required this.item,
    required this.categories,
    required this.categoryId,
    required this.categoryRevision,
    required this.ignored,
    required this.splits,
    required this.currencyCode,
    required this.onCategoryChanged,
    required this.onIgnoredChanged,
    required this.onSplit,
    required this.onClearSplit,
  });

  final _IndexedImportRow item;
  final List<Category> categories;
  final String? categoryId;
  final int categoryRevision;
  final bool ignored;
  final List<ImportAllocationSplit>? splits;
  final String currencyCode;
  final Future<void> Function(String?) onCategoryChanged;
  final ValueChanged<bool> onIgnoredChanged;
  final VoidCallback onSplit;
  final VoidCallback onClearSplit;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final row = item.row;
    return V2SectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.vendorName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${row.date.toLocal().year}-'
                      '${row.date.toLocal().month.toString().padLeft(2, '0')}-'
                      '${row.date.toLocal().day.toString().padLeft(2, '0')}'
                      '${row.vendorRaw == item.vendorName ? '' : ' · ${row.vendorRaw}'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                formatV2Money(row.amountMinor.abs(), currencyCode),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: ValueKey(
              'transaction-category-${item.index}-$categoryId-$categoryRevision',
            ),
            initialValue: categoryId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Choose a category'),
              ),
              if (categoryId != null &&
                  categories.every((category) => category.id != categoryId))
                DropdownMenuItem<String?>(
                  value: categoryId,
                  enabled: false,
                  child: const Text('Unavailable category — choose another'),
                ),
              for (final category in categories)
                DropdownMenuItem<String?>(
                  value: category.id,
                  child: Text(category.name),
                ),
            ],
            onChanged: ignored
                ? null
                : (value) => unawaited(onCategoryChanged(value)),
          ),
          if (splits != null) ...[
            const SizedBox(height: 8),
            V2StatusChip(
              label: 'Split into ${splits!.length} categories',
              color: palette.skyInk,
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: ignored ? null : onSplit,
                icon: const Icon(Icons.call_split, size: 18),
                label: Text(splits == null ? 'Split expense' : 'Edit split'),
              ),
              if (splits != null)
                TextButton(
                  onPressed: ignored ? null : onClearSplit,
                  child: const Text('Remove split'),
                ),
            ],
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Ignore this expense'),
            subtitle: const Text(
              'Keep it out of your budget totals and transaction list.',
            ),
            value: ignored,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (value) => onIgnoredChanged(value == true),
          ),
        ],
      ),
    );
  }
}

class _VendorAssignment extends StatelessWidget {
  const _VendorAssignment({
    super.key,
    required this.name,
    required this.rows,
    required this.referenceRows,
    required this.vendorRowCount,
    required this.vendorTotalMinor,
    required this.categoryId,
    required this.categoryRevision,
    required this.suggestedCategoryId,
    required this.categories,
    required this.transactionCategories,
    required this.transactionCategoryRevisions,
    required this.ignoredTransactions,
    required this.transactionSplits,
    required this.expanded,
    required this.referencesExpanded,
    required this.currencyCode,
    required this.onChanged,
    required this.onExpanded,
    required this.onReferenceGroupsExpanded,
    required this.onReferenceCategoryChanged,
    required this.onTransactionCategoryChanged,
    required this.onIgnoredChanged,
    required this.onSplitTransaction,
    required this.onClearSplit,
  });

  final String name;
  final List<_IndexedImportRow> rows;
  final List<_IndexedImportRow> referenceRows;
  final int vendorRowCount;
  final int vendorTotalMinor;
  final String? categoryId;
  final int categoryRevision;
  final String? suggestedCategoryId;
  final List<Category> categories;
  final Map<int, String> transactionCategories;
  final Map<int, int> transactionCategoryRevisions;
  final Set<int> ignoredTransactions;
  final Map<int, List<ImportAllocationSplit>> transactionSplits;
  final bool expanded;
  final bool referencesExpanded;
  final String currencyCode;
  final ValueChanged<String?> onChanged;
  final ValueChanged<bool> onExpanded;
  final ValueChanged<bool> onReferenceGroupsExpanded;
  final void Function(List<_IndexedImportRow> rows, String? categoryId)
  onReferenceCategoryChanged;
  final Future<void> Function(_IndexedImportRow row, String? categoryId)
  onTransactionCategoryChanged;
  final void Function(int index, bool ignored) onIgnoredChanged;
  final Future<void> Function(_IndexedImportRow row) onSplitTransaction;
  final void Function(int index) onClearSplit;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final referenceGroups = <String, List<_IndexedImportRow>>{};
    for (final item in referenceRows) {
      final reference = item.row.referenceRaw?.trim();
      if (reference == null || reference.isEmpty) continue;
      referenceGroups.putIfAbsent(reference, () => []).add(item);
    }
    final sortedReferenceGroups = referenceGroups.entries.toList()
      ..sort((left, right) => left.key.compareTo(right.key));
    final rowSummary = rows.length == vendorRowCount
        ? '$vendorRowCount expenses'
        : '${rows.length} of $vendorRowCount matching expenses';
    return V2SectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$rowSummary · ${formatV2Money(vendorTotalMinor, currencyCode)}',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => onExpanded(!expanded),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(expanded ? 'Close' : 'See all'),
                    const SizedBox(width: 4),
                    Icon(expanded ? Icons.expand_less : Icons.chevron_right),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (suggestedCategoryId != null &&
              previewCategoryName(suggestedCategoryId) != null) ...[
            V2StatusChip(
              label: 'Suggested: ${previewCategoryName(suggestedCategoryId)}',
              color: palette.onTrack,
            ),
            const SizedBox(height: 8),
          ],
          DropdownButtonFormField<String?>(
            key: ValueKey(
              'vendor-category-$name-$categoryId-$categoryRevision',
            ),
            initialValue: categoryId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Choose a category'),
              ),
              if (categoryId != null &&
                  categories.every((category) => category.id != categoryId))
                DropdownMenuItem<String?>(
                  value: categoryId,
                  enabled: false,
                  child: const Text('Unavailable category — choose another'),
                ),
              for (final category in categories)
                DropdownMenuItem<String?>(
                  value: category.id,
                  child: Text(category.name),
                ),
            ],
            onChanged: onChanged,
          ),
          if (sortedReferenceGroups.length > 1) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                key: ValueKey('reference-chip-$name'),
                avatar: Icon(
                  referencesExpanded ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                ),
                label: Text('${sortedReferenceGroups.length} references'),
                onPressed: () => onReferenceGroupsExpanded(!referencesExpanded),
              ),
            ),
            if (referencesExpanded)
              for (final group in sortedReferenceGroups)
                _ReferenceCategoryAssignment(
                  key: ValueKey('reference-group-$name-${group.key}'),
                  vendorName: name,
                  reference: group.key,
                  rows: group.value,
                  categories: categories,
                  transactionCategories: transactionCategories,
                  vendorCategoryId: categoryId,
                  currencyCode: currencyCode,
                  onChanged: (value) =>
                      onReferenceCategoryChanged(group.value, value),
                ),
          ],
          if (expanded) ...[
            const Divider(height: 24),
            Text(
              'Review each purchase',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            _TransactionReviewList(
              rows: rows,
              categories: categories,
              vendorCategories: {name: categoryId},
              transactionCategories: transactionCategories,
              transactionCategoryRevisions: transactionCategoryRevisions,
              ignoredTransactions: ignoredTransactions,
              transactionSplits: transactionSplits,
              currencyCode: currencyCode,
              onCategoryChanged: onTransactionCategoryChanged,
              onIgnoredChanged: onIgnoredChanged,
              onSplitTransaction: onSplitTransaction,
              onClearSplit: onClearSplit,
            ),
          ],
        ],
      ),
    );
  }

  String? previewCategoryName(String? id) {
    if (id == null) return null;
    for (final category in categories) {
      if (category.id == id) return category.name;
    }
    return null;
  }
}

class _ReferenceCategoryAssignment extends StatelessWidget {
  const _ReferenceCategoryAssignment({
    required this.vendorName,
    required this.reference,
    required this.rows,
    required this.categories,
    required this.transactionCategories,
    required this.vendorCategoryId,
    required this.currencyCode,
    required this.onChanged,
    super.key,
  });

  final String vendorName;
  final String reference;
  final List<_IndexedImportRow> rows;
  final List<Category> categories;
  final Map<int, String> transactionCategories;
  final String? vendorCategoryId;
  final String currencyCode;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final categoryIds = rows
        .map((row) => transactionCategories[row.index] ?? vendorCategoryId)
        .toSet();
    final categoryId = categoryIds.length == 1 ? categoryIds.single : null;
    final mixedCategories = categoryIds.length > 1;
    final amountMinor = rows.fold<int>(
      0,
      (sum, row) => sum + row.row.amountMinor.abs(),
    );
    final palette = V2Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: V2SectionCard(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Reference: $reference · ${rows.length} expenses',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: palette.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              key: ValueKey(
                'reference-category-$vendorName-$reference-$categoryId',
              ),
              initialValue: categoryId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    mixedCategories
                        ? 'Choose a category'
                        : 'Use vendor category',
                  ),
                ),
                if (categoryId != null &&
                    categories.every((category) => category.id != categoryId))
                  DropdownMenuItem<String?>(
                    value: categoryId,
                    enabled: false,
                    child: const Text('Unavailable category — choose another'),
                  ),
                for (final category in categories)
                  DropdownMenuItem<String?>(
                    value: category.id,
                    child: Text(category.name),
                  ),
              ],
              onChanged: onChanged,
            ),
            const SizedBox(height: 4),
            Text(
              'Total: ${formatV2Money(amountMinor, currencyCode)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitEntry {
  _SplitEntry({required this.categoryId, required int amountMinor})
    : amountController = TextEditingController(
        text: (amountMinor / 100).toStringAsFixed(
          amountMinor % 100 == 0 ? 0 : 2,
        ),
      );

  String? categoryId;
  final TextEditingController amountController;

  void dispose() => amountController.dispose();
}

class _SplitTransactionDialog extends StatefulWidget {
  const _SplitTransactionDialog({
    required this.row,
    required this.categories,
    required this.initialCategoryId,
    required this.currencyCode,
  });

  final ParsedRow row;
  final List<Category> categories;
  final String? initialCategoryId;
  final String currencyCode;

  @override
  State<_SplitTransactionDialog> createState() =>
      _SplitTransactionDialogState();
}

class _SplitTransactionDialogState extends State<_SplitTransactionDialog> {
  late final List<_SplitEntry> _entries = [
    _SplitEntry(
      categoryId: widget.initialCategoryId,
      amountMinor: widget.row.amountMinor.abs(),
    ),
  ];

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.dispose();
    }
    super.dispose();
  }

  int get _allocated => _entries.fold<int>(
    0,
    (sum, entry) =>
        sum + (parseMoneyInput(entry.amountController.text.trim()) ?? 0),
  );

  bool get _valid =>
      _entries.length >= 2 &&
      _entries.every(
        (entry) =>
            entry.categoryId != null &&
            (parseMoneyInput(entry.amountController.text.trim()) ?? 0) > 0,
      ) &&
      _allocated == widget.row.amountMinor.abs();

  void _addEntry() {
    final total = widget.row.amountMinor.abs();
    final firstAmount =
        parseMoneyInput(_entries.first.amountController.text) ?? total;
    final updatedFirst = firstAmount ~/ 2;
    final addedAmount = total - updatedFirst;
    setState(() {
      _entries.first.amountController.text = (updatedFirst / 100)
          .toStringAsFixed(updatedFirst % 100 == 0 ? 0 : 2);
      _entries.add(_SplitEntry(categoryId: null, amountMinor: addedAmount));
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final remaining = widget.row.amountMinor.abs() - _allocated;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Split this expense',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          'Allocate the full ${formatV2Money(widget.row.amountMinor.abs(), widget.currencyCode)} '
          'across categories. Each portion becomes its own transaction.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.textMuted),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 340),
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (var index = 0; index < _entries.length; index++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: _entries[index].categoryId,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Part ${index + 1} category',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('Choose category'),
                              ),
                              if (_entries[index].categoryId != null &&
                                  widget.categories.every(
                                    (category) =>
                                        category.id !=
                                        _entries[index].categoryId,
                                  ))
                                DropdownMenuItem<String?>(
                                  value: _entries[index].categoryId,
                                  enabled: false,
                                  child: const Text(
                                    'Unavailable category — choose another',
                                  ),
                                ),
                              for (final category in widget.categories)
                                DropdownMenuItem<String?>(
                                  value: category.id,
                                  child: Text(category.name),
                                ),
                            ],
                            onChanged: (value) => setState(
                              () => _entries[index].categoryId = value,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 120,
                          child: TextField(
                            controller: _entries[index].amountController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: widget.currencyCode,
                              isDense: true,
                            ),
                            onTap: () {
                              final controller =
                                  _entries[index].amountController;
                              controller.selection = TextSelection(
                                baseOffset: 0,
                                extentOffset: controller.text.length,
                              );
                            },
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        if (_entries.length > 2)
                          IconButton(
                            tooltip: 'Remove portion',
                            onPressed: () {
                              setState(() {
                                _entries.removeAt(index).dispose();
                              });
                            },
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _addEntry,
                    icon: const Icon(Icons.add),
                    label: const Text('Add another portion'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          remaining == 0
              ? 'All amounts add up.'
              : '${formatV2Money(remaining.abs(), widget.currencyCode)} '
                    '${remaining > 0 ? 'still to allocate' : 'over the original amount'}',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: remaining == 0 ? palette.onTrack : palette.over,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _valid
                  ? () => Navigator.pop(
                      context,
                      _entries
                          .map(
                            (entry) => ImportAllocationSplit(
                              categoryId: entry.categoryId!,
                              amountMinor: parseMoneyInput(
                                entry.amountController.text,
                              )!,
                            ),
                          )
                          .toList(),
                    )
                  : null,
              child: const Text('Save split'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ImportDoneStep extends StatelessWidget {
  const _ImportDoneStep({
    required this.result,
    required this.warning,
    required this.onHome,
    required this.onAnother,
  });

  final ImportResult result;
  final String? warning;
  final VoidCallback onHome;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: V2SectionCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const V2MascotSlot(size: 64, mood: MascotMood.proud),
              const SizedBox(height: 16),
              Text(
                'Your statement is ready',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                '${result.importedCount} transactions saved. '
                '${result.duplicateCount} duplicates were already in your records. '
                '${result.ignoredTransactionCount} expenses were ignored. '
                '${result.skippedCreditCount} incoming payments were excluded '
                'because this budget tracks spending.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(_reconciliationCopy(result.reconciliation)),
              if (warning != null) ...[
                const SizedBox(height: 12),
                Text(
                  warning!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: V2Palette.of(context).over),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: onAnother,
                    child: const Text('Add another statement'),
                  ),
                  FilledButton(
                    onPressed: onHome,
                    child: const Text('See where it went'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _reconciliationCopy(ReconciliationResult result) {
    if (result.level == ReconciliationLevel.none) {
      return 'No usable running balances were included, so the extracted '
          'transactions could not be checked against a statement balance.';
    }
    if (!result.passed) {
      return 'The running balance did not match the extracted transactions. '
          'A transaction may be missing or misread; verify the imported rows '
          'before relying on the totals.';
    }
    return result.level == ReconciliationLevel.partial
        ? 'Opening and closing balances match.'
        : 'Balances match line by line.';
  }
}
