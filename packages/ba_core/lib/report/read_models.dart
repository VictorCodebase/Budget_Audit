class ReportTransactionDetail {
  final String id;
  final DateTime date;
  final String categoryId;
  final String categoryName;
  final bool categoryArchived;
  final String vendorId;
  final String vendorName;
  final int amountMinor;
  final String note;
  final bool deleted;

  const ReportTransactionDetail({
    required this.id,
    required this.date,
    required this.categoryId,
    required this.categoryName,
    required this.categoryArchived,
    required this.vendorId,
    required this.vendorName,
    required this.amountMinor,
    required this.note,
    this.deleted = false,
  });
}

class DailyCumulativePoint {
  final DateTime date;
  final int dailySpendMinor;
  final int cumulativeSpendMinor;

  const DailyCumulativePoint({
    required this.date,
    required this.dailySpendMinor,
    required this.cumulativeSpendMinor,
  });
}

enum MonthCoverage { data, noData }

class MonthlySpendTotal {
  final int year;
  final int month;
  final int spentMinor;
  final MonthCoverage coverage;

  const MonthlySpendTotal({
    required this.year,
    required this.month,
    required this.spentMinor,
    this.coverage = MonthCoverage.data,
  });
}

class ReportReadModels {
  const ReportReadModels();

  List<DailyCumulativePoint> dailyCumulativeSpend({
    required DateTime start,
    required DateTime end,
    required List<ReportTransactionDetail> transactions,
  }) {
    _validateRange(start, end);
    final firstDay = _day(start);
    final lastDay = _day(end);
    final daily = <DateTime, int>{};
    for (final transaction in transactions) {
      if (transaction.deleted) continue;
      final date = _day(transaction.date);
      if (date.isBefore(firstDay) || date.isAfter(lastDay)) continue;
      daily.update(
        date,
        (value) => value + transaction.amountMinor,
        ifAbsent: () => transaction.amountMinor,
      );
    }

    final result = <DailyCumulativePoint>[];
    var cumulative = 0;
    for (
      var date = firstDay;
      !date.isAfter(lastDay);
      date = date.add(const Duration(days: 1))
    ) {
      final dailySpend = daily[date] ?? 0;
      cumulative += dailySpend;
      result.add(
        DailyCumulativePoint(
          date: date,
          dailySpendMinor: dailySpend,
          cumulativeSpendMinor: cumulative,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  List<MonthlySpendTotal> monthlyTotals({
    required DateTime start,
    required DateTime end,
    required List<ReportTransactionDetail> transactions,
  }) {
    _validateRange(start, end);
    final firstMonth = DateTime.utc(start.year, start.month);
    final lastMonth = DateTime.utc(end.year, end.month);
    final monthly = <DateTime, int>{};
    for (final transaction in transactions) {
      if (transaction.deleted) continue;
      final date = _day(transaction.date);
      if (date.isBefore(_day(start)) || date.isAfter(_day(end))) continue;
      final month = DateTime.utc(date.year, date.month);
      monthly.update(
        month,
        (value) => value + transaction.amountMinor,
        ifAbsent: () => transaction.amountMinor,
      );
    }

    final result = <MonthlySpendTotal>[];
    for (
      var month = firstMonth;
      !month.isAfter(lastMonth);
      month = DateTime.utc(month.year, month.month + 1)
    ) {
      result.add(
        MonthlySpendTotal(
          year: month.year,
          month: month.month,
          spentMinor: monthly[month] ?? 0,
          coverage: monthly.containsKey(month)
              ? MonthCoverage.data
              : MonthCoverage.noData,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  DateTime _day(DateTime date) => DateTime.utc(date.year, date.month, date.day);

  void _validateRange(DateTime start, DateTime end) {
    if (_day(end).isBefore(_day(start))) {
      throw ArgumentError.value(end, 'end', 'Must not be before start');
    }
  }
}
