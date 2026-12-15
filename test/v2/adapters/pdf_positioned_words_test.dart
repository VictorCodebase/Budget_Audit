import 'dart:io';

import 'package:budget_audit/v2/adapters/pdf_positioned_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extracts positioned words from a redacted fixture', () {
    final fixture = File('test/fixtures/Equity_Statement_sample_redacted.pdf');
    expect(fixture.existsSync(), isTrue);

    final words = PdfPositionedWordAdapter().extract(fixture);

    expect(words, isNotEmpty);
    expect(words.first.x, greaterThanOrEqualTo(0));
    expect(words.first.y, greaterThanOrEqualTo(0));
  });

  test(
    'async extraction reports progress and preserves positioned words',
    () async {
      final fixture = File(
        'test/fixtures/Equity_Statement_sample_redacted.pdf',
      );
      final adapter = PdfPositionedWordAdapter();
      final syncWords = adapter.extract(fixture);
      final progress = <(int, int)>[];

      final asyncWords = await adapter.extractAsync(
        fixture,
        onProgress: (completed, total) => progress.add((completed, total)),
      );

      expect(
        asyncWords
            .map(
              (word) => [
                word.text,
                word.x,
                word.y,
                word.width,
                word.height,
                word.page,
              ],
            )
            .toList(),
        equals(
          syncWords
              .map(
                (word) => [
                  word.text,
                  word.x,
                  word.y,
                  word.width,
                  word.height,
                  word.page,
                ],
              )
              .toList(),
        ),
      );
      expect(progress, isNotEmpty);
      expect(progress.first.$1, 0);
      expect(progress.last.$1, progress.last.$2);
      expect(progress.last.$2, greaterThan(0));
    },
  );
}
