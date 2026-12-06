import 'dart:async';
import 'dart:convert';

import 'package:ba_core/ba_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';
import '../import/import_page.dart';
import '../shared/v2_snapshot_view.dart';
import '../../services/setup/setup_service.dart';

const _forgottenBudgetItems = <({String name, String groupId, bool isSaving})>[
  (name: 'Airtime and data', groupId: 'needs', isSaving: false),
  (name: 'Rent', groupId: 'needs', isSaving: false),
  (name: 'Electricity', groupId: 'needs', isSaving: false),
  (name: 'Water', groupId: 'needs', isSaving: false),
  (name: 'Transport', groupId: 'needs', isSaving: false),
  (name: 'School fees', groupId: 'needs', isSaving: false),
  (name: 'Subscriptions', groupId: 'wants', isSaving: false),
  (name: 'Medical', groupId: 'needs', isSaving: false),
  (name: 'Giving', groupId: 'wants', isSaving: false),
  (name: 'Savings', groupId: 'savings', isSaving: true),
];

class V2OnboardingPage extends StatefulWidget {
  const V2OnboardingPage({required this.store, this.mascot, super.key});

  final V2Store store;
  final Widget? mascot;

  @override
  State<V2OnboardingPage> createState() => _V2OnboardingPageState();
}

class _V2OnboardingPageState extends State<V2OnboardingPage> {
  late Future<_OnboardingData> _data = _load();
  final _backdrop = ValueNotifier<String?>(null);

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
  void dispose() {
    _backdrop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: V2Palette.of(context).background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _OnboardingBackdrop(illustration: _backdrop),
          SafeArea(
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
                        backdrop: _backdrop,
                        mascot: widget.mascot,
                      );
                    },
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
  const _OnboardingFlow({
    required this.store,
    required this.data,
    required this.backdrop,
    this.mascot,
  });

  final V2Store store;
  final _OnboardingData data;
  final ValueNotifier<String?> backdrop;
  final Widget? mascot;

