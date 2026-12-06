import 'package:ba_data/ba_data.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/theme_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../app/v2_format.dart';
import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';
import '../../design/tokens/v2_theme.dart';
import '../shared/v2_snapshot_view.dart';

class V2SettingsPage extends StatelessWidget {
  const V2SettingsPage({required this.store, super.key});

  final V2Store store;

  @override
  Widget build(BuildContext context) {
    return V2PageFrame(
      title: 'Settings',
      child: V2SnapshotView(
        store: store,
        builder: (context, snapshot, reload) =>
            _SettingsContent(store: store, snapshot: snapshot, reload: reload),
      ),
    );
  }
}

class _SettingsContent extends StatelessWidget {
  const _SettingsContent({
    required this.store,
    required this.snapshot,
    required this.reload,
  });

  final V2Store store;
  final V2Snapshot snapshot;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final archivedCategories = snapshot.categories
        .where((category) => category.archivedAt != null)
        .toList();
    final archivedBudgets = snapshot.budgets
        .where((budget) => budget.archivedAt != null)
        .toList();
    final activeCategories = snapshot.categories
        .where((category) => category.archivedAt == null)
        .toList();
    final currencies = {
      snapshot.currencyCode,
      'KES',
      'USD',
      'EUR',
      'UGX',
      'TZS',
    }.toList()..sort();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V2SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Appearance',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AppThemeVariant>(
                  key: ValueKey(themeProvider.themeVariant),
                  initialValue: themeProvider.themeVariant,
                  decoration: const InputDecoration(labelText: 'Theme'),
                  items: [
                    for (final variant in AppThemeVariant.values)
                      DropdownMenuItem(
                        value: variant,
                        child: Text(switch (variant) {
                          AppThemeVariant.light => 'Light',
                          AppThemeVariant.dark => 'Dark',
                          AppThemeVariant.charcoal => 'Charcoal',
                        }),
                      ),
                  ],
                  onChanged: (variant) async {
                    if (variant == null) return;
                    try {
                      await themeProvider.setThemeVariant(variant);
                    } on Exception catch (error, stackTrace) {
                      _reportSettingsError(
                        error,
                        stackTrace,
                        'save the appearance setting',
                      );
                      if (context.mounted) {
                        _message(
                          context,
                          'The appearance setting could not be saved.',
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          V2SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Currency', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: snapshot.currencyCode,
                  decoration: const InputDecoration(
                    labelText: 'Display currency',
                  ),
                  items: [
                    for (final currency in currencies)
                      DropdownMenuItem(value: currency, child: Text(currency)),
                  ],
                  onChanged: (value) async {
                    if (value == null) return;
                    try {
                      await store.setCurrencyCode(value);
                      if (!context.mounted) return;
                      reload();
                    } on ArgumentError {
                      if (context.mounted) {
                        _message(
                          context,
                          'Choose a valid three-letter currency.',
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          V2DisclosureCard(
            title: 'Similar vendors',
            summary: '${snapshot.vendorMergeSuggestions.length} suggestions',
            initiallyExpanded: snapshot.vendorMergeSuggestions.isNotEmpty,
            child: snapshot.vendorMergeSuggestions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      "I'll suggest close vendor names here. Nothing is grouped unless you choose it.",
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: V2Palette.of(context).textMuted,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final suggestion in snapshot.vendorMergeSuggestions)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                suggestion.sourceName,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text('Could be ${suggestion.targetName}'),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () => _mergeVendors(
                                    context,
                                    suggestion,
                                    reload,
                                  ),
                                  child: const Text('Group'),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          V2DisclosureCard(
            title: "Vendors I've learned",
            summary: '${snapshot.vendorDefaults.length} saved categories',
            initiallyExpanded: true,
            child: snapshot.vendorDefaults.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      "When you sort an imported vendor, I'll remember its usual category.",
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: V2Palette.of(context).textMuted,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final vendor in snapshot.vendorDefaults)
                        _VendorDefaultRow(
                          vendor: vendor,
                          categories: activeCategories,
                          allCategories: snapshot.categories,
                          onChanged: (categoryId) => _changeVendorCategory(
                            context,
                            vendor,
                            categoryId,
                            reload,
                          ),
                          onRemove: () =>
                              _removeVendorDefault(context, vendor, reload),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          V2DisclosureCard(
            title: 'Archived budgets and categories',
            summary:
                '${archivedBudgets.length} budgets · ${archivedCategories.length} categories',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Budgets', style: Theme.of(context).textTheme.titleMedium),
                if (archivedBudgets.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No archived budgets.'),
                  )
                else
                  for (final budget in archivedBudgets)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(budget.name),
                      subtitle: Text(
                        v2MonthName(
                          DateTime.fromMillisecondsSinceEpoch(
                            budget.effectiveFrom,
                            isUtc: true,
                          ),
                        ),
                      ),
                    ),
                const Divider(height: 24),
                Text(
                  'Categories',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (archivedCategories.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No archived categories.'),
                  )
                else
                  for (final category in archivedCategories)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(category.name),
                      subtitle: Text(
                        category.isSaving ? 'Set aside · Archived' : 'Archived',
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const V2DisclosureCard(
            title: 'About',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Budget Audit'),
                SizedBox(height: 8),
                Text(
                  'Your records are saved on this device. Security and device '
                  'controls will appear here in a future update.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _message(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _changeVendorCategory(
    BuildContext context,
    VendorDefaultView vendor,
    String? categoryId,
    VoidCallback reload,
  ) async {
    if (categoryId == null) return;
    try {
      await store.setVendorDefault(
        vendorId: vendor.vendorId,
        categoryId: categoryId,
      );
      if (!context.mounted) return;
      reload();
    } on StateError {
      if (context.mounted) {
        _message(context, 'That category is no longer available.');
      }
    } on Exception catch (error, stackTrace) {
      _reportSettingsError(error, stackTrace, 'update a vendor category');
      if (context.mounted) {
        _message(
          context,
          'The vendor category could not be updated. Try again.',
        );
      }
    }
  }

  Future<void> _removeVendorDefault(
    BuildContext context,
    VendorDefaultView vendor,
    VoidCallback reload,
  ) async {
    try {
      await store.removeVendorDefault(vendor.vendorId);
      if (!context.mounted) return;
      reload();
    } on StateError {
      if (context.mounted) {
        _message(context, 'That learned vendor is no longer available.');
      }
    } on Exception catch (error, stackTrace) {
      _reportSettingsError(error, stackTrace, 'remove a vendor default');
      if (context.mounted) {
        _message(
          context,
          'The learned vendor could not be removed. Try again.',
        );
      }
    }
  }

  Future<void> _mergeVendors(
    BuildContext context,
    VendorMergeSuggestion suggestion,
    VoidCallback reload,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Group these vendors?'),
        content: Text(
          'Move purchases from ${suggestion.sourceName} to '
          '${suggestion.targetName}? Future imports with either name will be '
          'grouped together. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Group vendors'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await store.mergeVendors(
        sourceVendorId: suggestion.sourceVendorId,
        targetVendorId: suggestion.targetVendorId,
      );
      if (!context.mounted) return;
      reload();
      _message(context, 'Vendors grouped.');
    } on StateError {
      if (context.mounted) {
        _message(context, 'One of these vendors is no longer available.');
      }
    } on Exception catch (error, stackTrace) {
      _reportSettingsError(error, stackTrace, 'group similar vendors');
      if (context.mounted) {
        _message(context, 'The vendors could not be grouped. Try again.');
      }
    }
  }

  void _reportSettingsError(
    Exception error,
    StackTrace stackTrace,
    String operation,
  ) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'settings',
        context: ErrorDescription('while trying to $operation'),
      ),
    );
  }
}

class _VendorDefaultRow extends StatelessWidget {
  const _VendorDefaultRow({
    required this.vendor,
    required this.categories,
    required this.allCategories,
    required this.onChanged,
    required this.onRemove,
  });

  final VendorDefaultView vendor;
  final List<Category> categories;
  final List<Category> allCategories;
  final ValueChanged<String?> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final categoriesById = <String, Category>{};
    for (final category in allCategories) {
      categoriesById.putIfAbsent(category.id, () => category);
    }
    final savedCategory = categoriesById[vendor.categoryId];
    final optionsById = <String, Category>{};
    for (final category in categories) {
      optionsById.putIfAbsent(category.id, () => category);
    }
    if (savedCategory != null && savedCategory.archivedAt != null) {
      optionsById.putIfAbsent(savedCategory.id, () => savedCategory);
    }
    final options = optionsById.values.toList();
    final savedCategoryIsUnavailable = !optionsById.containsKey(
      vendor.categoryId,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          final dropdown = DropdownButtonFormField<String>(
            key: ValueKey((vendor.vendorId, vendor.categoryId)),
            initialValue: vendor.categoryId,
            decoration: const InputDecoration(labelText: 'Usual category'),
            items: [
              if (savedCategoryIsUnavailable)
                DropdownMenuItem(
                  value: vendor.categoryId,
                  enabled: false,
                  child: Text('${vendor.categoryName} (unavailable)'),
                ),
              for (final category in options)
                DropdownMenuItem(
                  value: category.id,
                  enabled: category.archivedAt == null,
                  child: Text(
                    category.archivedAt == null
                        ? category.name
                        : '${category.name} (archived)',
                  ),
                ),
            ],
            onChanged: onChanged,
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        vendor.vendorName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove vendor default',
                      onPressed: onRemove,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                dropdown,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: Text(vendor.vendorName)),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: dropdown),
              IconButton(
                tooltip: 'Remove vendor default',
                onPressed: onRemove,
                icon: const Icon(Icons.close),
              ),
            ],
          );
        },
      ),
    );
  }
}
