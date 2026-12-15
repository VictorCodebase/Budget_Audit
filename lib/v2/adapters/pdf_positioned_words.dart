import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

class PdfPositionedWordAdapter {
  List<PositionedWord> extract(File pdfFile, {String? password}) {
    final document = PdfDocument(
      inputBytes: pdfFile.readAsBytesSync(),
      password: password,
    );
    try {
      final words = <PositionedWord>[];
      for (var pageIndex = 0; pageIndex < document.pages.count; pageIndex++) {
        words.addAll(_extractPage(document, pageIndex));
      }
      return words;
    } finally {
      document.dispose();
    }
  }

  Future<List<PositionedWord>> extractAsync(
    File pdfFile, {
    String? password,
    void Function(int completedPages, int totalPages)? onProgress,
  }) async {
    final document = PdfDocument(
      inputBytes: await pdfFile.readAsBytes(),
      password: password,
    );
    try {
      final pageCount = document.pages.count;
      final words = <PositionedWord>[];
      onProgress?.call(0, pageCount);
      for (var pageIndex = 0; pageIndex < pageCount; pageIndex++) {
        words.addAll(_extractPage(document, pageIndex));
        onProgress?.call(pageIndex + 1, pageCount);
        await Future<void>.delayed(Duration.zero);
      }
      return words;
    } finally {
      document.dispose();
    }
  }

  List<PositionedWord> _extractPage(PdfDocument document, int pageIndex) {
    final lines = PdfTextExtractor(
      document,
    ).extractTextLines(startPageIndex: pageIndex, endPageIndex: pageIndex);
    return [
      for (final line in lines)
        for (final word in line.wordCollection)
          PositionedWord(
            text: word.text,
            x: word.bounds.left,
            y: word.bounds.top,
            width: word.bounds.width,
            height: word.bounds.height,
            page: pageIndex,
          ),
    ];
  }
}