  @override
  State<_OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<_OnboardingFlow> {
  late SetupProgress _progress = widget.data.progress;
  late SetupDraft _draft = widget.data.draft;
  late final List<SetupCategoryDraft> _categories = [..._draft.categories];
  late String _currency = _draft.currencyCode;
  final _amountControllers = <String, TextEditingController>{};
  final _amountFocusNodes = <String, FocusNode>{};
  String? _error;
  bool _busy = false;
  int? _importedCount;

  @override
  void initState() {
    super.initState();
    _syncAmountControllers();
  }

  @override
  void dispose() {
    for (final controller in _amountControllers.values) {
      controller.dispose();
    }
    for (final node in _amountFocusNodes.values) {
      node.dispose();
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

  bool _isUnbudgeted(SetupCategoryDraft category) =>
      category.groupId == 'other' || category.groupId == 'charges';

  void _syncAmountControllers() {
    final amounts = _draft.categoryAmountsMinor;
    for (final category in _categories) {
      if (_isUnbudgeted(category)) continue;
      final key = _categoryKey(category);
      final amount = amounts[key];
      final controller = _amountControllers.putIfAbsent(
        key,
        () => TextEditingController(),
      );
      _amountFocusNodes.putIfAbsent(key, FocusNode.new);
      controller.text = amount == null
          ? ''
          : (amount / 100).toStringAsFixed(amount % 100 == 0 ? 0 : 2);
    }
    final validKeys = _categories
        .where((category) => !_isUnbudgeted(category))
        .map(_categoryKey)
        .toSet();
    for (final key in _amountControllers.keys.toList()) {
      if (!validKeys.contains(key)) {
        _amountControllers.remove(key)?.dispose();
        _amountFocusNodes.remove(key)?.dispose();
      }
    }
  }

  SetupDraft _buildDraft() {
    final amounts = <String, int>{};
    for (final category in _categories) {
      if (_isUnbudgeted(category)) {
        amounts[_categoryKey(category)] = 0;
        continue;
      }
      final value = _amountControllers[_categoryKey(category)]?.text.trim();
      final amount = value == null || value.isEmpty
          ? null
          : parseMoneyInput(value);
      if (amount != null) amounts[_categoryKey(category)] = amount;
    }
    return SetupDraft(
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
      if (const {'welcome', 'spend', 'budget'}.contains(_progress.stepId)) {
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
    for (final category in selected.where((item) => !_isUnbudgeted(item))) {
      final value = _amountControllers[_categoryKey(category)]?.text.trim();
      if (value == null || value.isEmpty) continue;
      if (parseMoneyInput(value) == null) {
        setState(() => _error = 'Check the amount for ${category.name}.');
        return;
      }
    }
    final draft = _buildDraft();
    final amounts = draft.categoryAmountsMinor;
    if (amounts.values.every((amount) => amount <= 0)) {
      setState(() => _error = 'Set at least one category amount above zero.');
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

  Future<void> _skipStatement() async {
    try {
      final next = const SetupPipeline().skipOptional(_progress);
      await _setProgress(next);
    } on SetupModelException catch (error) {
      setState(() => _error = error.message);
    }
  }

  Future<void> _continueWithoutSecureSetup() async {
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
    if (_categories.any(
      (item) =>
          item != category &&
          item.name.trim().toLowerCase() == updated.name.trim().toLowerCase(),
    )) {
      setState(() => _error = 'Category names need to be different.');
      return;
    }
    final index = _categories.indexOf(category);
    final budgetStatusChanged =
        _isUnbudgeted(category) != _isUnbudgeted(updated);
    setState(() {
      _categories[index] = updated;
      _error = null;
      if (budgetStatusChanged) {
        final amounts = Map<String, int>.of(_draft.categoryAmountsMinor)
          ..remove(_categoryKey(updated));
        _draft = SetupDraft(
          currencyCode: _currency,
          categories: List.unmodifiable(_categories),
          categoryAmountsMinor: Map.unmodifiable(amounts),
        );
      }
    });
    _syncAmountControllers();
    await _saveDraft();
  }

  Future<void> _addCategory({String? groupId}) async {
    final groups = widget.data.starterPack.groups;
    final swatches = widget.data.starterPack.swatches;
    final created = await V2ResponsiveModal.show<SetupCategoryDraft>(
      context,
      child: _SetupCategoryEditor(
        category: SetupCategoryDraft(
          name: '',
          groupId: groupId ?? groups.firstOrNull?.id,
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

  Future<void> _addSuggestedCategory(
    ({String name, String groupId, bool isSaving}) suggestion,
  ) async {
    if (_categories.any(
      (category) =>
          category.name.trim().toLowerCase() == suggestion.name.toLowerCase(),
    )) {
      return;
    }
    final group = widget.data.starterPack.groups.firstWhere(
      (item) => item.id == suggestion.groupId,
    );
    setState(() {
      _categories.add(
        SetupCategoryDraft(
          name: suggestion.name,
          groupId: suggestion.groupId,
          isSaving: suggestion.isSaving,
          color: group.color,
        ),
      );
      _error = null;
    });
    _syncAmountControllers();
    await _saveDraft();
  }

  Widget _stepBody() {
    return switch (_progress.stepId) {
      'welcome' => _welcomeBody(),
      'spend' || 'budget' => _welcomeBody(),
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
    if (migrated) {
      return _CenteredStepContent(body: _text(step, 'body'), mascotSize: 88);
    }

    final pack = widget.data.starterPack;
    final selectedIds = _categories
        .map((category) => category.starterId)
        .whereType<String>()
        .toSet();
    final grouped = <String, List<StarterCategory>>{};
    for (final category in pack.categories) {
      grouped.putIfAbsent(category.groupId ?? '', () => []).add(category);
    }
    for (final categories in grouped.values) {
      categories.sort((a, b) => _compareCategoryNames(a.name, b.name));
    }
    final customCategories =
        _categories.where((category) => category.starterId == null).toList()
          ..sort((a, b) => _compareCategoryNames(a.name, b.name));
    final budgetCategories = [..._categories]
      ..sort((a, b) => _compareCategoryNames(a.name, b.name));
    final groupsById = {for (final group in pack.groups) group.id: group};
    final budgetableCategories = _categories
        .where((category) => !_isUnbudgeted(category))
        .toList();
    final amountTotal = budgetableCategories.fold<int>(
      0,
      (sum, category) =>
          sum +
          (parseMoneyInput(
                _amountControllers[_categoryKey(category)]?.text ?? '',
              ) ??
              0),
    );
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _OnboardingHero(
            title: 'Your first budget!',
            body: _text('welcome', 'body'),
            mascot: widget.mascot ?? const V2Illustration(name: 'moving-in'),
          ),
          const SizedBox(height: 20),
          V2SectionCard(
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
                            'Choose your categories',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Keep what you use, remove what you don't.",
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: V2Palette.of(context).textMuted,
                                ),
                          ),
                        ],
                      ),
                    ),
                    V2StatusChip(label: '${_categories.length} selected'),
                  ],
                ),
                const SizedBox(height: 16),
                for (final entry in grouped.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: V2DisclosureCard(
                      title: groupsById[entry.key]?.name ?? 'Ungrouped',
                      summary: '${entry.value.length} suggestions',
                      initiallyExpanded: true,
                      child: Column(
                        children: [
                          for (final category in entry.value)
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(category.name),
                              subtitle: category.isSaving
                                  ? const Text('Set aside')
                                  : category.groupId == 'charges'
                                  ? const Text('Tracked, with no budget limit')
                                  : category.groupId == 'other'
                                  ? const Text('For spending outside your plan')
                                  : null,
                              value: selectedIds.contains(category.id),
                              controlAffinity: ListTileControlAffinity.leading,
                              secondary: IconButton(
                                tooltip: 'Edit category',
                                onPressed: selectedIds.contains(category.id)
                                    ? () => _editCategory(
                                        _categories.firstWhere(
                                          (item) =>
                                              item.starterId == category.id,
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
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _addCategory(
                                groupId: entry.key.isEmpty ? null : entry.key,
                              ),
                              icon: const Icon(Icons.add),
                              label: const Text(
                                'Add a new item to your budget',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                for (final category in customCategories)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(category.name),
                    subtitle: _isUnbudgeted(category)
                        ? const Text('Tracked without a budget limit')
                        : category.isSaving
                        ? const Text('Set aside')
                        : null,
                    leading: const Icon(Icons.check_circle_outline),
                    trailing: Wrap(
                      children: [
                        IconButton(
                          tooltip: 'Edit category',
                          onPressed: () => _editCategory(category),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Remove category',
                          onPressed: () => _removeCategory(category),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _addCategory,
                    icon: const Icon(Icons.add),
                    label: const Text('Add a new item to your budget'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Commonly forgotten items',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final suggestion in _forgottenBudgetItems)
                      ActionChip(
                        label: Text(suggestion.name),
                        onPressed:
                            _categories.any(
                              (category) =>
                                  category.name.trim().toLowerCase() ==
                                  suggestion.name.toLowerCase(),
                            )
                            ? null
                            : () =>
                                  unawaited(_addSuggestedCategory(suggestion)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          V2SectionCard(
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
                            'Set your monthly amounts',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Choose amounts that make sense for you. '
                            'Charges and Other are tracked without a budget.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: V2Palette.of(context).textMuted,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 130,
                      child: DropdownButtonFormField<String>(
                        initialValue: _currency,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Currency',
                          isDense: true,
                        ),
                        items: [
                          for (final currency in _currencyOptions)
                            DropdownMenuItem(
                              value: currency,
                              child: Text(currency),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _currency = value);
                          unawaited(_saveDraft());
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  "Don't worry about missing something. Anything not in your "
                  'budget shows up as unbudgeted, and you can add it later.',
                ),
                const SizedBox(height: 16),
                if (_categories.isEmpty)
                  const Text(
                    'Add one item above to start. You can fill in its amount later.',
                  )
                else
                  for (final category in budgetCategories)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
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
                                      category.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    if (category.isSaving)
                                      Text(
                                        'Set aside',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: V2Palette.of(
                                                context,
                                              ).textMuted,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove category',
                                onPressed: () => _removeCategory(category),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                            ],
                          ),
                          if (_isUnbudgeted(category))
                            const V2StatusChip(label: 'Tracked, not budgeted')
                          else
                            TextField(
                              controller:
                                  _amountControllers[_categoryKey(category)],
                              scrollPadding: EdgeInsets.only(
                                bottom:
                                    MediaQuery.viewInsetsOf(context).bottom +
                                    24,
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: _currency,
                                hintText: 'Amount',
                                isDense: true,
                              ),
                              onTap: () {
                                final controller =
                                    _amountControllers[_categoryKey(category)]!;
                                controller.selection = TextSelection(
                                  baseOffset: 0,
                                  extentOffset: controller.text.length,
                                );
                              },
                              focusNode:
                                  _amountFocusNodes[_categoryKey(category)],
                              onSubmitted: (_) {
                                final budgetable = budgetCategories
                                    .where((item) => !_isUnbudgeted(item))
                                    .toList();
                                final index = budgetable.indexOf(category);
                                if (index >= 0 &&
                                    index + 1 < budgetable.length) {
                                  FocusScope.of(context).requestFocus(
                                    _amountFocusNodes[_categoryKey(
                                      budgetable[index + 1],
                                    )],
                                  );
                                } else {
                                  FocusScope.of(context).unfocus();
                                }
                              },
                              onChanged: (_) {
                                setState(() => _error = null);
                                unawaited(_saveDraft());
                              },
                            ),
                        ],
                      ),
                    ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: V2Palette.of(context).surfaceLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final total = Text(
                        '$_currency ${(amountTotal / 100).toStringAsFixed(2)}',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      );
                      final label = Text(
                        'MONTHLY TOTAL',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                      );
                      return constraints.maxWidth < 280
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                label,
                                const SizedBox(height: 4),
                                total,
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(child: label),
                                total,
                              ],
                            );
                    },
                  ),
                ),
                if (!_canApplyFirstBudget)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _categories.isEmpty
                          ? 'Add one item above to start your budget.'
                          : 'Enter at least one amount above zero. Other lines can stay blank.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: V2Palette.of(context).textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool get _canApplyFirstBudget {
    if (_categories.isEmpty) return false;
    var hasPositiveAmount = false;
    for (final category in _categories) {
      if (_isUnbudgeted(category)) continue;
      final value = _amountControllers[_categoryKey(category)]?.text.trim();
      if (value == null || value.isEmpty) continue;
      final amount = parseMoneyInput(value);
      if (amount == null || amount < 0) return false;
      if (amount > 0) hasPositiveAmount = true;
    }
    return hasPositiveAmount;
  }

  bool get _hasCompleteBudgetAmounts {
    if (!_canApplyFirstBudget) return false;
    for (final category in _categories) {
      if (_isUnbudgeted(category)) continue;
      final value = _amountControllers[_categoryKey(category)]?.text.trim();
      if (value == null || value.isEmpty || parseMoneyInput(value) == null) {
        return false;
      }
    }
    return true;
  }

  void _removeCategory(SetupCategoryDraft category) {
    setState(() {
      _categories.remove(category);
      _error = null;
    });
    _syncAmountControllers();
    unawaited(_saveDraft());
  }

  Widget _gateBody() {
    return _OnboardingStepText(
      body: _importedCount == null
          ? _text('gate', 'body')
          : '$_importedCount transactions were added. ${_text('gate', 'body')}',
    );
  }

  Widget _doneBody() {
    return _OnboardingStepText(body: _text('done', 'body'));
  }

  @override
  Widget build(BuildContext context) {
    final step = _currentStep;
    final wantedBackdrop = switch (step.id) {
      'gate' => 'privacy',
      'done' => 'empty',
      _ => null,
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.backdrop.value != wantedBackdrop) {
        widget.backdrop.value = wantedBackdrop;
      }
    });
    final title = step.id == 'statement'
        ? _text('statement', 'title')
        : step.id == 'gate'
        ? _text('gate', 'title')
        : step.id == 'done'
        ? _text('done', 'title')
        : _text(_progress.migrated ? 'welcome_back' : 'welcome', 'title');
    final isFirstBudgetStep = const {
      'welcome',
      'spend',
      'budget',
    }.contains(step.id);
    final needsBudget = isFirstBudgetStep && !_progress.migrated;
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
          onPressed: _busy ? null : _continueWithoutSecureSetup,
          child: Text(_text('gate', 'acknowledge')),
        ),
      );
    } else if (needsBudget) {
      actions.add(
        FilledButton(
          onPressed: _busy || !_hasCompleteBudgetAmounts ? null : _advance,
          child: const Text('Create my budget'),
        ),
      );
      actions.add(
        TextButton(
          onPressed: _busy || !_canApplyFirstBudget ? null : _advance,
          child: const Text("I'll finish this later"),
        ),
      );
    } else {
      actions.add(
        FilledButton(
          onPressed: _busy ? null : _advance,
          child: Text(
            step.id == 'welcome'
                ? _text('welcome_back', 'continue')
                : _text('done', 'continue'),
          ),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scaffold = V2StepScaffold(
                title: title,
                stepNumber: needsBudget ? 0 : step.stepNumber,
                stepCount: needsBudget ? 0 : step.stepCount,
                actions: actions,
                child: _stepBody(),
              );
              if (constraints.maxHeight >= 560) {
                return scaffold;
              }
              return SingleChildScrollView(
                child: SizedBox(
                  height: constraints.maxHeight + 64,
                  child: scaffold,
                ),
              );
            },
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

class _OnboardingStepText extends StatelessWidget {
  const _OnboardingStepText({required this.body});

  final String body;

  static const double _maxTextWidth = 460;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = V2Palette.of(context);
    final split = body.indexOf('. ');
    final lead = split == -1 ? body : body.substring(0, split + 1);
    final rest = split == -1 ? '' : body.substring(split + 2);

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxTextWidth),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lead,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (rest.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  rest,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: palette.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingBackdrop extends StatelessWidget {
  const _OnboardingBackdrop({required this.illustration});

  final ValueListenable<String?> illustration;

  static const double _privacyAspect = 1376 / 768;
  static const double _emptyAspect = 525 / 768;
  static const double _compactBreakpoint = 700;
  static const double _compactWidthFactor = 1.15;
  static const double _compactBottomBleed = 0.08;
  static const double _compactMaxHeightFraction = 0.5;
  static const double _wideWidthFactor = 0.52;
  static const double _wideMinWidth = 480;
  static const double _wideMaxWidth = 1100;
  static const double _wideMaxHeightFraction = 0.68;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ValueListenableBuilder<String?>(
          valueListenable: illustration,
          builder: (context, name, _) {
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: name == null
                  ? const SizedBox.expand(key: ValueKey('none'))
                  : SizedBox.expand(
                      key: ValueKey(name),
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            _art(name, constraints.biggest),
                      ),
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _art(String name, Size screen) {
    final width = screen.width;
    final height = screen.height;
    final compact = width < _compactBreakpoint;
    final isEmptyIllustration = name == 'empty';
    final aspect = isEmptyIllustration ? _emptyAspect : _privacyAspect;

    late double artWidth;
    late double artHeight;
    if (compact) {
      artWidth = width * _compactWidthFactor;
      artHeight = artWidth / aspect;
      final maxHeight =
          height * (isEmptyIllustration ? 0.62 : _compactMaxHeightFraction);
      if (artHeight > maxHeight) {
        artHeight = maxHeight;
        artWidth = artHeight * aspect;
      }
    } else {
      artWidth = (width * _wideWidthFactor)
          .clamp(_wideMinWidth, _wideMaxWidth)
          .toDouble();
      artHeight = artWidth / aspect;
      final maxHeight =
          height * (isEmptyIllustration ? 0.82 : _wideMaxHeightFraction);
      if (artHeight > maxHeight) {
        artHeight = maxHeight;
        artWidth = artHeight * aspect;
      }
    }

    final overflowsRight = compact && artWidth >= width;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned(
          left: isEmptyIllustration
              ? (width - artWidth) / 2
              : overflowsRight
              ? 0
              : null,
          right: isEmptyIllustration
              ? null
              : overflowsRight
              ? null
              : 0,
          bottom: compact ? -artHeight * _compactBottomBleed : 0,
          width: artWidth,
          height: artHeight,
          child: V2Illustration(name: name),
        ),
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

class _OnboardingHero extends StatelessWidget {
  const _OnboardingHero({required this.title, required this.body, this.mascot});

  final String title;
  final String body;
  final Widget? mascot;

  // Tunables. Adjust by eye.
  static const double _compactBreakpoint = 560;
  static const double _artAspect = 0.40; // width / height of the cropped PNG
  static const double _heightFactor =
      0.38; // hero height as a fraction of width
  static const double _minHeroHeight = 220;
  static const double _maxHeroHeight = 420;
  static const double _artOverscale =
      1.30; // art height vs hero height (bottom bleed)
  static const double _topInset = 14; // keeps the head clear of the top edge
  static const double _rightBleedFactor =
      0.04; // fraction of art height pushed off the right
  static const double _compactOpacity = 0.35;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final theme = Theme.of(context);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.1,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          body,
          style: theme.textTheme.bodyLarge?.copyWith(color: palette.textMuted),
        ),
      ],
    );

    return Container(
      clipBehavior:
          Clip.antiAlias, // trims the art's overflow to the rounded card
      decoration: BoxDecoration(
        color: palette.surfaceLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (mascot == null) {
            return Padding(padding: const EdgeInsets.all(24), child: content);
          }

          final w = constraints.maxWidth;
          final compact = w < _compactBreakpoint;

          final heroH = (w * _heightFactor).clamp(
            _minHeroHeight,
            _maxHeroHeight,
          );
          final artH = heroH * _artOverscale;
          final artW = artH * _artAspect;
          final rightBleed = artH * _rightBleedFactor;

          // Wide: keep text clear of the art. Compact: text uses full width.
          final textRightPad = compact ? 24.0 : (artW - rightBleed) + 24;

          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: heroH),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: _topInset,
                  right: -rightBleed,
                  height: artH,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: compact ? _compactOpacity : 1.0,
                        child: mascot!,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(24, 24, textRightPad, 24),
                  child: Align(alignment: Alignment.centerLeft, child: content),
                ),
              ],
            ),
          );
        },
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

int _compareCategoryNames(String first, String second) {
  final normalized = first.toLowerCase().compareTo(second.toLowerCase());
  return normalized != 0 ? normalized : first.compareTo(second);
}
