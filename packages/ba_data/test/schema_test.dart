import 'dart:io';

import 'package:ba_data/ba_data.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);
  late AppDatabase database;
  var shouldCloseDatabase = true;

  setUp(() {
    database = AppDatabase();
    shouldCloseDatabase = true;
  });

  tearDown(() async {
    if (shouldCloseDatabase) await database.close();
  });

  test('creates all v2 tables', () async {
    final tables = await database
        .customSelect(
          "SELECT name FROM sqlite_master "
          "WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    final names = tables.map((row) => row.read<String>('name')).toSet();

    expect(
      names,
      containsAll({
        'groups',
        'categories',
        'vendors',
        'vendor_defaults',
        'vendor_aliases',
        'reference_defaults',
        'transactions',
        'budgets',
        'budget_lines',
        'sync_state',
        'meta',
      }),
    );
    final transactionColumns = await database
        .customSelect('PRAGMA table_info(transactions)')
        .get();
    expect(
      transactionColumns.map((row) => row.read<String>('name')),
      contains('reference_raw'),
    );
  });

  test('source_ref is unique only for non-null values', () async {
    await database.customStatement(
      "INSERT INTO vendors (id, name, updated_at) "
      "VALUES ('vendor-1', 'Vendor', 100)",
    );
    await database.customStatement(
      "INSERT INTO categories "
      "(id, group_id, name, is_saving, color, archived_at, updated_at) "
      "VALUES ('category-1', NULL, 'Food', 0, '#111111', NULL, 100)",
    );
    await database.customStatement(
      "INSERT INTO transactions "
      "(id, date, vendor_id, category_id, amount_minor, note, source_ref, "
      "is_manual, deleted_at, updated_at) "
      "VALUES ('tx-1', 100, 'vendor-1', 'category-1', 500, '', 'receipt-1', "
      "0, NULL, 100)",
    );

    await expectLater(
      database.customStatement(
        "INSERT INTO transactions "
        "(id, date, vendor_id, category_id, amount_minor, note, source_ref, "
        "is_manual, deleted_at, updated_at) "
        "VALUES ('tx-2', 101, 'vendor-1', 'category-1', 600, '', 'receipt-1', "
        "0, NULL, 101)",
      ),
      throwsA(isA<SqliteException>()),
    );

    await database.customStatement(
      "INSERT INTO transactions "
      "(id, date, vendor_id, category_id, amount_minor, note, source_ref, "
      "is_manual, deleted_at, updated_at) "
      "VALUES ('tx-3', 102, 'vendor-1', 'category-1', 700, '', NULL, "
      "0, NULL, 102)",
    );
    await database.customStatement(
      "INSERT INTO transactions "
      "(id, date, vendor_id, category_id, amount_minor, note, source_ref, "
      "is_manual, deleted_at, updated_at) "
      "VALUES ('tx-4', 103, 'vendor-1', 'category-1', 800, '', NULL, "
      "0, NULL, 103)",
    );
  });

  test('foreign keys reject invalid category references', () async {
    final pragma = await database
        .customSelect('PRAGMA foreign_keys')
        .getSingle();
    expect(pragma.read<int>('foreign_keys'), 1);
    final ddl = await database
        .customSelect(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'categories'",
        )
        .getSingle();
    expect(ddl.read<String>('sql'), contains('FOREIGN KEY'));

    await expectLater(
      database.customStatement(
        "INSERT INTO categories "
        "(id, group_id, name, is_saving, color, archived_at, updated_at) "
        "VALUES ('category-2', 'missing-group', 'Food', 0, '#111111', NULL, 100)",
      ),
      throwsA(isA<SqliteException>()),
    );
  });

  test(
    'upgrades a version 1 database with reference metadata tables',
    () async {
      await database.close();
      shouldCloseDatabase = false;
      final directory = await Directory.systemTemp.createTemp(
        'budget-audit-schema-',
      );
      final file = File('${directory.path}/legacy.sqlite');
      final legacy = sqlite3.open(file.path);
      legacy.execute(
        'CREATE TABLE vendors ('
        'id TEXT PRIMARY KEY, name TEXT NOT NULL, updated_at INTEGER NOT NULL)',
      );
      legacy.execute(
        'CREATE TABLE categories ('
        'id TEXT PRIMARY KEY, group_id TEXT NULL, name TEXT NOT NULL, '
        'is_saving INTEGER NOT NULL, color TEXT NOT NULL, archived_at INTEGER, '
        'updated_at INTEGER NOT NULL)',
      );
      legacy.execute(
        'CREATE TABLE transactions ('
        'id TEXT PRIMARY KEY, date INTEGER NOT NULL, vendor_id TEXT NOT NULL, '
        'category_id TEXT NOT NULL, amount_minor INTEGER NOT NULL, '
        'note TEXT NOT NULL, source_ref TEXT NULL, is_manual INTEGER NOT NULL, '
        'deleted_at INTEGER NULL, updated_at INTEGER NOT NULL)',
      );
      legacy.execute("INSERT INTO vendors VALUES ('vendor-1', 'Market', 1)");
      legacy.execute(
        "INSERT INTO categories VALUES "
        "('category-1', NULL, 'Food', 0, '#123456', NULL, 1)",
      );
      legacy.execute(
        "INSERT INTO transactions VALUES "
        "('transaction-1', 1, 'vendor-1', 'category-1', 500, 'REF-1', "
        "'source-1', 0, NULL, 1)",
      );
      legacy.execute('PRAGMA user_version = 1');
      legacy.dispose();

      final upgraded = AppDatabase(NativeDatabase(file));
      try {
        final columns = await upgraded
            .customSelect('PRAGMA table_info(transactions)')
            .get();
        expect(
          columns.map((row) => row.read<String>('name')),
          contains('reference_raw'),
        );
        final preservedTransaction = await upgraded
            .customSelect(
              'SELECT id, note, reference_raw FROM transactions '
              "WHERE id = 'transaction-1'",
            )
            .getSingle();
        expect(preservedTransaction.read<String>('note'), 'REF-1');
        expect(preservedTransaction.read<String?>('reference_raw'), null);
        final newTables = await upgraded
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table' "
              "AND name IN ('vendor_aliases', 'reference_defaults')",
            )
            .get();
        expect(newTables, hasLength(2));
        final version = await upgraded
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.read<int>('user_version'), 2);
      } finally {
        await upgraded.close();
        await file.delete();
        await directory.delete();
      }
    },
  );
}
