import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import '../document/document_source.dart';

bool _pdfiumReady = false;

/// Opens a PDF with PDFium (the pdfrx package).
Future<DocumentSource> openPdfFile(String path) async {
  if (!_pdfiumReady) {
    await pdfrxFlutterInitialize();
    _pdfiumReady = true;
  }
  return _PdfrxSource(await PdfDocument.openFile(path));
}

/// The PDFium source for an already open document (tests open it themselves).
@visibleForTesting
DocumentSource pdfSourceOf(PdfDocument document) => _PdfrxSource(document);

class _PdfrxSource implements DocumentSource {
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
