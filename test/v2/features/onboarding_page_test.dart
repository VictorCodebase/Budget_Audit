import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:budget_audit/v2/app/v2_store.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:budget_audit/v2/features/home/home_page.dart';
import 'package:budget_audit/v2/features/onboarding/onboarding_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);

  testWidgets('a partial budget can continue and is available on Home', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1
      ..viewInsets = FakeViewPadding.zero;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final store = V2Store(
      AppDatabase(),
      insightTemplates: const InsightTemplatePack(
        <InsightKind, Map<InsightCopyShape, List<InsightCopyVariant>>>{},
      ),
    );
    addTearDown(store.close);
    final router = GoRouter(
      initialLocation: '/onboarding',
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (context, state) =>
              Scaffold(body: V2OnboardingPage(store: store)),
        ),
        GoRoute(
          path: '/home',
          builder: (context, state) => Scaffold(body: V2HomePage(store: store)),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(theme: V2Theme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        "Don't worry about missing something. Anything not in your budget "
        'shows up as unbudgeted, and you can add it later.',
      ),
      findsOneWidget,
    );
    final amountField = find
        .byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.hintText == 'Amount',
        )
        .first;
    await tester.ensureVisible(amountField);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    await tester.ensureVisible(amountField);
    await tester.enterText(amountField, '100');
    await tester.pumpAndSettle();

    expect(find.text("I'll finish this later"), findsOneWidget);
    await tester.ensureVisible(find.text("I'll finish this later"));
    await tester.tap(find.text("I'll finish this later"));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();

    expect(find.text('Want to add a statement now?'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Your data stays with you'), findsOneWidget);
    await tester.tap(find.text('Sounds good'));
    await tester.pumpAndSettle();
    expect(find.text("You're all set."), findsOneWidget);
    await tester.tap(find.text('Go to Home'));
    await tester.pumpAndSettle();

    expect(find.text('View my budget first'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
