import 'package:ba_core/ba_core.dart';
import 'package:drift/drift.dart';

import '../schema/database.dart';

class TransactionsDao {
  TransactionsDao(this.db);

  final AppDatabase db;

  Future<int> create({
    required String id,
    required int date,
    required String vendorId,
    required String categoryId,
    required int amountMinor,
    required String note,
    String? sourceRef,
    required bool isManual,
    required int updatedAt,
  }) async {
    if (sourceRef != null) {
      final existing = await (db.select(
        db.transactions,
      )..where((row) => row.sourceRef.equals(sourceRef))).getSingleOrNull();
      if (existing != null) {
        return 0;
      }
    }
    final companion = TransactionsCompanion.insert(
      id: id,
      date: date,
      vendorId: vendorId,
      categoryId: categoryId,
      amountMinor: amountMinor,
      note: note,
      sourceRef: sourceRef == null ? const Value.absent() : Value(sourceRef),
      isManual: isManual,
      updatedAt: updatedAt,
    );
    return db
        .into(db.transactions)
        .insert(companion, mode: InsertMode.insertOrIgnore);
  }

  Future<List<Transaction>> all() {
    return (db.select(
      db.transactions,
    )..where((row) => row.deletedAt.isNull())).get();
  }

  Future<List<ReportTransactionDetail>> readForReport({
    DateTime? start,
    DateTime? end,
    String? categoryId,
    String? vendorId,
  }) async {
    if (start != null && end != null && _day(end).isBefore(_day(start))) {
      throw ArgumentError.value(end, 'end', 'Must not be before start');
    }
    final conditions = <String>['t.deleted_at IS NULL'];
    final variables = <Variable<Object>>[];
    if (start != null) {
      final firstDay = _day(start);
      conditions.add('t.date >= ?');
      variables.add(Variable<int>(firstDay.millisecondsSinceEpoch));
    }
    if (end != null) {
      final endExclusive = _day(end).add(const Duration(days: 1));
      conditions.add('t.date < ?');
      variables.add(Variable<int>(endExclusive.millisecondsSinceEpoch));
    }
    if (categoryId != null) {
      conditions.add('t.category_id = ?');
      variables.add(Variable<String>(categoryId));
    }
    if (vendorId != null) {
      conditions.add('t.vendor_id = ?');
      variables.add(Variable<String>(vendorId));
    }
    final rows = await db
        .customSelect(
          'SELECT t.id, t.date, t.category_id, c.name AS category_name, '
          'c.archived_at AS category_archived_at, t.vendor_id, '
          'v.name AS vendor_name, t.amount_minor, t.note '
          'FROM transactions t '
          'JOIN categories c ON c.id = t.category_id '
          'JOIN vendors v ON v.id = t.vendor_id '
          'WHERE ${conditions.join(' AND ')} '
          'ORDER BY t.date DESC, t.id ASC',
          variables: variables,
        )
        .get();
    return List.unmodifiable(
      rows.map(
        (row) => ReportTransactionDetail(
          id: row.read<String>('id'),
          date: DateTime.fromMillisecondsSinceEpoch(
            row.read<int>('date'),
            isUtc: true,
          ),
          categoryId: row.read<String>('category_id'),
          categoryName: row.read<String>('category_name'),
          categoryArchived: row.read<int?>('category_archived_at') != null,
          vendorId: row.read<String>('vendor_id'),
          vendorName: row.read<String>('vendor_name'),
          amountMinor: row.read<int>('amount_minor'),
          note: row.read<String>('note'),
        ),
      ),
    );
  }

  Future<List<ReportTransactionDetail>> forCategory({
    required String categoryId,
    DateTime? start,
    DateTime? end,
  }) {
    return readForReport(start: start, end: end, categoryId: categoryId);
  }

  Future<List<ReportTransactionDetail>> forVendor({
    required String vendorId,
    DateTime? start,
    DateTime? end,
  }) {
    return readForReport(start: start, end: end, vendorId: vendorId);
  }

  Future<List<DailyCumulativePoint>> dailyCumulativeSpend({
    required DateTime start,
    required DateTime end,
    String? categoryId,
    String? vendorId,
  }) async {
    final transactions = await readForReport(
      start: start,
      end: end,
      categoryId: categoryId,
      vendorId: vendorId,
    );
    return const ReportReadModels().dailyCumulativeSpend(
      start: start,
      end: end,
      transactions: transactions,
    );
  }

  Future<List<MonthlySpendTotal>> monthlyTotals({
    required DateTime start,
    required DateTime end,
    String? categoryId,
    String? vendorId,
  }) async {
    final transactions = await readForReport(
      start: start,
      end: end,
      categoryId: categoryId,
      vendorId: vendorId,
    );
    return const ReportReadModels().monthlyTotals(
      start: start,
      end: end,
      transactions: transactions,
    );
  }

  Future<Transaction?> getById(String id) {
    return (db.select(
      db.transactions,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
  }

  Future<int> softDelete(String id, int deletedAt) {
    return (db.update(
      db.transactions,
    )..where((row) => row.id.equals(id))).write(
      TransactionsCompanion(
        deletedAt: Value(deletedAt),
        updatedAt: Value(deletedAt),
      ),
    );
  }

  DateTime _day(DateTime date) => DateTime.utc(date.year, date.month, date.day);
}
