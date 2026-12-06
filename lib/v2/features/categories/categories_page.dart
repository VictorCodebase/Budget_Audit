import 'package:ba_data/ba_data.dart';
import 'package:flutter/material.dart';

import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';
import '../shared/v2_snapshot_view.dart';

class V2CategoriesPage extends StatelessWidget {
  const V2CategoriesPage({required this.store, super.key});

  final V2Store store;

  @override
  Widget build(BuildContext context) {
    return V2PageFrame(
      title: 'Categories',
      child: V2SnapshotView(
        store: store,
        builder: (context, snapshot, reload) {
          return _CategoriesContent(
            store: store,
            snapshot: snapshot,
            reload: reload,
          );
        },
      ),
    );
  }
}

class _CategoriesContent extends StatelessWidget {
  const _CategoriesContent({
    required this.store,
    required this.snapshot,
    required this.reload,
  });

  final V2Store store;
  final V2Snapshot snapshot;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context) {
    final activeGroups = snapshot.groups
        .where((group) => group.archivedAt == null)
        .toList();
    final activeCategories = snapshot.categories
        .where((category) => category.archivedAt == null)
        .toList();
    final archived = snapshot.categories
        .where((category) => category.archivedAt != null)
        .toList();
    final groups = {for (final group in activeGroups) group.id: group};
    final budgetAmounts = {
      for (final line in snapshot.activeBudgetLines)
        line.categoryId: line.amountMinor,
    };
    final grouped = <String, List<Category>>{};
    for (final category in activeCategories) {
      grouped.putIfAbsent(category.groupId ?? '', () => []).add(category);
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: () => _createGroup(context, reload),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.create_new_folder_outlined),
                label: const Text('New group'),
              ),
              FilledButton.icon(
                onPressed: () => _editCategory(
                  context,
                  reload,
                  groups: activeGroups,
                  activeBudget: snapshot.activeBudget,
                  budgetAmountMinor: null,
                  currencyCode: snapshot.currencyCode,
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.add),
                label: const Text('New category'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final entry in grouped.entries) ...[
            if (groups[entry.key] case final group?) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      group.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Group actions',
                    onSelected: (action) {
                      if (action == 'rename') {
                        _editGroup(context, group, reload);
                      } else if (action == 'archive') {
                        _archiveGroup(context, group, reload);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'rename',
                        child: Text('Rename group'),
                      ),
                      PopupMenuItem(
                        value: 'archive',
                        child: Text('Archive group'),
                      ),
                    ],
                  ),
                ],
              ),
              V2DisclosureCard(
                title: 'Categories',
                summary: '${entry.value.length} categories',
                initiallyExpanded: true,
                child: _categoryRows(
                  context,
                  entry.value,
                  activeGroups,
                  snapshot.activeBudget,
                  budgetAmounts,
                  snapshot.currencyCode,
                  reload,
                ),
              ),
            ] else
              V2DisclosureCard(
                title: 'Ungrouped',
                summary: '${entry.value.length} categories',
                initiallyExpanded: true,
                child: _categoryRows(
                  context,
                  entry.value,
                  activeGroups,
                  snapshot.activeBudget,
                  budgetAmounts,
                  snapshot.currencyCode,
                  reload,
                ),
              ),
            const SizedBox(height: 12),
          ],
          if (activeCategories.isEmpty)
            V2EmptyState(
              title: 'Add your first category',
              message:
                  'Categories help show where your spending goes and what you set aside.',
              actionLabel: 'New category',
              onAction: () => _editCategory(
                context,
                reload,
                groups: activeGroups,
                activeBudget: snapshot.activeBudget,
                budgetAmountMinor: null,
                currencyCode: snapshot.currencyCode,
              ),
            ),
          if (archived.isNotEmpty)
            V2DisclosureCard(
              title: 'Archived (${archived.length})',
              child: Column(
                children: [
                  for (final category in archived)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(category.name),
                      subtitle: const Text('Archived category'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _categoryRows(
    BuildContext context,
    List<Category> categories,
    List<Group> groups,
    Budget? activeBudget,
    Map<String, int> budgetAmounts,
    String currencyCode,
    VoidCallback reload,
  ) {
    return Column(
      children: [
        for (final category in categories)
          _CategoryRow(
            category: category,
            onEdit: () => _editCategory(
              context,
              reload,
              category: category,
              groups: groups,
              activeBudget: activeBudget,
              budgetAmountMinor: budgetAmounts[category.id],
              currencyCode: currencyCode,
            ),
            onArchive: () => _archiveCategory(context, category, reload),
            onManualSaving: category.isSaving
                ? () => _addSaving(context, category, reload)
                : null,
          ),
      ],
    );
  }

  Future<void> _createGroup(BuildContext context, VoidCallback reload) async {
    final color = V2Palette.of(context).brand;
    final name = await V2ResponsiveModal.show<String>(
      context,
      child: _SimpleNameForm(
        title: 'New group',
        submitLabel: 'Create group',
        onSave: (value) => Navigator.pop(context, value),
      ),
    );
    if (name == null || !context.mounted) return;
    try {
      await store.saveGroup(name: name, color: colorToHex(color));
      if (!context.mounted) return;
      reload();
    } on StateError {
      if (context.mounted) {
        _showMessage(context, 'A group with that name already exists.');
      }
    } on ArgumentError {
      if (context.mounted) {
        _showMessage(context, 'Enter a name for this group.');
      }
    }
  }

  Future<void> _editGroup(
    BuildContext context,
    Group group,
    VoidCallback reload,
  ) async {
    final name = await V2ResponsiveModal.show<String>(
      context,
      child: _SimpleNameForm(
        title: 'Rename group',
        initialName: group.name,
        submitLabel: 'Save group',
        onSave: (value) => Navigator.pop(context, value),
      ),
    );
    if (name == null || !context.mounted) return;
    try {
      await store.saveGroup(id: group.id, name: name, color: group.color);
      if (context.mounted) reload();
    } on StateError {
      if (context.mounted) {
        _showMessage(context, 'A group with that name already exists.');
      }
    } on ArgumentError {
      if (context.mounted) {
        _showMessage(context, 'Enter a name for this group.');
      }
    }
  }

  Future<void> _archiveGroup(
    BuildContext context,
    Group group,
    VoidCallback reload,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive this group?'),
        content: Text(
          'Categories in ${group.name} will remain in your records but no '
          'longer appear under an active group.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive group'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await store.archiveGroup(group.id);
    if (context.mounted) reload();
  }

  Future<void> _editCategory(
    BuildContext context,
    VoidCallback reload, {
    required List<Group> groups,
    required Budget? activeBudget,
    required int? budgetAmountMinor,
    required String currencyCode,
    Category? category,
  }) async {
    final saved = await V2ResponsiveModal.show<bool>(
      context,
      child: _CategoryEditor(
        store: store,
        category: category,
        groups: groups,
        activeBudget: activeBudget,
        budgetAmountMinor: budgetAmountMinor,
        currencyCode: currencyCode,
      ),
    );
    if (saved == true && context.mounted) reload();
  }

  Future<void> _archiveCategory(
    BuildContext context,
    Category category,
    VoidCallback reload,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive this category?'),
        content: Text(
          '${category.name} will no longer be available for new transactions. '
          'Past records stay in your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await store.archiveCategory(category.id);
      if (!context.mounted) return;
      reload();
    } on StateError {
      if (context.mounted) {
        _showMessage(context, 'This category could not be archived.');
      }
    }
  }

  Future<void> _addSaving(
    BuildContext context,
    Category category,
    VoidCallback reload,
  ) async {
    final saved = await V2ResponsiveModal.show<bool>(
      context,
      child: _ManualSavingForm(store: store, category: category),
    );
    if (saved == true && context.mounted) reload();
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.onEdit,
    required this.onArchive,
    this.onManualSaving,
  });

  final Category category;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback? onManualSaving;

  @override
  Widget build(BuildContext context) {
    final color = _colorFromHex(category.color) ?? V2Palette.of(context).brand;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(category.name)),
          if (category.isSaving) ...[
            V2StatusChip(
              label: 'Set aside',
              color: V2Palette.of(context).onTrack,
            ),
            const SizedBox(width: 8),
          ],
          PopupMenuButton<String>(
            tooltip: 'Category actions',
            onSelected: (value) {
              if (value == 'edit') onEdit();
              if (value == 'archive') onArchive();
              if (value == 'saving') onManualSaving?.call();
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'edit',
                child: Text('Rename or change group'),
              ),
              if (onManualSaving != null)
                const PopupMenuItem(
                  value: 'saving',
                  child: Text('Add Set aside'),
                ),
              const PopupMenuItem(value: 'archive', child: Text('Archive')),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryEditor extends StatefulWidget {
  const _CategoryEditor({
    required this.store,
    required this.groups,
    required this.activeBudget,
    required this.budgetAmountMinor,
    required this.currencyCode,
    this.category,
  });

  final V2Store store;
  final List<Group> groups;
  final Budget? activeBudget;
  final int? budgetAmountMinor;
  final String currencyCode;
  final Category? category;

  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.category?.name ?? '',
  );
  late final TextEditingController _budgetAmountController =
      TextEditingController(
        text: widget.budgetAmountMinor == null
            ? ''
            : (widget.budgetAmountMinor! / 100).toStringAsFixed(
                widget.budgetAmountMinor! % 100 == 0 ? 0 : 2,
              ),
      );
  late String? _groupId = widget.category?.groupId;
  late bool _isSaving = widget.category?.isSaving ?? false;
  late Color _color =
      _colorFromHex(widget.category?.color) ?? V2Palette.of(context).brandSoft;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _budgetAmountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final budgetText = _budgetAmountController.text.trim();
    final budgetAmount = budgetText.isEmpty
        ? null
        : parseMoneyInput(budgetText);
    if (widget.activeBudget != null &&
        budgetText.isNotEmpty &&
        budgetAmount == null) {
      setState(() => _error = 'Enter a valid budget amount.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.saveCategory(
        id: widget.category?.id,
        name: _nameController.text,
        color: colorToHex(_color),
        groupId: _groupId,
        isSaving: _isSaving,
        budgetId: widget.activeBudget?.id,
        budgetAmountMinor: widget.activeBudget == null ? null : budgetAmount,
      );
      if (mounted) Navigator.pop(context, true);
    } on StateError catch (error) {
      setState(() => _error = error.message);
    } on ArgumentError {
      setState(() => _error = 'Enter a name for this category.');
    } on Exception {
      setState(
        () => _error = 'The category or budget amount could not be saved.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.category == null ? 'New category' : 'Edit category',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Category name'),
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
          if (widget.activeBudget != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _budgetAmountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText:
                    '${widget.activeBudget!.name} amount (${widget.currencyCode})',
                helperText:
                    'Leave blank to remove this category from the budget.',
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text('Colour', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final swatch in V2Palette.categorySwatches)
                InkWell(
                  onTap: () => setState(() => _color = swatch),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _color.toARGB32() == swatch.toARGB32()
                            ? V2Palette.of(context).text
                            : swatch,
                        width: 2,
                      ),
                    ),
                    child: _color.toARGB32() == swatch.toARGB32()
                        ? const Icon(Icons.check, size: 18)
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text("This is money I'm setting aside"),
            value: _isSaving,
            onChanged: (value) => setState(() => _isSaving = value),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: V2Palette.of(context).over),
              ),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save category'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ManualSavingForm extends StatefulWidget {
  const _ManualSavingForm({required this.store, required this.category});

  final V2Store store;
  final Category category;

  @override
  State<_ManualSavingForm> createState() => _ManualSavingFormState();
}

class _ManualSavingFormState extends State<_ManualSavingForm> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  DateTime _date = DateTime.now();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseMoneyInput(_amountController.text);
    if (amount == null || amount == 0) {
      setState(() => _error = 'Enter an amount above zero.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.addManualSaving(
        categoryId: widget.category.id,
        amountMinor: amount,
        date: _date,
        note: _noteController.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on StateError {
      setState(() => _error = 'Choose an active Set aside category.');
    } on ArgumentError {
      setState(() => _error = 'Enter a valid amount above zero.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Add Set aside', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(widget.category.name),
        const SizedBox(height: 16),
        TextField(
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Amount'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _noteController,
          decoration: const InputDecoration(labelText: 'Note (optional)'),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (date != null) setState(() => _date = date);
            },
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text('${_date.year}-${_date.month}-${_date.day}'),
          ),
        ),
        if (_error != null)
          Text(_error!, style: TextStyle(color: V2Palette.of(context).over)),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save Set aside'),
          ),
        ),
      ],
    );
  }
}

class _SimpleNameForm extends StatefulWidget {
  const _SimpleNameForm({
    required this.title,
    required this.submitLabel,
    required this.onSave,
    this.initialName = '',
  });

  final String title;
  final String submitLabel;
  final String initialName;
  final ValueChanged<String> onSave;

  @override
  State<_SimpleNameForm> createState() => _SimpleNameFormState();
}

class _SimpleNameFormState extends State<_SimpleNameForm> {
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: widget.onSave,
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: () => widget.onSave(_controller.text),
            child: Text(widget.submitLabel),
          ),
        ),
      ],
    );
  }
}

Color? _colorFromHex(String? value) {
  if (value == null || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value)) {
    return null;
  }
  return Color(int.parse('FF${value.substring(1)}', radix: 16));
}
