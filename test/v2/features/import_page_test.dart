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
              'date': DateTime.utc(2026, 1, 10).millisecondsSinceEpoch,
              'vendorRaw': 'Cafe',
              'amountMinor': 1250,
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
      expect(find.text('Import 1 expenses'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(store.close);
    }
  });
}
