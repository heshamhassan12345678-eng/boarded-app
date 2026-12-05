// Opens a real PDF with PDFium (the engine the app uses) and draws a page through
// Boarded's own PDF source. Skipped where PDFium cannot be loaded.
import 'dart:ui' as ui;

import 'package:boarded/pdf/pdf_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  test('a real PDF opens, has its page size, and draws', () async {
    try {
      await pdfrxInitialize();
    } catch (e) {
      markTestSkipped('PDFium is not available here ($e)');
      return;
    }
    final doc = await PdfDocument.openFile('test/pdf/data/fractions.pdf');
    final source = pdfSourceOf(doc);
    expect(source.pageSizes, [const ui.Size(420, 595)]);
    final image = await source.renderPage(0, 420);
    expect((image.width, image.height), (420, 595));
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    int dark(int x, int y) => bytes.getUint8((y * 420 + x) * 4);
    // The black box: 40..240 across, 300..400 up from the bottom (195..295 down).
    expect(dark(140, 245), lessThan(30));
    // White paper elsewhere.
    expect(dark(380, 560), greaterThan(225));
    await source.dispose();
  });
}
