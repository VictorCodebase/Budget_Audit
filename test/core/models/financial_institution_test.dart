import 'package:budget_audit/core/models/client_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CSV and OFX formats accept their matching file extensions', () {
    expect(FinancialInstitution.csv.acceptsFileName('statement.CSV'), isTrue);
    expect(FinancialInstitution.ofx.acceptsFileName('statement.ofx'), isTrue);
  });

  test('a format does not accept a different file extension', () {
    expect(FinancialInstitution.csv.acceptsFileName('statement.ofx'), isFalse);
    expect(FinancialInstitution.ofx.acceptsFileName('statement.csv'), isFalse);
  });
}
