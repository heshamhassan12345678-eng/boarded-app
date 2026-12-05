import 'dart:ui' as ui;

import 'package:boarded/pdf/pdf_source.dart';

/// A PDF for tests: [pages] portrait pages, each drawn as a grey square.
class FakePdf implements PdfSource {
  FakePdf({int pages = 3})
    : pageSizes = List.filled(pages, const ui.Size(600, 800));

  @override
  final List<ui.Size> pageSizes;

  final List<(int, int)> renders = [];
  bool disposed = false;

  @override
  Future<ui.Image> renderPage(int index, int pixelWidth) async {
    renders.add((index, pixelWidth));
    final recorder = ui.PictureRecorder();
    final height = (pixelWidth * 800 / 600).round();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, pixelWidth / 4, height / 4),
      ui.Paint()..color = const ui.Color(0xFF9E9E9E),
    );
    return recorder.endRecording().toImageSync(pixelWidth, height);
  }

  @override
  Future<void> dispose() async => disposed = true;
}
