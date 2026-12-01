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
  List<Category> _categories = const [];
  Map<String, String> _suggestions = const {};
  ImportResult? _result;

  @override
  void dispose() {
    _passwordController.dispose();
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
      final vendors = <String, List<ParsedRow>>{};
      for (final row in execution.rows) {
        if (row.direction != TransactionDirection.debit) continue;
        final name = _ruleEngine.normalizeVendor(rule, row.vendorRaw);
        vendors.putIfAbsent(name, () => []).add(row);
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
        _preview = _ImportPreview(
          execution: execution,
          reconciliation: reconciliation,
          vendors: vendors,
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
    if (_vendorCategories.values.any((categoryId) => categoryId == null)) {
      setState(() => _error = 'Choose a category for every vendor first.');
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
                entry.key: entry.value!,
            },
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
              suggestions: _suggestions,
              error: _error,
              busy: _busy,
              onCategoryChanged: (vendor, category) {
                setState(() => _vendorCategories[vendor] = category);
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
    return SingleChildScrollView(
      child: Column(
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
            child: Column(
              children: [
                Icon(
                  Icons.description_outlined,
                  size: 36,
                  color: palette.brand,
                ),
                const SizedBox(height: 12),
                Text(
                  fileName == null ? 'Choose a statement file' : fileName!,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'PDF, CSV or OFX. M-PESA and Equity are recognised automatically.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: busy ? null : onChooseFile,
                  icon: const Icon(Icons.folder_open_outlined),
                  label: Text(
                    fileName == null ? 'Choose a file' : 'Change file',
                  ),
                ),
                if (fileName != null && selectedRule != null) ...[
                  const SizedBox(height: 12),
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
    );
  }
}

class _ImportPreview {
  const _ImportPreview({
    required this.execution,
    required this.reconciliation,
    required this.vendors,
    required this.categoryNames,
    required this.currencyCode,
    required this.debitCount,
    required this.spendMinor,
    required this.reconciliationLevel,
  });

  final RuleExecutionResult execution;
  final ReconciliationResult reconciliation;
  final Map<String, List<ParsedRow>> vendors;
  final Map<String, String> categoryNames;
  final String currencyCode;
  final int debitCount;
  final int spendMinor;
  final ReconciliationLevel reconciliationLevel;
}

class _ReviewStatementStep extends StatelessWidget {
  const _ReviewStatementStep({
    required this.preview,
    required this.categories,
    required this.vendorCategories,
    required this.suggestions,
    required this.error,
    required this.busy,
    required this.onCategoryChanged,
    required this.onBack,
    required this.onSave,
  });

  final _ImportPreview preview;
  final List<Category> categories;
  final Map<String, String?> vendorCategories;
  final Map<String, String> suggestions;
  final String? error;
  final bool busy;
  final void Function(String vendor, String? categoryId) onCategoryChanged;
  final VoidCallback onBack;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final sorted = vendorCategories.values.whereType<String>().length;
    final allSorted =
        sorted == vendorCategories.length && preview.execution.errors.isEmpty;
    final reconciliationText =
        preview.reconciliationLevel == ReconciliationLevel.none
        ? "I couldn't double-check the balances for this file. Please look it over."
        : preview.reconciliation.passed
        ? 'Balances match line by line'
        : "The balances don't match line by line. Please look it over.";
    final reconciliationColor =
        preview.reconciliationLevel == ReconciliationLevel.none
        ? V2Palette.of(context).close
        : preview.reconciliation.passed
        ? V2Palette.of(context).onTrack
        : V2Palette.of(context).over;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Review and sort',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        V2SectionCard(
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              V2StatusChip(
                label: '${preview.execution.rows.length} transactions found',
                color: V2Palette.of(context).onTrack,
              ),
              V2StatusChip(
                label: reconciliationText,
                color: reconciliationColor,
              ),
              Text(
                '${formatV2Money(preview.spendMinor, preview.currencyCode)} spent',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        if (preview.execution.errors.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '${preview.execution.errors.length} rows could not be read. '
            'Fix the file or choose another statement before saving.',
            style: TextStyle(color: V2Palette.of(context).over),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Sort your vendors',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          '${vendorCategories.length - sorted} vendors still need a category. '
          "Choose once and I'll apply it to every payment.",
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            itemCount: preview.vendors.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final entry = preview.vendors.entries.elementAt(index);
              return _VendorAssignment(
                name: entry.key,
                rows: entry.value,
                categoryId: vendorCategories[entry.key],
                suggestedCategoryId: suggestions[entry.key],
                categories: categories,
                categoryNames: preview.categoryNames,
                currencyCode: preview.currencyCode,
                onChanged: (value) => onCategoryChanged(entry.key, value),
              );
            },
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
            Text('$sorted of ${vendorCategories.length} sorted'),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: busy || !allSorted ? null : onSave,
              child: Text(
                busy ? 'Saving…' : 'Save ${preview.debitCount} transactions',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _VendorAssignment extends StatelessWidget {
  const _VendorAssignment({
    required this.name,
    required this.rows,
    required this.categoryId,
    required this.suggestedCategoryId,
    required this.categories,
    required this.categoryNames,
    required this.currencyCode,
    required this.onChanged,
  });

  final String name;
  final List<ParsedRow> rows;
  final String? categoryId;
  final String? suggestedCategoryId;
  final List<Category> categories;
  final Map<String, String> categoryNames;
  final String currencyCode;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<int>(0, (sum, row) => sum + row.amountMinor.abs());
    return V2DisclosureCard(
      title: name,
      summary:
          '${rows.length} payments · ${formatV2Money(total, currencyCode)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (suggestedCategoryId != null &&
              categoryNames[suggestedCategoryId] != null) ...[
            V2StatusChip(
              label: 'Suggested: ${categoryNames[suggestedCategoryId]}',
              color: V2Palette.of(context).onTrack,
            ),
            const SizedBox(height: 8),
          ],
          DropdownButtonFormField<String?>(
            initialValue: categoryId,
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
          const SizedBox(height: 8),
          const Text('Payments'),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${row.date.toLocal().year}-'
                      '${row.date.toLocal().month.toString().padLeft(2, '0')}-'
                      '${row.date.toLocal().day.toString().padLeft(2, '0')}',
                    ),
                  ),
                  Text(formatV2Money(row.amountMinor.abs(), currencyCode)),
                ],
              ),
            ),
        ],
      ),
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
                '${result.duplicateCount} already in your records. '
                '${result.skippedCreditCount} payments in were left out.',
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
      return "I couldn't double-check this one. Please look it over.";
    }
    if (!result.passed) {
      return "The balances don't match yet. Please check the statement before relying on this result.";
    }
    return result.level == ReconciliationLevel.partial
        ? 'Opening and closing balances match.'
        : 'Balances match line by line.';
  }
}
