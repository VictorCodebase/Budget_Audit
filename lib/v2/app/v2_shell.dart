import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design/tokens/v2_theme.dart';

class V2Shell extends StatelessWidget {
  const V2Shell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  static const destinations = <_Destination>[
    _Destination('Home', '/home', Icons.home_outlined),
    _Destination('Import', '/import', Icons.file_upload_outlined),
    _Destination('Budget', '/budget', Icons.account_balance_wallet_outlined),
    _Destination('Categories', '/categories', Icons.label_outline),
    _Destination('Analysis', '/analysis', Icons.query_stats),
    _Destination('Settings', '/settings', Icons.settings_outlined),
  ];

  int get _selectedIndex {
    final index = destinations.indexWhere(
      (destination) => destination.path == location,
    );
    return index < 0 ? 0 : index;
  }

  void _go(BuildContext context, int index) {
    context.go(destinations[index].path);
  }

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 840;
    return Scaffold(
      body: Row(
        children: [
          if (wide)
            SizedBox(
              width: 240,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.surface,
                  border: Border(
                    right: BorderSide(
                      color: palette.outline.withValues(alpha: 0.12),
                    ),
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 24, 20, 20),
                        child: Row(
                          children: [
                            V2BrandMark(),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Budget Audit',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: NavigationRail(
                          selectedIndex: _selectedIndex,
                          onDestinationSelected: (index) => _go(context, index),
                          labelType: NavigationRailLabelType.all,
                          minWidth: 240,
                          backgroundColor: palette.surface,
                          destinations: [
                            for (final destination in destinations)
                              NavigationRailDestination(
                                icon: Icon(destination.icon),
                                selectedIcon: Icon(destination.icon),
                                label: Text(destination.label),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) => _go(context, index),
              destinations: [
                for (final destination in destinations)
                  NavigationDestination(
                    icon: Icon(destination.icon),
                    selectedIcon: Icon(destination.icon),
                    label: destination.label,
                  ),
              ],
            ),
    );
  }
}

class V2BrandMark extends StatelessWidget {
  const V2BrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: palette.surfaceLow,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/images/logo-update.png',
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) =>
            Icon(Icons.auto_stories_outlined, color: palette.brand),
      ),
    );
  }
}

class _Destination {
  const _Destination(this.label, this.path, this.icon);

  final String label;
  final String path;
  final IconData icon;
}
