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

  test(
    'a part of a real page draws the same as that part of the whole',
    () async {
      try {
        await pdfrxInitialize();
      } catch (e) {
        markTestSkipped('PDFium is not available here ($e)');
        return;
      }
      final doc = await PdfDocument.openFile('test/pdf/data/fractions.pdf');
      final source = pdfSourceOf(doc);
      final whole = await source.renderPage(0, 840);
      // The part around the black box (40..240 across, 195..295 down at 420 wide).
      const part = ui.Rect.fromLTRB(0.0625, 0.25, 0.625, 0.5625);
      final piece = await source.renderPage(0, 840, part: part);
      expect(
        (piece.width, piece.height),
        ((part.width * 840).round(), (part.height * whole.height).round()),
      );
      final a = (await whole.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final b = (await piece.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final x0 = (part.left * 840).round(),
          y0 = (part.top * whole.height).round();
      var differ = 0;
      for (var y = 0; y < piece.height; y += 3) {
        for (var x = 0; x < piece.width; x += 3) {
          final pa = a.getUint8(((y + y0) * whole.width + x + x0) * 4);
          final pb = b.getUint8((y * piece.width + x) * 4);
          if ((pa - pb).abs() > 24) differ++;
        }
      }
      expect(differ, lessThan(20), reason: 'the same picture');
      // And the box is really in it.
      expect(
        b.getUint8(((490 - y0) * piece.width + (280 - x0)) * 4),
        lessThan(40),
      );
      await source.dispose();
    },
  );
}
