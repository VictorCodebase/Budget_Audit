import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

void main() {
  test('M-PESA rule loads and captures Paid In', () {
    final ruleFile = File('../../assets/rules/mpesa.json');
    expect(ruleFile.existsSync(), isTrue);

    final rule = const RuleLoader().loadString(ruleFile.readAsStringSync());
    expect(rule.institution, 'M-PESA');
    expect(rule.ruleVersion, 2);
    expect(rule.engineMin, 2);
    expect(rule.fields['paid_in'], 'Paid In');
    expect(rule.direction, 'drcr_column');
  });

  test('M-PESA redacted CSV fixture has expected paid-in rows', () {
    final fixture = File(
      '../../test/fixtures/MPESA_Statement_2026-07-01_to_2026-07-18.csv',
    );
    expect(fixture.existsSync(), isTrue);

    final lines = fixture.readAsLinesSync();
    expect(lines, isNotEmpty);
    expect(lines.first, contains('Paid In'));
    expect(
      lines.where((line) => line.contains(',Completed,')).length,
      greaterThan(1),
    );
  });

  test('M-PESA vendor patterns separate merchant identity and references', () {
    final rule = const RuleLoader().loadString(
      File('../../assets/rules/mpesa.json').readAsStringSync(),
    );
    const descriptions = [
      'Pay Bill Online to 440112 - MERU COUNTY Acc. PARK-001',
      'Pay Bill Online to 440112 - MERU COUNTY Acc. PARK-002',
      'Pay Bill Online Fuliza M-Pesa to 247247 - Equity Paybill Account '
          'Acc. EQTY-REPEAT',
      'Pay Bill Online Fuliza M-Pesa to 247247 - Equity Paybill Account '
          'Acc. EQTY-REPEAT',
      'Merchant Payment Fuliza M-Pesa Online to 5447976 - '
          'Chandarana Meru Branch',
      'Merchant Payment Fuliza M-Pesa to 5447976 - Chandarana Meru Branch',
      'Merchant Payment Online to 5447976 Chandarana Meru Branch',
    ];
    final result = const RuleEngine().interpretRecords(rule, [
      for (var index = 0; index < descriptions.length; index++)
        {
          'Completion Time':
              '2026-01-10 10:${index.toString().padLeft(2, '0')}:00',
          'Details': descriptions[index],
          'Transaction Status': 'Completed',
          'Paid In': '0.00',
          'Withdrawn': '10.00',
        },
    ]);

    expect(result.errors, isEmpty);
    const engine = RuleEngine();
    final county = result.rows.take(2).toList();
    expect(
      county.map((row) => engine.normalizeVendor(rule, row.vendorRaw)).toSet(),
      {'MERU COUNTY (440112)'},
    );
    expect(county.map((row) => row.referenceRaw).toSet(), {
      'PARK-001',
      'PARK-002',
    });

    final equity = result.rows.skip(2).take(2).toList();
    expect(
      equity.map((row) => engine.normalizeVendor(rule, row.vendorRaw)).toSet(),
      {'Equity Paybill Account (247247)'},
    );
    expect(equity.map((row) => row.referenceRaw).toSet(), {'EQTY-REPEAT'});

    final chandarana = result.rows.skip(4).toList();
    expect(
      chandarana.map((row) => engine.normalizeVendor(rule, row.vendorRaw)),
      everyElement('Chandarana Meru Branch (5447976)'),
    );
    expect(chandarana.every((row) => row.referenceRaw == null), isTrue);
  });
}
