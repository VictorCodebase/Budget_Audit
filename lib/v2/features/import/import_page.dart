import 'dart:async';
import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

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
  bool _passwordRequired = false;
  List<BankRule> _rules = const [];
  BankRule? _selectedRule;
  StatementImportDocument? _document;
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
  List<Category> _categories = const [];
  Map<String, String> _suggestions = const {};
  ImportResult? _result;

  @override
  void dispose() {
    _passwordController.dispose();
    _vendorQueryController.dispose();
    super.dispose();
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
      setState(() {
        _file = File(selected.path!);
        _fileName = selected.name;
        _passwordRequired = false;
        _passwordController.clear();
        _document = null;
        _preview = null;
        _selectedRule = null;
        _vendorCategories = {};
        _transactionCategories = {};
        _transactionCategoryRevisions = {};
        _vendorCategoryRevisions = {};
        _ignoredTransactions = {};
        _transactionSplits = {};
        _expandedVendors = {};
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
    });
    try {
      final document = _adapter.adapt(
        file,
        password: _passwordRequired ? _passwordController.text : null,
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
          setState(() {
            _document = document;
            _error = 'Choose the bank shown on your statement.';
          });
          return;
        }
      }
      if (rule == null) {
        setState(() => _error = 'Choose the bank shown on your statement.');
        return;
      }
      final execution = _execute(rule, document);
      if (execution.rows.isEmpty) {
        setState(() {
          _document = document;
          _error = execution.errors.isEmpty
              ? "I couldn't find any transactions in that statement."
              : "I couldn't read the transactions. Check the statement format or choose a different bank.";
        });
        return;
      }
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
      final defaults = await widget.store.vendorDefaults();
      final activeIds = activeCategories.map((category) => category.id).toSet();
      final suggestions = <String, String>{};
      for (final item in defaults) {
        if (activeIds.contains(item.categoryId)) {
          suggestions[item.vendorName] = item.categoryId;
        }
      }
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
      }
      final currencyCode = await widget.store.currencyCode();
      final assignments = <String, String?>{};
      for (final vendor in vendors.keys) {
        assignments[vendor] = suggestions[vendor];
      }
      if (!mounted) return;
      setState(() {
        _selectedRule = rule;
        _document = document;
        _categories = activeCategories;
        _suggestions = suggestions;
        _vendorCategories = assignments;
        _transactionCategories = {};
        _transactionCategoryRevisions = {};
        _vendorCategoryRevisions = {};
        _ignoredTransactions = {};
        _transactionSplits = {};
        _showNeedsReviewOnly = false;
        _showStatementInfo = false;
        _expandedVendors = {};
        _preview = _ImportPreview(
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
        );
        _step = 1;
      });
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
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
    final document = _document;
    final preview = _preview;
    if (rule == null || document == null || preview == null) return;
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
      final result = await ImportService(database: widget.store.database)
          .importDocument(
            document: document,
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
      if (!mounted) return;
      setState(() {
        _result = result;
        _step = 2;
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
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int _unassignedTransactionCount(_ImportPreview preview) {
    return preview.rows.where((item) {
      if (_ignoredTransactions.contains(item.index) ||
          _transactionSplits.containsKey(item.index)) {
        return false;
      }
      final categoryId =
          _transactionCategories[item.index] ??
          _vendorCategories[item.vendorName];
      return categoryId == null;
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
  }

  void _setRule(String? institution) {
    if (institution == null) return;
    setState(() {
      _selectedRule = _rules
          .where((rule) => rule.institution == institution)
          .firstOrNull;
      _preview = null;
      _document = null;
      _step = 0;
      _error = null;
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
              error: _error,
              busy: _busy,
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
              showNeedsReviewOnly: _showNeedsReviewOnly,
              showStatementInfo: _showStatementInfo,
              expandedVendors: _expandedVendors,
              unassignedCount: _unassignedTransactionCount(_preview!),
              vendorQueryController: _vendorQueryController,
              onVendorQueryChanged: (_) => setState(() {}),
              onInfoChanged: (value) =>
                  setState(() => _showStatementInfo = value),
              onVendorCategoryChanged: (vendor, category) =>
                  unawaited(_changeVendorCategory(vendor, category)),
              onTransactionCategoryChanged: _chooseTransactionCategory,
              onVendorExpanded: (vendor, expanded) {
                setState(() {
                  if (expanded) {
                    _expandedVendors.add(vendor);
                  } else {
                    _expandedVendors.remove(vendor);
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
              },
              onSplitTransaction: _splitTransaction,
              onClearSplit: (index) {
                setState(() => _transactionSplits.remove(index));
              },
              onShowNeedsReviewChanged: (value) {
                setState(() => _showNeedsReviewOnly = value);
              },
              onBack: () => setState(() => _step = 0),
              onSave: _saveTransactions,
            ),
            _ => _ImportDoneStep(
              result: _result!,
              onHome: () {
                if (widget.embedded) {
                  widget.onComplete?.call(_result!.importedCount);
                } else {
                  context.go('/home');
                }
              },
              onAnother: () => setState(() {
                _step = 0;
                _file = null;
                _fileName = null;
                _document = null;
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
                _showNeedsReviewOnly = false;
                _showStatementInfo = false;
                _vendorQueryController.clear();
              }),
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
    required this.error,
    required this.busy,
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
  final String? error;
  final bool busy;
  final VoidCallback onChooseFile;
  final ValueChanged<String?> onRuleChanged;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return LayoutBuilder(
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
                      fileName == null ? 'Choose a statement file' : fileName!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'PDF, CSV and OFX files are supported. File type is detected '
                      'automatically, and we identify M-PESA or Equity statements '
                      'from their contents.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: palette.textMuted,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: busy ? null : onChooseFile,
                      icon: const Icon(Icons.folder_open_outlined),
                      label: Text(
                        fileName == null ? 'Choose a statement' : 'Change file',
                      ),
                    ),
                    if (fileName != null && selectedRule != null) ...[
                      const SizedBox(height: 18),
                      V2StatusChip(
                        label: 'Recognised as ${selectedRule!.institution}',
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
                  decoration: const InputDecoration(labelText: 'Bank'),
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
              if (passwordRequired) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'This PDF is locked. Enter its password',
                  ),
                  onSubmitted: (_) => onRead(),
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
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: busy || fileName == null || rules.isEmpty
                      ? null
                      : onRead,
                  child: Text(busy ? 'Reading…' : 'Read statement'),
                ),
              ),
              const SizedBox(height: 12),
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
    required this.showNeedsReviewOnly,
    required this.showStatementInfo,
    required this.expandedVendors,
    required this.unassignedCount,
    required this.vendorQueryController,
    required this.onVendorQueryChanged,
    required this.onInfoChanged,
    required this.onVendorCategoryChanged,
    required this.onTransactionCategoryChanged,
    required this.onVendorExpanded,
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
  final bool showNeedsReviewOnly;
  final bool showStatementInfo;
  final Set<String> expandedVendors;
  final int unassignedCount;
  final TextEditingController vendorQueryController;
  final ValueChanged<String> onVendorQueryChanged;
  final ValueChanged<bool> onInfoChanged;
  final void Function(String vendor, String? categoryId)
  onVendorCategoryChanged;
  final Future<void> Function(_IndexedImportRow row, String? categoryId)
  onTransactionCategoryChanged;
  final void Function(String vendor, bool expanded) onVendorExpanded;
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
            unassignedCount: unassignedCount,
            query: vendorQueryController.text,
            vendorQueryController: vendorQueryController,
            onVendorQueryChanged: onVendorQueryChanged,
            onInfoChanged: onInfoChanged,
            onVendorCategoryChanged: onVendorCategoryChanged,
            onTransactionCategoryChanged: onTransactionCategoryChanged,
            onVendorExpanded: onVendorExpanded,
            onIgnoredChanged: onIgnoredChanged,
            onSplitTransaction: onSplitTransaction,
            onClearSplit: onClearSplit,
            onShowNeedsReviewChanged: onShowNeedsReviewChanged,
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: TextStyle(color: V2Palette.of(context).over)),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            TextButton.icon(
              onPressed: busy ? null : onBack,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back'),
            ),
            const Spacer(),
            FilledButton(
              onPressed: busy || !allSorted ? null : onSave,
              child: Text(
                busy ? 'Saving…' : 'Import ${preview.debitCount} expenses',
              ),
            ),
          ],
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
    required this.unassignedCount,
    required this.query,
    required this.vendorQueryController,
    required this.onVendorQueryChanged,
    required this.onInfoChanged,
    required this.onVendorCategoryChanged,
    required this.onTransactionCategoryChanged,
    required this.onVendorExpanded,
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
  final int unassignedCount;
  final String query;
  final TextEditingController vendorQueryController;
  final ValueChanged<String> onVendorQueryChanged;
  final ValueChanged<bool> onInfoChanged;
  final void Function(String vendor, String? categoryId)
  onVendorCategoryChanged;
  final Future<void> Function(_IndexedImportRow row, String? categoryId)
  onTransactionCategoryChanged;
  final void Function(String vendor, bool expanded) onVendorExpanded;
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
                    FilterChip(
                      label: Text(
                        showNeedsReviewOnly
                            ? 'Needs review only'
                            : 'Needs review ($unassignedCount)',
                      ),
                      selected: showNeedsReviewOnly,
                      onSelected: onShowNeedsReviewChanged,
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
                mascotSize: 44,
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
                    currencyCode: preview.currencyCode,
                    onChanged: (value) =>
                        onVendorCategoryChanged(entry.key, value),
                    onExpanded: (value) => onVendorExpanded(entry.key, value),
                    onTransactionCategoryChanged: onTransactionCategoryChanged,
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
    required this.currencyCode,
    required this.onChanged,
    required this.onExpanded,
    required this.onTransactionCategoryChanged,
    required this.onIgnoredChanged,
    required this.onSplitTransaction,
    required this.onClearSplit,
  });

  final String name;
  final List<_IndexedImportRow> rows;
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
  final String currencyCode;
  final ValueChanged<String?> onChanged;
  final ValueChanged<bool> onExpanded;
  final Future<void> Function(_IndexedImportRow row, String? categoryId)
  onTransactionCategoryChanged;
  final void Function(int index, bool ignored) onIgnoredChanged;
  final Future<void> Function(_IndexedImportRow row) onSplitTransaction;
  final void Function(int index) onClearSplit;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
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
              TextButton.icon(
                onPressed: () => onExpanded(!expanded),
                icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                label: Text(expanded ? 'Close list' : 'Open by one'),
              ),
            ],
          ),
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
              for (final category in categories)
                DropdownMenuItem<String?>(
                  value: category.id,
                  child: Text(category.name),
                ),
            ],
            onChanged: onChanged,
          ),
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
    required this.onHome,
    required this.onAnother,
  });

  final ImportResult result;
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
