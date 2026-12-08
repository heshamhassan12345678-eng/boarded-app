import 'dart:ui' as ui;

import 'package:boarded/document/document_source.dart';

/// A PDF for tests: [pages] portrait pages (or pages of the given sizes), each
/// drawn as a grey square on white.
class FakePdf implements DocumentSource {
  FakePdf({int pages = 3})
    : pageSizes = List.filled(pages, const ui.Size(600, 800));

  FakePdf.sized(this.pageSizes);

  @override
  final List<ui.Size> pageSizes;

  /// Whole pages drawn: (page, width).
  final List<(int, int)> renders = [];

  /// Parts of pages drawn: (page, full width, part in page fractions).
  final List<(int, int, ui.Rect)> partRenders = [];
  bool disposed = false;

  @override
  Future<ui.Image> renderPage(
    int index,
    int pixelWidth, {
    ui.Rect? part,
  }) async {
    final size = pageSizes[index];
    final fullHeight = (pixelWidth * size.height / size.width).round();
    var width = pixelWidth, height = fullHeight;
    if (part == null) {
      renders.add((index, pixelWidth));
    } else {
      partRenders.add((index, pixelWidth, part));
      width = (part.width * pixelWidth).round();
      height = (part.height * fullHeight).round();
    }
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, width / 4, height / 4),
      ui.Paint()..color = const ui.Color(0xFF9E9E9E),
    );
    return recorder.endRecording().toImageSync(width, height);
  }

  @override
  Future<void> dispose() async => disposed = true;
}
