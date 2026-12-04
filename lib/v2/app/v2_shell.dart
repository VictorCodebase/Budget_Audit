import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/tokens/v2_theme.dart';

class V2Shell extends StatefulWidget {
  const V2Shell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  State<V2Shell> createState() => _V2ShellState();
}

class _V2ShellState extends State<V2Shell> {
  bool _sidebarCollapsed = false;
  bool _brandHovered = false;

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
      (destination) => destination.path == widget.location,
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
          if (wide) _sidebar(context, palette),
          Expanded(child: widget.child),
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

  Widget _sidebar(BuildContext context, V2Palette palette) {
    final collapsed = _sidebarCollapsed;
    return Container(
      width: collapsed ? 88 : 256,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(
          right: BorderSide(color: palette.outline.withValues(alpha: 0.12)),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            _brandHeader(context, palette, collapsed),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 4),
                children: [
                  for (var index = 0; index < destinations.length - 1; index++)
                    _destinationButton(context, palette, index, collapsed),
                ],
              ),
            ),
            _destinationButton(
              context,
              palette,
              destinations.length - 1,
              collapsed,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                collapsed ? 4 : 20,
                14,
                collapsed ? 4 : 20,
                10,
              ),
              child: Tooltip(
                message: '(c) VictorCodebase',
                child: InkWell(
                  onTap: () async {
                    final Uri url = Uri.parse(
                      'https://victorcodebase-remote.vercel.app/',
                    ); // 2. Set your URL
                    if (!await launchUrl(
                      url,
                      mode: LaunchMode.externalApplication,
                    )) {
                      // Optional: Handle error if the URL fails to open
                      debugPrint('Could not launch $url');
                    }
                  },
                  // Optional: removes the default gray hover/splash box if you only want clean text
                  hoverColor: Colors.transparent,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  child: Text(
                    collapsed ? '(c)' : '(c) VictorCodebase',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: palette.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _brandHeader(BuildContext context, V2Palette palette, bool collapsed) {
    if (collapsed) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 8, 18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            MouseRegion(
              onEnter: (_) => setState(() => _brandHovered = true),
              onExit: (_) => setState(() => _brandHovered = false),
              child: Tooltip(
                message: 'Expand sidebar',
                child: InkWell(
                  key: const ValueKey('sidebar-logo-expand'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _sidebarCollapsed = false),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const V2BrandMark(size: 36),
                        IgnorePointer(
                          child: AnimatedOpacity(
                            key: const ValueKey('sidebar-logo-expand-overlay'),
                            opacity: _brandHovered ? 1 : 0,
                            duration: const Duration(milliseconds: 140),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: palette.text.withValues(alpha: 0.62),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.keyboard_double_arrow_right,
                                color: palette.surface,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Tooltip(
              message: 'Expand sidebar',
              child: InkWell(
                key: const ValueKey('sidebar-expand-hint'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => _sidebarCollapsed = false),
                child: const SizedBox(
                  width: 24,
                  height: 36,
                  child: Center(
                    child: Icon(Icons.keyboard_double_arrow_right, size: 18),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 8, 20),
      child: OverflowBar(
        alignment: MainAxisAlignment.start,
        spacing: 8,
        overflowSpacing: 8,
        children: [
          const V2BrandMark(size: 36),
          SizedBox(
            width: 112,
            child: Text(
              'Budget Audit',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: palette.textMuted,
              ),
            ),
          ),
          Tooltip(
            message: 'Collapse sidebar',
            child: InkWell(
              key: const ValueKey('sidebar-collapse'),
              borderRadius: BorderRadius.circular(20),
              onTap: () => setState(() => _sidebarCollapsed = true),
              child: const SizedBox(
                width: 36,
                height: 40,
                child: Center(child: Icon(Icons.keyboard_double_arrow_left)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _destinationButton(
    BuildContext context,
    V2Palette palette,
    int index,
    bool collapsed,
  ) {
    final destination = destinations[index];
    final selected = index == _selectedIndex;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: collapsed ? 10 : 12,
        vertical: 3,
      ),
      child: Tooltip(
        message: destination.label,
        child: Material(
          color: selected
              ? palette.brand.withValues(alpha: 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: ValueKey('sidebar-destination-${destination.path}'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => _go(context, index),
            child: SizedBox(
              height: 48,
              child: Row(
                mainAxisAlignment: collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  if (!collapsed) const SizedBox(width: 12),
                  Icon(
                    destination.icon,
                    key: ValueKey('sidebar-icon-${destination.path}'),
                    color: selected ? palette.brand : palette.textMuted,
                  ),
                  if (!collapsed) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        destination.label,
                        key: ValueKey('sidebar-label-${destination.path}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: selected ? palette.text : palette.textMuted,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                  if (!collapsed) const SizedBox(width: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class V2BrandMark extends StatelessWidget {
  const V2BrandMark({this.size = 40, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return Container(
      width: size,
      height: size,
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
