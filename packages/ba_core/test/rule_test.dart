import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

Map<String, dynamic> sampleRule() => {
  'institution': 'Test Bank',
  'rule_version': 1,
  'engine_min': 1,
  'extractor': 'csv',
  'detect': {
    'headers': ['Date', 'Amount'],
  },
  'layout': {'header_row': 0},
  'direction': 'signed',
  'fields': {'date': 'Date', 'vendor': 'Details', 'amount': 'Amount'},
  'keep_rows': [],
  'skip_rows_containing': ['Balance Brought Forward'],
  'vendor': [],
};

void main() {
  test('loads and round trips a valid rule', () {
    final rule = const RuleLoader().loadJson(sampleRule());
    expect(rule.institution, 'Test Bank');
    expect(rule.toJson(), sampleRule());
  });

  test('rejects invalid rules with clear fields', () {
    final invalid = sampleRule()..remove('institution');
    expect(
      () => const RuleLoader().loadJson(invalid),
      throwsA(
        isA<RuleValidationException>().having(
          (error) => error.message,
          'message',
          contains('institution'),
        ),
      ),
    );
  });

  test('rejects invalid direction', () {
    final invalid = sampleRule()..['direction'] = 'loop';
    expect(
      () => const RuleLoader().loadJson(invalid),
      throwsA(isA<RuleValidationException>()),
    );
  });

  test('rejects malformed JSON', () {
    expect(() => loadRuleJson('{'), throwsA(isA<RuleValidationException>()));
  });

  test('supports named vendor captures and extracts reference separately', () {
    final rule = const RuleLoader().loadJson({
      ...sampleRule(),
      'rule_version': 2,
      'engine_min': 2,
      'fields': {'date': 'Date', 'vendor_raw': 'Details', 'amount': 'Amount'},
      'channel_words': ['Fuliza', 'Online', 'M-Pesa'],
      'vendor': [
        {
          'match':
              r'(?<code>\d{6,})[\s-]+(?<name>.+?)(?:\s+(?<reference>Ref-\d+))?$',
        },
      ],
    });
    const engine = RuleEngine();
    const variants = [
      '5447976 Chandarana Meru Branch Fuliza Ref-123',
      '5447976-Chandarana Meru Branch Online Ref-456',
      '5447976 - Chandarana Meru Branch Ref-789',
    ];

    final normalized = variants
        .map((raw) => engine.normalizeVendor(rule, raw))
        .toList();
    expect(normalized, everyElement('Chandarana Meru Branch (5447976)'));
    expect(
      engine.normalizeVendor(
        rule,
        '5447977 Chandarana Meru Branch Fuliza Ref-123',
      ),
      isNot(normalized.first),
    );

    final result = engine.interpretRecords(rule, [
      {'Date': '2026-01-01', 'Details': variants.first, 'Amount': '10.00'},
    ]);
    expect(result.errors, isEmpty);
    expect(result.rows.single.referenceRaw, 'Ref-123');
  });

  test(
    'uses the generic fallback and preserves unparseable vendor strings',
    () {
      final rule = const RuleLoader().loadJson({
        ...sampleRule(),
        'channel_words': ['Online'],
        'vendor': <Map<String, dynamic>>[],
      });
      const engine = RuleEngine();

      expect(
        engine.normalizeVendor(rule, 'ACME Online 123456 - Retail'),
        'acme retail',
      );
      const unparseable = 'Online 123456';
      expect(engine.normalizeVendor(rule, unparseable), unparseable);
    },
  );

  test('rejects invalid named captures and unsupported engine versions', () {
    final invalidCapture = sampleRule()
      ..['vendor'] = [
        {'match': r'(?<merchant>.+)'},
      ];
    expect(
      () => const RuleLoader().loadJson(invalidCapture),
      throwsA(
        isA<RuleValidationException>().having(
          (error) => error.message,
          'message',
          allOf(contains('unsupported named captures'), contains('"name"')),
        ),
      ),
    );

    final unsupportedEngine = sampleRule()..['engine_min'] = 3;
    expect(
      () => const RuleLoader().loadJson(unsupportedEngine),
      throwsA(
        isA<RuleValidationException>().having(
          (error) => error.message,
          'message',
          contains('engine_min 3 is not supported'),
        ),
      ),
    );
  });
}
