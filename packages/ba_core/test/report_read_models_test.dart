import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

void main() {
  const readModels = ReportReadModels();

  test('builds daily cumulative spend with zero-spend dates', () {
    final series = readModels.dailyCumulativeSpend(
      start: DateTime.utc(2026, 1, 1),
      end: DateTime.utc(2026, 1, 4),
      transactions: [
        _transaction('1', DateTime.utc(2026, 1, 1), 1000),
        _transaction('2', DateTime.utc(2026, 1, 3, 18), 2000),
        _transaction('3', DateTime.utc(2026, 1, 2), 9000, deleted: true),
        _transaction('4', DateTime.utc(2026, 1, 4), 500, archived: true),
        _transaction('5', DateTime.utc(2025, 12, 31), 4000),
      ],
    );

    expect(series.map((point) => point.dailySpendMinor), [1000, 0, 2000, 500]);
    expect(series.map((point) => point.cumulativeSpendMinor), [
      1000,
      1000,
      3000,
      3500,
    ]);
    expect(series.last.date, DateTime.utc(2026, 1, 4));
  });

  test('builds monthly totals and flags months without transactions as noData', () {
    final totals = readModels.monthlyTotals(
      start: DateTime.utc(2026, 1, 15),
      end: DateTime.utc(2026, 3, 1),
      transactions: [
        _transaction('1', DateTime.utc(2026, 1, 1), 1000),
        _transaction('2', DateTime.utc(2026, 1, 31, 23), 2000),
        _transaction('3', DateTime.utc(2026, 3, 1), 4000),
        _transaction('4', DateTime.utc(2026, 2, 1), 8000, deleted: true),
      ],
    );

    expect(totals.map((item) => item.year), [2026, 2026, 2026]);
    expect(totals.map((item) => item.month), [1, 2, 3]);
    expect(totals.map((item) => item.spentMinor), [2000, 0, 4000]);
    expect(totals.map((item) => item.coverage), [
      MonthCoverage.data,
      MonthCoverage.noData,
      MonthCoverage.data,
    ]);
  });

  test('rejects reversed date ranges', () {
    expect(
      () => readModels.dailyCumulativeSpend(
        start: DateTime.utc(2026, 2, 1),
        end: DateTime.utc(2026, 1, 31),
        transactions: const [],
      ),
      throwsArgumentError,
    );
    expect(
      () => readModels.monthlyTotals(
        start: DateTime.utc(2026, 2, 1),
        end: DateTime.utc(2026, 1, 31),
        transactions: const [],
      ),
      throwsArgumentError,
    );
  });
}

ReportTransactionDetail _transaction(
  String id,
  DateTime date,
  int amount, {
  bool deleted = false,
  bool archived = false,
}) {
  return ReportTransactionDetail(
    id: id,
    date: date,
    categoryId: 'category',
    categoryName: 'Category',
    categoryArchived: archived,
    vendorId: 'vendor',
    vendorName: 'Vendor',
    amountMinor: amount,
    note: '',
    deleted: deleted,
  );
}
