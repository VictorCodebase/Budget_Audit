import 'dart:async';
import 'dart:convert';

import 'package:ba_core/ba_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';
import '../import/import_page.dart';
import '../shared/v2_snapshot_view.dart';
import '../../services/setup/setup_service.dart';

class V2OnboardingPage extends StatefulWidget {
  const V2OnboardingPage({required this.store, super.key});

  final V2Store store;

  @override
  State<V2OnboardingPage> createState() => _V2OnboardingPageState();
}

class _V2OnboardingPageState extends State<V2OnboardingPage> {
  late Future<_OnboardingData> _data = _load();

  Future<_OnboardingData> _load() async {
    final starterPack = StarterPack.decode(
      await rootBundle.loadString('assets/seed/starter_pack.json'),
    );
    final rawCopy = jsonDecode(
      await rootBundle.loadString('assets/copy/onboarding.en.json'),
    );
    if (rawCopy is! Map ||
        rawCopy['version'] != 1 ||
        rawCopy['welcome'] is! Map) {
      throw const FormatException('The onboarding copy could not be loaded.');
    }
    final progress =
        await widget.store.setup.loadProgress() ?? const SetupProgress();
    final savedDraft = await widget.store.setup.loadDraft();
    final draft =
        savedDraft ??
        SetupDraft(
          categories: starterPack.categories
              .map(
                (category) => SetupCategoryDraft(
                  starterId: category.id,
                  name: category.name,
                  groupId: category.groupId,
                  isSaving: category.isSaving,
                  color: category.color,
                ),
              )
              .toList(),
        );
    return _OnboardingData(
      progress: progress,
      draft: draft,
      starterPack: starterPack,
      copy: Map<String, dynamic>.from(rawCopy),
    );
  }

