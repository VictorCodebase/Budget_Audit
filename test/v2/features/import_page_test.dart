import 'dart:convert';
import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:budget_audit/v2/app/v2_store.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:budget_audit/v2/features/import/import_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);

  testWidgets('statement upload links to the statement guide', (tester) async {
    final store = V2Store(
      AppDatabase(),
      insightTemplates: const InsightTemplatePack(
        <InsightKind, Map<InsightCopyShape, List<InsightCopyVariant>>>{},
      ),
    );
    addTearDown(store.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [V2Palette.light]),
        home: Scaffold(body: V2ImportPage(store: store, embedded: true)),
      ),
    );
    for (
      var attempt = 0;
      attempt < 40 &&
          find
              .text("Where do I get my transaction's statement?")
              .evaluate()
              .isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      find.text("Where do I get my transaction's statement?"),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('read statement action stays above a narrow-screen keyboard', (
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

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [V2Palette.light]),
        home: Scaffold(body: V2ImportPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();

    final action = tester.getRect(find.text('Read statement'));
    expect(action.bottom, lessThanOrEqualTo(308));
    expect(tester.takeException(), isNull);
  });

  testWidgets('restores a saved statement review and its category assignment', (
    tester,
  ) async {
    final database = AppDatabase();
    late final V2Store store;
    await tester.runAsync(() async {
      store = V2Store(
        database,
        insightTemplates: InsightTemplatePack.decode(
          await File('assets/copy/insights.en.json').readAsString(),
        ),
      );
      await database
          .into(database.categories)
          .insert(
            CategoriesCompanion.insert(
              id: 'food',
              name: 'Food',
              isSaving: false,
              color: '#123456',
              updatedAt: 1,
            ),
          );
      await store.saveImportReviewDraft(
        jsonEncode({
          'version': 1,
          'institution': 'Generic CSV',
          'fileName': 'statement.csv',
          'rows': [
            {
              'ref': 'saved-transaction',
              'referenceRaw': 'SINGLE-REFERENCE',
              'date': DateTime.utc(2026, 1, 10).millisecondsSinceEpoch,
              'vendorRaw': 'Cafe',
              'amountMinor': 1250,
              'direction': 'debit',
              'balanceMinor': null,
            },
            {
              'ref': 'saved-transaction-2',
              'date': DateTime.utc(2026, 1, 11).millisecondsSinceEpoch,
              'vendorRaw': 'Cafe',
              'amountMinor': 500,
              'direction': 'debit',
              'balanceMinor': null,
            },
          ],
          'errors': <String>[],
          'vendorCategories': {'Cafe': 'food'},
          'transactionCategories': <String, String>{},
          'ignoredTransactions': <int>[],
          'transactionSplits': <String, List<Object>>{},
        }),
      );
    });

    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [V2Palette.light]),
          home: Scaffold(body: V2ImportPage(store: store, embedded: true)),
        ),
      );
      for (
        var attempt = 0;
        attempt < 40 && find.text('Review and sort').evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('Review and sort'), findsOneWidget);
      expect(find.text('Cafe'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Review saved on this device'), findsOneWidget);
      expect(find.text('Import 2 expenses'), findsOneWidget);
      expect(find.text('Categorise (0)'), findsOneWidget);
      expect(find.text('See all'), findsOneWidget);
      expect(find.textContaining('references'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(store.close);
    }
  });

  testWidgets('reference groups can be categorized independently', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1
      ..viewInsets = FakeViewPadding.zero;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final database = AppDatabase();
    late final V2Store store;
    await tester.runAsync(() async {
      store = V2Store(
        database,
        insightTemplates: const InsightTemplatePack(
          <InsightKind, Map<InsightCopyShape, List<InsightCopyVariant>>>{},
        ),
      );
      for (final (id, name) in [('food', 'Food'), ('transport', 'Transport')]) {
        await database
            .into(database.categories)
            .insert(
              CategoriesCompanion.insert(
                id: id,
                name: name,
                isSaving: false,
                color: '#123456',
                updatedAt: 1,
              ),
            );
      }
      await database
          .into(database.vendors)
          .insert(
            VendorsCompanion.insert(
              id: 'county',
              name: 'MERU COUNTY (440112)',
              updatedAt: 1,
            ),
          );
      await database
          .into(database.referenceDefaults)
          .insert(
            ReferenceDefaultsCompanion.insert(
              vendorId: 'county',
              referenceRaw: 'PARK-001',
              categoryId: 'transport',
              useCount: 1,
              lastUsed: 1,
              updatedAt: 1,
            ),
          );
      await store.saveImportReviewDraft(
        jsonEncode({
          'version': 1,
          'institution': 'M-PESA',
          'fileName': 'statement.pdf',
          'rows': [
            {
              'ref': 'receipt-1',
              'referenceRaw': 'PARK-001',
              'date': DateTime.utc(2026, 1, 10).millisecondsSinceEpoch,
              'vendorRaw':
                  'Pay Bill Online to 440112 - MERU COUNTY Acc. PARK-001',
              'amountMinor': 1250,
              'direction': 'debit',
              'balanceMinor': null,
            },
            {
              'ref': 'receipt-2',
              'referenceRaw': 'PARK-002',
              'date': DateTime.utc(2026, 1, 11).millisecondsSinceEpoch,
              'vendorRaw':
                  'Pay Bill Online to 440112 - MERU COUNTY Acc. PARK-002',
              'amountMinor': 1500,
              'direction': 'debit',
              'balanceMinor': null,
            },
          ],
          'errors': <String>[],
          'vendorCategories': {'MERU COUNTY (440112)': 'food'},
          'transactionCategories': <String, String>{},
          'ignoredTransactions': <int>[],
          'transactionSplits': <String, List<Object>>{},
        }),
      );
    });
    addTearDown(store.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [V2Palette.light]),
        home: Scaffold(body: V2ImportPage(store: store, embedded: true)),
      ),
    );
    for (
      var attempt = 0;
      attempt < 40 && find.text('Review and sort').evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Review and sort'), findsOneWidget);
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('MERU COUNTY'), findsOneWidget);
    expect(find.text('2 references'), findsOneWidget);
    expect(find.textContaining('Reference: PARK-'), findsNothing);
    await tester.tap(find.text('2 references'));
    await tester.pumpAndSettle();
    expect(find.text('Reference: PARK-001 · 1 expenses'), findsOneWidget);
    expect(find.text('Reference: PARK-002 · 1 expenses'), findsOneWidget);

    final firstReferenceCategory = find.byKey(
      const ValueKey('reference-category-MERU COUNTY (440112)-PARK-001-food'),
    );
    await tester.ensureVisible(firstReferenceCategory);
    await tester.pumpAndSettle();
    await tester.tap(firstReferenceCategory);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transport').last);
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );

    final saved = jsonDecode((await store.loadImportReviewDraft())!);
    expect(saved['transactionCategories'], {'0': 'transport'});
    expect(
      find.byKey(
        const ValueKey('reference-category-MERU COUNTY (440112)-PARK-002-food'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
