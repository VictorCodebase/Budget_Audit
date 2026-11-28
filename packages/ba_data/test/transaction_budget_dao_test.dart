import 'package:ba_data/ba_data.dart';
import 'package:ba_data/dao/categories_dao.dart';
import 'package:ba_data/dao/transactions_dao.dart';
import 'package:ba_data/dao/vendors_dao.dart';
import 'package:ba_data/dao/budgets_dao.dart';
import 'package:test/test.dart';

import 'sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);
  late AppDatabase db;

  setUp(() {
    db = AppDatabase();
  });

  tearDown(() => db.close());

  test('duplicate source_ref is ignored', () async {
    await VendorsDao(db).create(id: 'v1', name: 'KPLC', updatedAt: 100);
    await CategoriesDao(db).create(
      id: 'c1',
      name: 'Power',
      isSaving: false,
      color: '#222222',
      updatedAt: 100,
    );
    final dao = TransactionsDao(db);
    final first = await dao.create(
      id: 'tx1',
      date: 100,
      vendorId: 'v1',
      categoryId: 'c1',
      amountMinor: 500,
      note: '',
      sourceRef: 'receipt-1',
      isManual: false,
      updatedAt: 100,
    );
    final duplicate = await dao.create(
      id: 'tx2',
      date: 101,
      vendorId: 'v1',
      categoryId: 'c1',
      amountMinor: 600,
      note: '',
      sourceRef: 'receipt-1',
      isManual: false,
      updatedAt: 101,
    );

    expect(first, 1);
    expect(duplicate, 0);
    expect(await dao.all(), hasLength(1));
  });

  test('null source_ref permits multiple transactions', () async {
    await VendorsDao(db).create(id: 'v1', name: 'KPLC', updatedAt: 100);
    await CategoriesDao(db).create(
      id: 'c1',
      name: 'Power',
      isSaving: false,
      color: '#222222',
      updatedAt: 100,
    );
    final dao = TransactionsDao(db);
    await dao.create(
      id: 'tx1',
      date: 100,
      vendorId: 'v1',
      categoryId: 'c1',
      amountMinor: 500,
      note: '',
      isManual: false,
      updatedAt: 100,
    );
    await dao.create(
      id: 'tx2',
      date: 101,
      vendorId: 'v1',
      categoryId: 'c1',
      amountMinor: 600,
      note: '',
      isManual: false,
      updatedAt: 101,
    );
    expect(await dao.all(), hasLength(2));
  });

  test(
    'budget is created atomically with lines and has no update API',
    () async {
      await CategoriesDao(db).create(
        id: 'c1',
        name: 'Power',
        isSaving: false,
        color: '#222222',
        updatedAt: 100,
      );
      await CategoriesDao(db).create(
        id: 'c2',
        name: 'Food',
        isSaving: false,
        color: '#333333',
        updatedAt: 100,
      );
      final dao = BudgetsDao(db);
      await dao.create(
        id: 'b1',
        name: 'Monthly',
        period: 'monthly',
        effectiveFrom: 100,
        supersedesId: null,
        updatedAt: 100,
        categoryAmountsMinor: {'c1': 5000, 'c2': 10000},
      );

      expect((await dao.all()).single.id, 'b1');
      expect(await dao.linesFor('b1'), hasLength(2));
    },
  );

  test('transaction soft delete excludes row from active results', () async {
    await VendorsDao(db).create(id: 'v1', name: 'KPLC', updatedAt: 100);
    await CategoriesDao(db).create(
      id: 'c1',
      name: 'Power',
      isSaving: false,
      color: '#222222',
      updatedAt: 100,
    );
    final dao = TransactionsDao(db);
    await dao.create(
      id: 'tx1',
      date: 100,
      vendorId: 'v1',
      categoryId: 'c1',
      amountMinor: 500,
      note: '',
      isManual: false,
      updatedAt: 100,
    );
    await dao.softDelete('tx1', 101);
    expect(await dao.all(), isEmpty);
  });

  test(
    'report reads filter by category, vendor and date while retaining archived categories',
    () async {
      final categories = CategoriesDao(db);
      final vendors = VendorsDao(db);
      await categories.create(
        id: 'c1',
        name: 'Power',
        isSaving: false,
        color: '#222222',
        updatedAt: 100,
      );
      await categories.create(
        id: 'c2',
        name: 'Food',
        isSaving: false,
        color: '#333333',
        updatedAt: 100,
      );
      await vendors.create(id: 'v1', name: 'KPLC', updatedAt: 100);
      await vendors.create(id: 'v2', name: 'Market', updatedAt: 100);
      final dao = TransactionsDao(db);
      await dao.create(
        id: 'jan-match',
        date: DateTime.utc(2026, 1, 5).millisecondsSinceEpoch,
        vendorId: 'v1',
        categoryId: 'c1',
        amountMinor: 500,
        note: 'matched',
        isManual: false,
        updatedAt: 100,
      );
      await dao.create(
        id: 'other-vendor',
        date: DateTime.utc(2026, 1, 6).millisecondsSinceEpoch,
        vendorId: 'v2',
        categoryId: 'c1',
        amountMinor: 600,
        note: '',
        isManual: false,
        updatedAt: 100,
      );
      await dao.create(
        id: 'other-category',
        date: DateTime.utc(2026, 1, 7).millisecondsSinceEpoch,
        vendorId: 'v1',
        categoryId: 'c2',
        amountMinor: 700,
        note: '',
        isManual: false,
        updatedAt: 100,
      );
      await dao.create(
        id: 'outside-period',
        date: DateTime.utc(2026, 2, 1).millisecondsSinceEpoch,
        vendorId: 'v1',
        categoryId: 'c1',
        amountMinor: 800,
        note: '',
        isManual: false,
        updatedAt: 100,
      );
      await CategoriesDao(
        db,
      ).archive('c1', DateTime.utc(2026, 2, 2).millisecondsSinceEpoch);

      final rows = await dao.readForReport(
        categoryId: 'c1',
        vendorId: 'v1',
        start: DateTime.utc(2026, 1, 1),
        end: DateTime.utc(2026, 1, 31),
      );

      expect(rows, hasLength(1));
      expect(rows.single.id, 'jan-match');
      expect(rows.single.categoryName, 'Power');
      expect(rows.single.vendorName, 'KPLC');
      expect(rows.single.categoryArchived, isTrue);
      expect(rows.single.note, 'matched');
    },
  );

  test(
    'daily cumulative and monthly read models ignore soft-deleted rows',
    () async {
      await CategoriesDao(db).create(
        id: 'c1',
        name: 'Food',
        isSaving: false,
        color: '#222222',
        updatedAt: 100,
      );
      await VendorsDao(db).create(id: 'v1', name: 'Market', updatedAt: 100);
      final dao = TransactionsDao(db);
      Future<void> add(String id, DateTime date, int amount) async {
        await dao.create(
          id: id,
          date: date.millisecondsSinceEpoch,
          vendorId: 'v1',
          categoryId: 'c1',
          amountMinor: amount,
          note: '',
          isManual: false,
          updatedAt: 100,
        );
      }

      await add('jan-1', DateTime.utc(2026, 1, 1), 1000);
      await add('jan-3', DateTime.utc(2026, 1, 3), 2000);
      await add('feb-1', DateTime.utc(2026, 2, 1), 3000);
      await add('deleted', DateTime.utc(2026, 1, 2), 5000);
      await dao.softDelete(
        'deleted',
        DateTime.utc(2026, 2, 2).millisecondsSinceEpoch,
      );

      final daily = await dao.dailyCumulativeSpend(
        start: DateTime.utc(2026, 1, 1),
        end: DateTime.utc(2026, 1, 3),
        categoryId: 'c1',
      );
      final monthly = await dao.monthlyTotals(
        start: DateTime.utc(2026, 1, 1),
        end: DateTime.utc(2026, 2, 28),
        vendorId: 'v1',
      );

      expect(daily.map((point) => point.dailySpendMinor), [1000, 0, 2000]);
      expect(daily.map((point) => point.cumulativeSpendMinor), [
        1000,
        1000,
        3000,
      ]);
      expect(monthly.map((item) => item.spentMinor), [3000, 3000]);
    },
  );
}
