import 'dart:ffi';
import 'dart:io';

// ignore: depend_on_referenced_packages
import 'package:sqlite3/open.dart';
import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budget_audit/v2/services/import_service.dart';

void main() {
  setUpAll(() {
    open.overrideForAll(() {
      if (Platform.isLinux) {
        for (final path in const [
          'libsqlite3.so',
          'libsqlite3.so.0',
          '/lib64/libsqlite3.so.0',
          '/lib/x86_64-linux-gnu/libsqlite3.so.0',
          '/usr/lib64/libsqlite3.so.0',
          '/usr/lib/x86_64-linux-gnu/libsqlite3.so.0',
        ]) {
          try {
            return DynamicLibrary.open(path);
          } on ArgumentError {
            // Try the next system location.
          }
        }
      }
      throw ArgumentError('Unable to locate a system SQLite library');
    });
  });

  late AppDatabase database;
  late ImportService service;

  setUp(() async {
    database = AppDatabase();
    service = ImportService(database: database);
    await database
        .into(database.categories)
        .insert(
          CategoriesCompanion.insert(
            id: 'food',
            name: 'Food',
            isSaving: false,
            color: '#000000',
            updatedAt: 0,
          ),
        );
  });

  tearDown(() => database.close());

  test('imports a fixture twice and deduplicates source references', () async {
    final rule = BankRule.fromJson(const {
      'institution': 'Test',
      'rule_version': 1,
      'engine_min': 1,
      'extractor': 'csv',
      'detect': <String, dynamic>{},
      'layout': <String, dynamic>{},
      'direction': 'signed',
      'fields': {
        'date': 'Date',
        'vendor_raw': 'Vendor',
        'amount': 'Amount',
        'source_ref': 'Ref',
      },
      'keep_rows': <dynamic>[],
      'skip_rows_containing': <String>[],
      'vendor': <Map<String, dynamic>>[],
    });
    const document = StatementImportDocument.csv(
      CsvDocument(
        headers: ['Date', 'Vendor', 'Amount', 'Ref'],
        rows: [
          {
            'Date': '2026-01-10',
            'Vendor': 'Cafe',
            'Amount': '-1250',
            'Ref': 'tx-1',
          },
        ],
      ),
    );
    final first = await service.importDocument(
      document: document,
      rule: rule,
      defaultCategoryId: 'food',
    );
    final second = await service.importDocument(
      document: document,
      rule: rule,
      defaultCategoryId: 'food',
    );

    expect(first.importedCount, 1);
    expect(second.importedCount, 0);
    expect(second.duplicateCount, 1);
    expect((await database.select(database.transactions).get()).length, 1);
  });

  test(
    'imports already interpreted rows without reopening the statement',
    () async {
      final rule = BankRule.fromJson(const {
        'institution': 'Test',
        'rule_version': 1,
        'engine_min': 1,
        'extractor': 'csv',
        'detect': <String, dynamic>{},
        'layout': <String, dynamic>{},
        'direction': 'signed',
        'fields': <String, String>{},
        'keep_rows': <dynamic>[],
        'skip_rows_containing': <String>[],
        'vendor': <Map<String, dynamic>>[],
      });
      final result = await service.importExecution(
        execution: RuleExecutionResult(
          rows: [
            ParsedRow(
              ref: 'reviewed-1',
              referenceRaw: 'REF-123',
              date: DateTime.utc(2026, 1, 10),
              vendorRaw: 'Cafe',
              amountMinor: 1250,
              direction: TransactionDirection.debit,
            ),
          ],
          errors: const [],
        ),
        rule: rule,
        transactionCategoryIds: const {0: 'food'},
        reconciliationLevel: ReconciliationLevel.none,
      );

      expect(result.importedCount, 1);
      final transaction =
          (await database.select(database.transactions).get()).single;
      expect(transaction.sourceRef, 'reviewed-1');
      expect(transaction.note, 'REF-123');
    },
  );

  test(
    'applies aliases and saves reference-specific category defaults',
    () async {
      await database
          .into(database.vendors)
          .insert(
            VendorsCompanion.insert(
              id: 'preferred-vendor',
              name: 'Preferred Name',
              updatedAt: 1,
            ),
          );
      await database
          .into(database.vendorAliases)
          .insert(
            VendorAliasesCompanion.insert(
              aliasName: 'old name',
              vendorId: 'preferred-vendor',
            ),
          );
      await database
          .into(database.referenceDefaults)
          .insert(
            ReferenceDefaultsCompanion.insert(
              vendorId: 'preferred-vendor',
              referenceRaw: 'REF-1',
              categoryId: 'food',
              useCount: 1,
              lastUsed: 1,
              updatedAt: 1,
            ),
          );
      final rule = BankRule.fromJson(const {
        'institution': 'Test',
        'rule_version': 1,
        'engine_min': 1,
        'extractor': 'csv',
        'detect': <String, dynamic>{},
        'layout': <String, dynamic>{},
        'direction': 'signed',
        'fields': <String, String>{},
        'keep_rows': <dynamic>[],
        'skip_rows_containing': <String>[],
        'vendor': <Map<String, dynamic>>[],
      });

      await service.importExecution(
        execution: RuleExecutionResult(
          rows: [
            ParsedRow(
              ref: 'ref-source-1',
              referenceRaw: 'REF-1',
              date: DateTime.utc(2026, 1, 10),
              vendorRaw: 'Old Name',
              amountMinor: 1250,
              direction: TransactionDirection.debit,
            ),
            ParsedRow(
              ref: 'ref-source-2',
              referenceRaw: 'REF-2',
              date: DateTime.utc(2026, 1, 11),
              vendorRaw: 'Old Name',
              amountMinor: 1500,
              direction: TransactionDirection.debit,
            ),
          ],
          errors: const [],
        ),
        rule: rule,
        transactionCategoryIds: const {1: 'food'},
        reconciliationLevel: ReconciliationLevel.none,
      );

      final transactions = await database.select(database.transactions).get();
      expect(transactions, hasLength(2));
      expect(transactions.map((item) => item.vendorId).toSet(), {
        'preferred-vendor',
      });
      expect(transactions.map((item) => item.referenceRaw).toSet(), {
        'REF-1',
        'REF-2',
      });
      expect(transactions.map((item) => item.note).toSet(), {'REF-1', 'REF-2'});
      final savedDefault =
          await (database.select(database.referenceDefaults)..where(
                (row) =>
                    row.vendorId.equals('preferred-vendor') &
                    row.referenceRaw.equals('REF-2'),
              ))
              .getSingle();
      expect(savedDefault.categoryId, 'food');
    },
  );

  test('uses vendor defaults and shows reconciliation status', () async {
    final rule = BankRule.fromJson(const {
      'institution': 'Test',
      'rule_version': 1,
      'engine_min': 1,
      'extractor': 'ofx',
      'detect': <String, dynamic>{},
      'layout': <String, dynamic>{},
      'direction': 'signed',
      'fields': {
        'date': 'DTPOSTED',
        'vendor_raw': 'NAME',
        'amount': 'TRNAMT',
        'source_ref': 'source_ref',
      },
      'keep_rows': <dynamic>[],
      'skip_rows_containing': <String>[],
      'vendor': <Map<String, dynamic>>[],
    });
    const document = StatementImportDocument.ofx(
      OfxDocument(
        transactions: [
          {
            'DTPOSTED': '20260110',
            'NAME': 'Market',
            'TRNAMT': '-1250',
            'source_ref': 'ofx-1',
          },
        ],
        fields: {},
      ),
    );

    final result = await service.importDocument(
      document: document,
      rule: rule,
      defaultCategoryId: 'food',
      reconciliationLevel: ReconciliationLevel.partial,
    );

    expect(result.reconciliation.level, ReconciliationLevel.partial);
    expect(result.reconciliation.passed, isFalse);
    expect(result.suggestions.single.categoryId, 'food');
  });

  test(
    'saves an assigned vendor default once for multiple transactions',
    () async {
      final rule = BankRule.fromJson(const {
        'institution': 'Test',
        'rule_version': 1,
        'engine_min': 1,
        'extractor': 'csv',
        'detect': <String, dynamic>{},
        'layout': <String, dynamic>{},
        'direction': 'signed',
        'fields': {
          'date': 'Date',
          'vendor_raw': 'Vendor',
          'amount': 'Amount',
          'source_ref': 'Ref',
        },
        'keep_rows': <dynamic>[],
        'skip_rows_containing': <String>[],
        'vendor': <Map<String, dynamic>>[],
      });
      const document = StatementImportDocument.csv(
        CsvDocument(
          headers: ['Date', 'Vendor', 'Amount', 'Ref'],
          rows: [
            {
              'Date': '2026-01-10',
              'Vendor': 'Cafe',
              'Amount': '-1250',
              'Ref': 'tx-1',
            },
            {
              'Date': '2026-01-11',
              'Vendor': 'Cafe',
              'Amount': '-500',
              'Ref': 'tx-2',
            },
          ],
        ),
      );

      final result = await service.importDocument(
        document: document,
        rule: rule,
        vendorCategoryIds: const {'cafe': 'food'},
      );
      final defaults = await database.select(database.vendorDefaults).get();

      expect(result.importedCount, 2);
      expect(defaults, hasLength(1));
      expect(defaults.single.categoryId, 'food');
      expect(defaults.single.useCount, 1);
    },
  );

  test(
    'splits expenses and ignores selected transactions idempotently',
    () async {
      await database
          .into(database.categories)
          .insert(
            CategoriesCompanion.insert(
              id: 'appliances',
              name: 'Appliances',
              isSaving: false,
              color: '#FFFFFF',
              updatedAt: 0,
            ),
          );
      final rule = BankRule.fromJson(const {
        'institution': 'Test',
        'rule_version': 1,
        'engine_min': 1,
        'extractor': 'csv',
        'detect': <String, dynamic>{},
        'layout': <String, dynamic>{},
        'direction': 'signed',
        'fields': {
          'date': 'Date',
          'vendor_raw': 'Vendor',
          'amount': 'Amount',
          'source_ref': 'Ref',
        },
        'keep_rows': <dynamic>[],
        'skip_rows_containing': <String>[],
        'vendor': <Map<String, dynamic>>[],
      });
      const document = StatementImportDocument.csv(
        CsvDocument(
          headers: ['Date', 'Vendor', 'Amount', 'Ref'],
          rows: [
            {
              'Date': '2026-01-10',
              'Vendor': 'Market',
              'Amount': '-12.50',
              'Ref': 'split-1',
            },
            {
              'Date': '2026-01-11',
              'Vendor': 'Self transfer',
              'Amount': '-5.00',
              'Ref': 'ignore-1',
            },
          ],
        ),
      );
      final allocations = {
        0: const [
          ImportAllocationSplit(categoryId: 'food', amountMinor: 750),
          ImportAllocationSplit(categoryId: 'appliances', amountMinor: 500),
        ],
      };
      final first = await service.importDocument(
        document: document,
        rule: rule,
        transactionCategoryIds: const {0: 'food', 1: 'food'},
        ignoredTransactionIndexes: const {1},
        transactionSplits: allocations,
      );
      final second = await service.importDocument(
        document: document,
        rule: rule,
        transactionCategoryIds: const {0: 'food', 1: 'food'},
        ignoredTransactionIndexes: const {1},
      );
      final transactions = await database.select(database.transactions).get();

      expect(first.importedCount, 2);
      expect(first.ignoredTransactionCount, 1);
      expect(second.importedCount, 0);
      expect(second.duplicateCount, 2);
      expect(
        transactions.map(
          (transaction) => (transaction.categoryId, transaction.amountMinor),
        ),
        unorderedEquals([('food', 750), ('appliances', 500)]),
      );
    },
  );
}
