import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/theme_provider.dart';
import '../../core/theme/app_theme.dart';
import '../features/analysis/analysis_page.dart';
import '../features/budget/budget_page.dart';
import '../features/categories/categories_page.dart';
import '../features/home/home_page.dart';
import '../features/import/import_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/settings/settings_page.dart';
import '../features/transactions/transactions_page.dart';
import '../design/components/v2_components.dart';
import '../design/gallery/v2_component_gallery.dart';
import '../design/tokens/v2_theme.dart';
import 'v2_shell.dart';
import 'v2_store.dart';

class V2Application extends StatefulWidget {
  const V2Application({super.key, this.store});

  final V2Store? store;

  @override
  State<V2Application> createState() => _V2ApplicationState();
}

ThemeData _v2DarkTheme(ThemeProvider provider) =>
    provider.themeVariant == AppThemeVariant.charcoal
    ? V2Theme.charcoal()
    : V2Theme.dark();

class _V2ApplicationState extends State<V2Application> {
  late Future<V2Store> _storeFuture;
  late final ThemeProvider _themeProvider;

  @override
  void initState() {
    super.initState();
    _themeProvider = ThemeProvider();
    _storeFuture = widget.store == null
        ? V2Store.open()
        : Future.value(widget.store!);
  }

  @override
  void dispose() {
    _themeProvider.dispose();
    super.dispose();
  }

  void _retry() {
    setState(() {
      _storeFuture = V2Store.open();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _themeProvider,
      child: FutureBuilder<V2Store>(
        future: _storeFuture,
        builder: (context, snapshot) {
          final themeMode = context.watch<ThemeProvider>().themeMode;
          final themeProvider = context.watch<ThemeProvider>();
          final store = snapshot.data;
          if (snapshot.hasError) {
            return MaterialApp(
              theme: V2Theme.light(),
              darkTheme: _v2DarkTheme(themeProvider),
              themeMode: themeMode,
              home: Scaffold(
                body: V2ErrorState(
                  message: 'Your local data could not be opened.',
                  onRetry: _retry,
                ),
              ),
            );
          }
          if (store == null) {
            return MaterialApp(
              theme: V2Theme.light(),
              darkTheme: _v2DarkTheme(themeProvider),
              themeMode: themeMode,
              home: const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              ),
            );
          }
          return _SetupRouter(store: store);
        },
      ),
    );
  }
}

class _SetupRouter extends StatefulWidget {
  const _SetupRouter({required this.store});

  final V2Store store;

  @override
  State<_SetupRouter> createState() => _SetupRouterState();
}

class _SetupRouterState extends State<_SetupRouter> {
  late Future<bool> _needsSetup;

  @override
  void initState() {
    super.initState();
    _needsSetup = _readSetupState();
  }

  Future<bool> _readSetupState() async {
    final progress = await widget.store.setup.loadProgress();
    return progress?.complete != true;
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeProvider>().themeMode;
    final themeProvider = context.watch<ThemeProvider>();
    return FutureBuilder<bool>(
      future: _needsSetup,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return MaterialApp(
            theme: V2Theme.light(),
            darkTheme: _v2DarkTheme(themeProvider),
            themeMode: themeMode,
            home: Scaffold(
              body: V2ErrorState(
                message: 'Your setup progress could not be read.',
                onRetry: () => setState(() {
                  _needsSetup = _readSetupState();
                }),
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return MaterialApp(
            theme: V2Theme.light(),
            darkTheme: _v2DarkTheme(themeProvider),
            themeMode: themeMode,
            home: const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return _V2RouterApp(
          store: widget.store,
          needsSetup: snapshot.requireData,
        );
      },
    );
  }
}

class _V2RouterApp extends StatefulWidget {
  const _V2RouterApp({required this.store, required this.needsSetup});

  final V2Store store;
  final bool needsSetup;

  @override
  State<_V2RouterApp> createState() => _V2RouterAppState();
}

class _V2RouterAppState extends State<_V2RouterApp> {
  late final GoRouter _router = GoRouter(
    initialLocation: widget.needsSetup ? '/onboarding' : '/home',
    redirect: (context, state) async {
      final progress = await widget.store.setup.loadProgress();
      final needsSetup = progress?.complete != true;
      if (needsSetup && state.uri.path != '/onboarding') {
        return '/onboarding';
      }
      if (!needsSetup && state.uri.path == '/onboarding') return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => V2OnboardingPage(store: widget.store),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            V2Shell(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => V2HomePage(store: widget.store),
          ),
          GoRoute(
            path: '/import',
            builder: (context, state) => V2ImportPage(store: widget.store),
          ),
          GoRoute(
            path: '/budget',
            builder: (context, state) => V2BudgetPage(store: widget.store),
          ),
          GoRoute(
            path: '/categories',
            builder: (context, state) => V2CategoriesPage(store: widget.store),
          ),
          GoRoute(
            path: '/analysis',
            builder: (context, state) => V2AnalysisPage(store: widget.store),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => V2SettingsPage(store: widget.store),
          ),
          GoRoute(
            path: '/transactions',
            builder: (context, state) => V2TransactionsPage(
              store: widget.store,
              categoryId: state.uri.queryParameters['category'],
              vendorId: state.uri.queryParameters['vendor'],
              period: state.uri.queryParameters['period'],
              unbudgetedOnly: state.uri.queryParameters['unbudgeted'] == 'true',
            ),
          ),
          if (kDebugMode)
            GoRoute(
              path: '/__debug/components',
              builder: (context, state) => const V2ComponentGalleryPage(),
            ),
        ],
      ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeProvider>().themeMode;
    final themeProvider = context.watch<ThemeProvider>();
    return MaterialApp.router(
      title: 'Budget Audit',
      theme: V2Theme.light(),
      darkTheme: _v2DarkTheme(themeProvider),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}
