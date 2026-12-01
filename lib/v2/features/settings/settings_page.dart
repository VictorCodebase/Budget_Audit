import 'package:ba_data/ba_data.dart';
import 'package:flutter/material.dart';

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
                          onChanged: (categoryId) async {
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
                                _message(
                                  context,
                                  'That category is no longer available.',
                                );
                              }
                            }
                          },
                          onRemove: () async {
                            await store.removeVendorDefault(vendor.vendorId);
                            if (!context.mounted) return;
                            reload();
                          },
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
    final savedCategory = allCategories
        .where((category) => category.id == vendor.categoryId)
        .firstOrNull;
    final options = [
      if (savedCategory != null && savedCategory.archivedAt != null)
        savedCategory,
      ...categories.where((category) => category.id != savedCategory?.id),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          final dropdown = DropdownButtonFormField<String>(
            initialValue: vendor.categoryId,
            decoration: const InputDecoration(labelText: 'Usual category'),
            items: [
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