  void _retry() {
    setState(() => _data = _load());
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: V2Palette.of(context).background,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: FutureBuilder<_OnboardingData>(
                future: _data,
                builder: (context, result) {
                  if (result.hasError) {
                    return V2ErrorState(
                      message:
                          'Setup could not be loaded. Your saved progress has not been changed.',
                      onRetry: _retry,
                    );
                  }
                  if (!result.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return _OnboardingFlow(
                    store: widget.store,
                    data: result.requireData,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingData {
  const _OnboardingData({
    required this.progress,
    required this.draft,
    required this.starterPack,
    required this.copy,
  });

  final SetupProgress progress;
  final SetupDraft draft;
  final StarterPack starterPack;
  final Map<String, dynamic> copy;
}

class _OnboardingFlow extends StatefulWidget {
  const _OnboardingFlow({required this.store, required this.data});

  final V2Store store;
  final _OnboardingData data;

  @override
  State<_OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<_OnboardingFlow> {
  late SetupProgress _progress = widget.data.progress;
  late SetupDraft _draft = widget.data.draft;
  late final List<SetupCategoryDraft> _categories = [..._draft.categories];
  late String _shape = _draft.budgetShapeId == '50_30_20' ? 'split' : 'blank';
  late String _currency = _draft.currencyCode;
  late int? _monthlyTotal = _draft.monthlyTotalMinor;
  final _totalController = TextEditingController();
  final _amountControllers = <String, TextEditingController>{};
  String? _error;
  bool _busy = false;
  int? _importedCount;

  @override
  void initState() {
    super.initState();
    final draftTotal = _monthlyTotal;
    _totalController.text = draftTotal == null
        ? ''
        : (draftTotal / 100).toStringAsFixed(draftTotal % 100 == 0 ? 0 : 2);
    _syncAmountControllers();
  }

  @override
  void dispose() {
    _totalController.dispose();
    for (final controller in _amountControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _copy => widget.data.copy;
  List<String> get _currencyOptions =>
      {'KES', 'USD', 'EUR', 'UGX', 'TZS', _currency}.toList()..sort();

  String _text(String step, String key) {
    final section = _copy[step];
    if (section is! Map || section[key] is! String) {
      throw FormatException('Missing onboarding copy: $step.$key');
    }
    return section[key] as String;
  }

  String _categoryKey(SetupCategoryDraft category) =>
      category.starterId ?? category.name;

  void _syncAmountControllers() {
    final amounts = _draft.categoryAmountsMinor;
    for (final category in _categories) {
      final key = _categoryKey(category);
      final amount = amounts[key] ?? 0;
      final controller = _amountControllers.putIfAbsent(
        key,
        () => TextEditingController(),
      );
      controller.text = (amount / 100).toStringAsFixed(
        amount % 100 == 0 ? 0 : 2,
      );
    }
    final validKeys = _categories.map(_categoryKey).toSet();
    for (final key in _amountControllers.keys.toList()) {
      if (!validKeys.contains(key)) {
        _amountControllers.remove(key)?.dispose();
      }
    }
  }

  SetupDraft _buildDraft() {
    final amounts = <String, int>{};
    for (final category in _categories) {
      final value = _amountControllers[_categoryKey(category)]?.text ?? '0';
      amounts[_categoryKey(category)] = parseMoneyInput(value) ?? 0;
    }
    return SetupDraft(
      budgetShapeId: _shape == 'split' ? '50_30_20' : null,
      monthlyTotalMinor: _shape == 'split' ? _monthlyTotal : null,
      currencyCode: _currency,
      categories: List.unmodifiable(_categories),
      categoryAmountsMinor: Map.unmodifiable(amounts),
    );
  }

  Future<void> _saveDraft() async {
    final draft = _buildDraft();
    setState(() => _draft = draft);
    await widget.store.setup.saveDraft(draft);
  }

  Future<void> _setProgress(SetupProgress value) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.setup.saveProgress(value);
      if (mounted) setState(() => _progress = value);
    } on SetupModelException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on SetupServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  SetupPipelineStep get _currentStep => const SetupPipeline()
      .stepsFor(_progress)
      .firstWhere((step) => step.id == _progress.stepId);

  Future<void> _advance() async {
    if (_busy) return;
    try {
      if (_progress.stepId == 'budget') {
        await _applyFirstBudget();
        return;
      }
      if (_progress.stepId == 'done') {
        final complete = const SetupPipeline().advance(_progress);
        await widget.store.setup.saveProgress(complete);
        if (mounted) context.go('/home');
        return;
      }
      final next = const SetupPipeline().advance(_progress);
      await _setProgress(next);
    } on SetupModelException catch (error) {
      setState(() => _error = error.message);
    } on SetupServiceException catch (error) {
      setState(() => _error = error.message);
    } on ArgumentError {
      setState(() => _error = 'Choose a budget shape and check its amounts.');
    }
  }

  Future<void> _applyFirstBudget() async {
    final selected = _categories;
    if (selected.isEmpty) {
      setState(() => _error = 'Choose at least one category to continue.');
      return;
    }
    if (_shape == 'split') {
      _monthlyTotal = parseMoneyInput(_totalController.text);
      if (_monthlyTotal == null || _monthlyTotal! <= 0) {
        setState(() => _error = 'Enter a monthly total above zero.');
        return;
      }
      _allocateSelectedCategories(_monthlyTotal!);
    }
    final draft = _buildDraft();
    final amounts = draft.categoryAmountsMinor;
    if (amounts.values.every((amount) => amount <= 0)) {
      setState(() => _error = 'Set at least one category amount above zero.');
      return;
    }
    if (_shape == 'split' &&
        amounts.values.fold<int>(0, (sum, amount) => sum + amount) !=
            _monthlyTotal) {
      setState(() => _error = 'The category amounts must add up to the total.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _draft = draft;
    });
    try {
      await widget.store.setup.saveDraft(draft);
      await widget.store.setup.applyLocal(
        starterPack: widget.data.starterPack,
        draft: draft,
        effectiveFrom: DateTime.now(),
      );
      final progress = await widget.store.setup.loadProgress();
      if (progress != null && mounted) {
        setState(() => _progress = progress);
      }
    } on SetupServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on SetupModelException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on ArgumentError {
      if (mounted) {
        setState(() => _error = 'Check the category amounts and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _allocateSelectedCategories(int totalMinor) {
    final pack = widget.data.starterPack;
    final shape = pack.shape('50_30_20');
    final selectedByGroup = <String, List<SetupCategoryDraft>>{};
    for (final category in _categories) {
      if (category.groupId != null) {
        selectedByGroup.putIfAbsent(category.groupId!, () => []).add(category);
      }
    }
    final weightedGroups = shape.groupSharesPercent.entries
        .where((entry) => selectedByGroup.containsKey(entry.key))
        .toList();
    final weightTotal = weightedGroups.fold<int>(
      0,
      (sum, entry) => sum + entry.value,
    );
    if (weightTotal == 0) {
      throw ArgumentError('Choose a category in a budget group.');
    }
    final groupAmounts = <String, int>{};
    final remainders = <String, int>{};
    var allocated = 0;
    for (final entry in weightedGroups) {
      final numerator = totalMinor * entry.value;
      groupAmounts[entry.key] = numerator ~/ weightTotal;
      remainders[entry.key] = numerator % weightTotal;
      allocated += groupAmounts[entry.key]!;
    }
    final remainderOrder = remainders.entries.toList()
      ..sort((a, b) {
        final byRemainder = b.value.compareTo(a.value);
        return byRemainder == 0 ? a.key.compareTo(b.key) : byRemainder;
      });
    for (var index = 0; index < totalMinor - allocated; index++) {
      final key = remainderOrder[index].key;
      groupAmounts[key] = groupAmounts[key]! + 1;
    }
    final amounts = <String, int>{};
    for (final entry in selectedByGroup.entries) {
      final categories = [...entry.value]
        ..sort((a, b) => _categoryKey(a).compareTo(_categoryKey(b)));
      final groupAmount = groupAmounts[entry.key] ?? 0;
      final base = groupAmount ~/ categories.length;
      var remainder = groupAmount % categories.length;
      for (final category in categories) {
        amounts[_categoryKey(category)] = base + (remainder > 0 ? 1 : 0);
        if (remainder > 0) remainder--;
      }
    }
    for (final category in _categories) {
      final amount = amounts[_categoryKey(category)] ?? 0;
      _amountControllers[_categoryKey(category)]!.text = (amount / 100)
          .toStringAsFixed(amount % 100 == 0 ? 0 : 2);
    }
  }

  void _updateSplitFromTotal() {
    setState(() {
      _monthlyTotal = parseMoneyInput(_totalController.text);
      _error = null;
      if (_monthlyTotal == null || _monthlyTotal! <= 0) return;
      try {
        _allocateSelectedCategories(_monthlyTotal!);
      } on ArgumentError catch (error) {
        _error = error.message.toString();
      }
    });
  }

  Future<void> _skipStatement() async {
    try {
      final next = const SetupPipeline().skipOptional(_progress);
      await _setProgress(next);
    } on SetupModelException catch (error) {
      setState(() => _error = error.message);
    }
  }

  Future<void> _maybeLater() async {
    try {
      final choice = const SetupPipeline().chooseSecureAct(
        _progress,
        SecureSetupChoice.later,
      );
      await widget.store.setup.saveProgress(choice);
      final next = const SetupPipeline().advance(choice);
      await _setProgress(next);
    } on SetupModelException catch (error) {
      setState(() => _error = error.message);
    }
  }

  Future<void> _back() async {
    final steps = const SetupPipeline().stepsFor(_progress);
    final currentIndex = steps.indexWhere(
      (step) => step.id == _progress.stepId,
    );
    if (currentIndex <= 0) return;
    final previous = _progress.copyWith(stepId: steps[currentIndex - 1].id);
    await _setProgress(previous);
  }

  Future<void> _completeStatement(int count) async {
    setState(() => _importedCount = count);
    try {
      final next = const SetupPipeline().advance(_progress);
      await _setProgress(next);
    } on SetupModelException catch (error) {
      setState(() => _error = error.message);
    }
  }

  Future<void> _editCategory(SetupCategoryDraft category) async {
    final updated = await V2ResponsiveModal.show<SetupCategoryDraft>(
      context,
      child: _SetupCategoryEditor(
        category: category,
        groups: widget.data.starterPack.groups,
      ),
    );
    if (updated == null) return;
    final index = _categories.indexOf(category);
    setState(() => _categories[index] = updated);
    await _saveDraft();
  }

  Future<void> _addCategory() async {
    final groups = widget.data.starterPack.groups;
    final swatches = widget.data.starterPack.swatches;
    final created = await V2ResponsiveModal.show<SetupCategoryDraft>(
      context,
      child: _SetupCategoryEditor(
        category: SetupCategoryDraft(
          name: '',
          groupId: groups.firstOrNull?.id,
          isSaving: false,
          color: swatches.first,
        ),
        groups: groups,
        isNew: true,
      ),
    );
    if (created == null) return;
    if (_categories.any(
      (category) =>
          category.name.trim().toLowerCase() ==
          created.name.trim().toLowerCase(),
    )) {
      setState(() => _error = 'Category names need to be different.');
      return;
    }
    setState(() {
      _categories.add(created);
      _error = null;
    });
    _syncAmountControllers();
    await _saveDraft();
  }

  Widget _stepBody() {
    return switch (_progress.stepId) {
      'welcome' => _welcomeBody(),
      'spend' => _spendBody(),
      'budget' => _budgetBody(),
      'statement' => V2ImportPage(
        key: const ValueKey('onboarding-import'),
        store: widget.store,
        embedded: true,
        onComplete: _completeStatement,
      ),
      'gate' => _gateBody(),
      'done' => _doneBody(),
      _ => const V2EmptyState(
        title: 'Setup could not continue',
        message: 'Your saved progress has an unsupported step.',
      ),
    };
  }

  Widget _welcomeBody() {
    final migrated = _progress.migrated;
    final step = migrated ? 'welcome_back' : 'welcome';
    return _CenteredStepContent(body: _text(step, 'body'), mascotSize: 88);
  }

  Widget _spendBody() {
    final pack = widget.data.starterPack;
    final selectedIds = _categories
        .map((category) => category.starterId)
        .whereType<String>()
        .toSet();
    final grouped = <String, List<StarterCategory>>{};
    for (final category in pack.categories) {
      grouped.putIfAbsent(category.groupId ?? '', () => []).add(category);
    }
    final groupsById = {for (final group in pack.groups) group.id: group};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_text('spend', 'body')),
        const SizedBox(height: 12),
        V2StatusChip(label: '${_categories.length} categories chosen'),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            children: [
              for (final entry in grouped.entries)
                V2DisclosureCard(
                  title: groupsById[entry.key]?.name ?? 'Ungrouped',
                  initiallyExpanded: true,
                  child: Column(
                    children: [
                      for (final category in entry.value)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(category.name),
                          subtitle: category.isSaving
                              ? const Text('Set aside')
                              : null,
                          value: selectedIds.contains(category.id),
                          controlAffinity: ListTileControlAffinity.leading,
                          secondary: IconButton(
                            tooltip: 'Edit category',
                            onPressed: selectedIds.contains(category.id)
                                ? () => _editCategory(
                                    _categories.firstWhere(
                                      (item) => item.starterId == category.id,
                                    ),
                                  )
                                : null,
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          onChanged: (selected) {
                            setState(() {
                              if (selected == true) {
                                _categories.add(
                                  SetupCategoryDraft(
                                    starterId: category.id,
                                    name: category.name,
                                    groupId: category.groupId,
                                    isSaving: category.isSaving,
                                    color: category.color,
                                  ),
                                );
                              } else {
                                _categories.removeWhere(
                                  (item) => item.starterId == category.id,
                                );
                              }
                              _error = null;
                            });
                            _syncAmountControllers();
                            unawaited(_saveDraft());
                          },
                        ),
                    ],
                  ),
                ),
              for (final category in _categories.where(
                (item) => item.starterId == null,
              ))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(category.name),
                  subtitle: category.isSaving ? const Text('Set aside') : null,
                  trailing: IconButton(
                    tooltip: 'Edit category',
                    onPressed: () => _editCategory(category),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ),
            ],
          ),
        ),
        TextButton.icon(
          onPressed: _addCategory,
          icon: const Icon(Icons.add),
          label: const Text('Add your own'),
        ),
      ],
    );
  }

  Widget _budgetBody() {
    final pack = widget.data.starterPack;
    final groups = {for (final group in pack.groups) group.id: group};
    final categorized = <String, List<SetupCategoryDraft>>{};
    for (final category in _categories) {
      categorized.putIfAbsent(category.groupId ?? '', () => []).add(category);
    }
    final amountTotal = _amountControllers.values.fold<int>(
      0,
      (sum, controller) => sum + (parseMoneyInput(controller.text) ?? 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_text('budget', 'body')),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Start blank'),
              selected: _shape == 'blank',
              onSelected: (_) {
                setState(() {
                  _shape = 'blank';
                  _monthlyTotal = null;
                  _totalController.clear();
                });
                unawaited(_saveDraft());
              },
            ),
            ChoiceChip(
              label: const Text('50/30/20 by group'),
              selected: _shape == 'split',
              onSelected: (_) {
                setState(() => _shape = 'split');
              },
            ),
          ],
        ),
        if (_shape == 'split') ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _totalController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Monthly total ($_currency)',
                  ),
                  onChanged: (_) {
                    _updateSplitFromTotal();
                    unawaited(_saveDraft());
                  },
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: _currency,
                items: _currencyOptions
                    .map(
                      (currency) => DropdownMenuItem(
                        value: currency,
                        child: Text(currency),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _currency = value);
                  unawaited(_saveDraft());
                },
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 12),
          DropdownButton<String>(
            value: _currency,
            items: _currencyOptions
                .map(
                  (currency) =>
                      DropdownMenuItem(value: currency, child: Text(currency)),
                )
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() => _currency = value);
              unawaited(_saveDraft());
            },
          ),
        ],
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            children: [
              for (final entry in categorized.entries)
                V2DisclosureCard(
                  title: groups[entry.key]?.name ?? 'Ungrouped',
                  initiallyExpanded: true,
                  child: Column(
                    children: [
                      for (final category in entry.value)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Expanded(child: Text(category.name)),
                              SizedBox(
                                width: 140,
                                child: TextField(
                                  controller:
                                      _amountControllers[_categoryKey(
                                        category,
                                      )],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: _currency,
                                    isDense: true,
                                  ),
                                  onChanged: (_) {
                                    setState(() {
                                      if (_shape == 'split') {
                                        _monthlyTotal = _amountControllers
                                            .values
                                            .fold<int>(
                                              0,
                                              (sum, controller) =>
                                                  sum +
                                                  (parseMoneyInput(
                                                        controller.text,
                                                      ) ??
                                                      0),
                                            );
                                        _totalController.text =
                                            (_monthlyTotal! / 100)
                                                .toStringAsFixed(0);
                                      }
                                    });
                                    unawaited(_saveDraft());
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Total $_currency ${(amountTotal / 100).toStringAsFixed(2)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _gateBody() {
    return _CenteredStepContent(
      body: _importedCount == null
          ? _text('gate', 'body')
          : '$_importedCount transactions were added. ${_text('gate', 'body')}',
    );
  }

  Widget _doneBody() {
    return _CenteredStepContent(body: _text('done', 'body'), mascotSize: 72);
  }

  @override
  Widget build(BuildContext context) {
    final step = _currentStep;
    final title = step.id == 'spend'
        ? _text('spend', 'title')
        : step.id == 'budget'
        ? _text('budget', 'title')
        : step.id == 'statement'
        ? _text('statement', 'title')
        : step.id == 'gate'
        ? _text('gate', 'title')
        : step.id == 'done'
        ? _text('done', 'title')
        : _text(_progress.migrated ? 'welcome_back' : 'welcome', 'title');
    final actions = <Widget>[];
    if (step.id == 'statement') {
      actions.add(
        TextButton(
          onPressed: _busy ? null : _skipStatement,
          child: Text(_text('statement', 'skip')),
        ),
      );
    } else if (step.id == 'gate') {
      actions.add(
        FilledButton(
          onPressed: _busy ? null : _maybeLater,
          child: Text(_text('gate', 'later')),
        ),
      );
    } else {
      actions.add(
        FilledButton(
          onPressed: _busy ? null : _advance,
          child: Text(
            step.id == 'welcome'
                ? _text(
                    _progress.migrated ? 'welcome_back' : 'welcome',
                    'continue',
                  )
                : step.id == 'spend'
                ? _text('spend', 'continue')
                : step.id == 'budget'
                ? _text('budget', 'continue')
                : _text('done', 'continue'),
          ),
        ),
      );
    }
    if (step.id == 'spend' || step.id == 'budget') {
      actions.insert(
        0,
        TextButton.icon(
          onPressed: _busy ? null : _back,
          icon: const Icon(Icons.arrow_back),
          label: const Text('Back'),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: V2StepScaffold(
            title: title,
            stepNumber: step.stepNumber,
            stepCount: step.stepCount,
            canGoBack: step.id == 'spend' || step.id == 'budget',
            onBack: _busy ? null : _back,
            actions: actions,
            child: _stepBody(),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: V2Palette.of(context).over)),
        ],
      ],
    );
  }
}

class _CenteredStepContent extends StatelessWidget {
  const _CenteredStepContent({required this.body, this.mascotSize = 64});

  final String body;
  final double mascotSize;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            V2MascotSlot(size: mascotSize),
            const SizedBox(height: 20),
            Text(body, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _SetupCategoryEditor extends StatefulWidget {
  const _SetupCategoryEditor({
    required this.category,
    required this.groups,
    this.isNew = false,
  });

  final SetupCategoryDraft category;
  final List<StarterGroup> groups;
  final bool isNew;

  @override
  State<_SetupCategoryEditor> createState() => _SetupCategoryEditorState();
}

class _SetupCategoryEditorState extends State<_SetupCategoryEditor> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.category.name,
  );
  late String? _groupId = widget.category.groupId;
  late bool _isSaving = widget.category.isSaving;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      SetupCategoryDraft(
        starterId: widget.category.starterId,
        name: name,
        groupId: _groupId,
        isSaving: _isSaving,
        color: widget.category.color,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.isNew ? 'Add your own category' : 'Edit category',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _nameController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Category name'),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _groupId,
          decoration: const InputDecoration(labelText: 'Group'),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('No group'),
            ),
            for (final group in widget.groups)
              DropdownMenuItem<String?>(
                value: group.id,
                child: Text(group.name),
              ),
          ],
          onChanged: (value) => setState(() => _groupId = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text("This is money I'm setting aside"),
          value: _isSaving,
          onChanged: (value) => setState(() => _isSaving = value),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(onPressed: _save, child: const Text('Save')),
        ),
      ],
    );
  }
}
