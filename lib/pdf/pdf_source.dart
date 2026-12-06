import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

/// An open PDF: its page sizes, and pages drawn as pictures on request.
abstract class PdfSource {
  /// Each page's size in points (1/72 inch), in order.
  List<ui.Size> get pageSizes;

  /// Page [index] drawn [pixelWidth] pixels wide, on white; with [part] (in
  /// fractions of the page, 0..1), only that part of the page drawn that big.
  Future<ui.Image> renderPage(int index, int pixelWidth, {ui.Rect? part});

  Future<void> dispose();
}

/// Opens the PDF at a path (tests use their own).
typedef PdfOpener = Future<PdfSource> Function(String path);

bool _pdfiumReady = false;

/// Opens a PDF with PDFium (the pdfrx package).
Future<PdfSource> openPdfFile(String path) async {
  if (!_pdfiumReady) {
    await pdfrxFlutterInitialize();
    _pdfiumReady = true;
  }
  return _PdfrxSource(await PdfDocument.openFile(path));
}

/// The PDFium source for an already open document (tests open it themselves).
@visibleForTesting
PdfSource pdfSourceOf(PdfDocument document) => _PdfrxSource(document);

class _PdfrxSource implements PdfSource {
  _PdfrxSource(this._doc)
    : pageSizes = [for (final p in _doc.pages) ui.Size(p.width, p.height)];

  final PdfDocument _doc;

  @override
  final List<ui.Size> pageSizes;

  @override
  Future<ui.Image> renderPage(
    int index,
    int pixelWidth, {
    ui.Rect? part,
  }) async {
    final page = _doc.pages[index];
    final width = pixelWidth.toDouble();
    final height = (width * page.height / page.width).roundToDouble();
    final rendered = await page.render(
      x: part == null ? 0 : (part.left * width).round(),
      y: part == null ? 0 : (part.top * height).round(),
      width: part == null ? null : (part.width * width).round(),
      height: part == null ? null : (part.height * height).round(),
      fullWidth: width,
      fullHeight: height,
      backgroundColor: 0xFFFFFFFF,
    );
    if (rendered == null) throw StateError('page ${index + 1} did not draw');
    try {
      return await rendered.createImage();
    } finally {
      rendered.dispose();
    }
  }

  @override
  Future<void> dispose() => _doc.dispose();
}
