import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:budget_audit/v2/app/v2_format.dart';
import 'package:budget_audit/v2/app/v2_store.dart';
import 'package:budget_audit/v2/design/components/v2_components.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:budget_audit/v2/features/home/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);

  testWidgets('first-run card renders at narrow, wide, and short sizes', (
    tester,
  ) async {
    for (final (width, height) in [
      (360.0, 900.0),
      (1280.0, 900.0),
      (360.0, 480.0),
    ]) {
      tester.view
        ..physicalSize = Size(width, height)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = _TestV2Store(
        AppDatabase(),
        _snapshotFor(DateTime.now(), noTransactions: true),
      );
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: V2Theme.light(),
            home: V2HomePage(store: store),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text("Let's find out where your money goes"),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (widget) => widget is V2Illustration && widget.name == 'moving-in',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await store.close();
      }
    }
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('home dashboard layout works at $width dp', (tester) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final store = _TestV2Store(AppDatabase(), _snapshotFor(now));
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: V2Theme.light(),
            home: V2HomePage(store: store),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Previous month'), findsOneWidget);
        expect(find.text('See full analysis'), findsOneWidget);
        
        expect(
          find.descendant(
            of: find.widgetWithText(FilledButton, 'Add statement'),
            matching: find.byIcon(Icons.add),
          ),
          findsOneWidget,
        );
        expect(find.byType(V2StatTile), findsNWidgets(3));
        for (var index = 0; index < 3; index++) {
          expect(tester.getSize(find.byType(V2StatTile).at(index)).height, 188);
        }
        expect(tester.takeException(), null);

        final previousMonth = DateTime.utc(now.year, now.month - 1);
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        expect(find.text(v2MonthName(previousMonth)), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await store.close();
      }
    });
  }
}

V2Snapshot _snapshotFor(DateTime now, {bool noTransactions = false}) {
  final start = DateTime.utc(now.year, now.month);
  final end = DateTime.utc(
    now.year,
    now.month + 1,
  ).subtract(const Duration(milliseconds: 1));
  final date = DateTime.utc(now.year, now.month, now.day);
  return V2Snapshot(
    groups: const [],
    categories: const [],
    budgets: const [],
    vendorDefaults: const [],
    vendorMergeSuggestions: const [],
    activeBudget: null,
    activeBudgetLines: const [],
    report: Report(
      start: start,
      end: end,
      spentMinor: 12000,
      setAsideMinor: 0,
      budgetMinor: 0,
      remainingMinor: -12000,
      unbudgetedSpendMinor: 12000,
      categories: const [
        CategoryReport(
          category: ReportCategory(id: 'food', name: 'Food', isSaving: false),
          budgetMinor: 0,
          spentMinor: 12000,
          setAsideMinor: 0,
          remainingMinor: -12000,
        ),
      ],
    ),
    transactions: noTransactions
        ? const []
        : [
            ReportTransactionDetail(
              id: 'tx-1',
              date: date,
              categoryId: 'food',
              categoryName: 'Food',
              categoryArchived: false,
              vendorId: 'market',
              vendorName: 'Market',
              amountMinor: 12000,
              note: '',
            ),
          ],
    homeInsights: const [],
    analysisInsights: const [],
    comparisonsAvailable: false,
    trend: const [],
    monthlyTotals: const [],
    currencyCode: 'KES',
    generatedAt: now,
  );
}

class _TestV2Store extends V2Store {
  _TestV2Store(AppDatabase database, this.snapshot)
    : super(
        database,
        insightTemplates: const InsightTemplatePack(
          <InsightKind, Map<InsightCopyShape, List<InsightCopyVariant>>>{},
        ),
      );

  final V2Snapshot snapshot;

  @override
  Future<V2Snapshot> loadSnapshot({DateTime? at}) async => snapshot;
}
