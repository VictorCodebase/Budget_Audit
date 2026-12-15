import 'dart:convert';
import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

void main() {
  late InsightTemplatePack pack;
  late Map<String, dynamic> rawPack;
  const formatter = InsightFormatter();

  setUpAll(() async {
    final source = await File(
      '../../assets/copy/insights.en.json',
    ).readAsString();
    rawPack = Map<String, dynamic>.from(jsonDecode(source) as Map);
    pack = InsightTemplatePack.fromJson(rawPack);
  });

  test(
    'formats all template variants without unresolved facts or overflow',
    () {
      for (final kind in InsightKind.values) {
        for (final shape in InsightCopyShape.values) {
          final extraCount = switch (shape) {
            InsightCopyShape.one => 0,
            InsightCopyShape.two => 1,
            InsightCopyShape.many => 2,
          };
          final headlines = <String>{};
          for (var month = 1; month <= 3; month++) {
            final insight = _insight(
              kind,
              extraCount: extraCount,
              period: '2026-${month.toString().padLeft(2, '0')}',
            );
            final formatted = formatter.format(
              insight: insight,
              pack: pack,
              currencyCode: 'KES',
            );
            expect(formatted.headline, isNot(contains('{')));
            expect(formatted.supportingLine, isNot(contains('{')));
            expect(formatted.actionLabel, isNot(contains('{')));
            expect(formatted.headline.length, lessThanOrEqualTo(60));
            expect(formatted.supportingLine.length, lessThanOrEqualTo(100));
            expect(formatted.actionLabel.length, lessThanOrEqualTo(24));
            expect(formatted.target, same(insight.target));
            headlines.add(formatted.headline);
          }
          expect(headlines, hasLength(3));
        }
      }
    },
  );

  test(
    'uses stable copy within a period and a different variant next month',
    () {
      final march = _insight(InsightKind.pace, period: '2026-03');
      final nextPeriod = _insight(InsightKind.pace, period: '2026-04');
      final samePeriodCopy = formatter.format(
        insight: _insight(InsightKind.pace, period: '2026-03'),
        pack: pack,
        currencyCode: 'KES',
      );
      final marchCopy = formatter.format(
        insight: march,
        pack: pack,
        currencyCode: 'KES',
      );
      final nextMarchCopy = formatter.format(
        insight: nextPeriod,
        pack: pack,
        currencyCode: 'KES',
      );

      expect(samePeriodCopy.headline, marchCopy.headline);
      expect(nextMarchCopy.headline, isNot(marchCopy.headline));
    },
  );

  test('produces a stable golden sentence for a fixed insight', () {
    final formatted = formatter.format(
      insight: _insight(InsightKind.pace, period: '2026-03'),
      pack: pack,
      currencyCode: 'KES',
    );

    expect(formatted.headline, 'Food may pass its budget');
    expect(
      formatted.supportingLine,
      'At this pace, spending could reach KES 9,000 in March 2026.',
    );
    expect(formatted.actionLabel, 'Review spending');
  });

  test('rejects shaming and banned vocabulary in the copy pack', () {
    final changed = Map<String, dynamic>.from(jsonDecode(jsonEncode(rawPack)));
    final templates = Map<String, dynamic>.from(changed['templates'] as Map);
    final pace = Map<String, dynamic>.from(templates['pace'] as Map);
    final one = List<dynamic>.from(pace['one'] as List);
    final variant = Map<String, dynamic>.from(one.first as Map);
    variant['headline'] = 'You overspent in this Account';
    one[0] = variant;
    pace['one'] = one;
    templates['pace'] = pace;
    changed['templates'] = templates;

    expect(
      () => InsightTemplatePack.fromJson(changed),
      throwsA(isA<InsightTemplateException>()),
    );
  });

  test('surfaces a template placeholder without a matching fact', () {
    final changed = Map<String, dynamic>.from(jsonDecode(jsonEncode(rawPack)));
    final templates = Map<String, dynamic>.from(changed['templates'] as Map);
    final pace = Map<String, dynamic>.from(templates['pace'] as Map);
    final one = List<dynamic>.from(pace['one'] as List);
    final variant = Map<String, dynamic>.from(one.first as Map);
    variant['headline'] = '{missingFact}';
    one[0] = variant;
    pace['one'] = one;
    templates['pace'] = pace;
    changed['templates'] = templates;
    final invalidPack = InsightTemplatePack.fromJson(changed);

    expect(
      () => formatter.format(
        insight: _insight(InsightKind.pace, period: '2026-03'),
        pack: invalidPack,
        currencyCode: 'KES',
      ),
      throwsA(isA<InsightTemplateException>()),
    );
  });

  test('rejects copy when a currency code is malformed', () {
    expect(
      () => formatter.format(
        insight: _insight(InsightKind.pace, period: '2026-03'),
        pack: pack,
        currencyCode: 'KES\$',
      ),
      throwsArgumentError,
    );
  });
}

Insight _insight(
  InsightKind kind, {
  int extraCount = 0,
  String period = '2026-03',
}) {
  return Insight(
    kind: kind,
    subjectId: 'food',
    impactMinor: 125000,
    facts: InsightFacts(
      categoryName: 'Food',
      period: period,
      currentSpendMinor: 725000,
      budgetMinor: 850000,
      projectedSpendMinor: 900000,
      previousSpendMinor: 600000,
      changeMinor: 125000,
      topVendorName: 'Market',
      topVendorId: 'vendor-1',
      topVendorSpendMinor: 500000,
    ),
    target: const InsightTarget(
      kind: InsightTargetKind.categoryTransactions,
      categoryId: 'food',
    ),
    extraCount: extraCount,
  );
}
