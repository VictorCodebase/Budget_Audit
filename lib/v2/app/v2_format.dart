import 'package:intl/intl.dart';

String formatV2Money(int amountMinor, String currencyCode) {
  final absolute = amountMinor.abs();
  final units = NumberFormat.decimalPattern().format(absolute ~/ 100);
  final fraction = absolute % 100;
  final amount = fraction == 0
      ? units
      : '$units.${fraction.toString().padLeft(2, '0')}';
  return '${amountMinor < 0 ? '-' : ''}$currencyCode $amount';
}

DateTime v2MonthStart(DateTime date) => DateTime.utc(date.year, date.month);

DateTime v2MonthEnd(DateTime date) =>
    DateTime.utc(date.year, date.month + 1).subtract(
      const Duration(milliseconds: 1),
    );

String v2MonthName(DateTime date) => DateFormat.yMMMM().format(date);
