import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../drawing/drawing_surface.dart';
import 'pdf_pages.dart';
import 'pdf_session.dart';

/// A document's pages under the notes: white pages with a soft edge, each
/// drawn as sharp as the zoom needs (a placeholder while it is drawn). Which
/// pages lie where is [placed]'s: all of a PDF's pages one under the other,
/// or just the slide in front.
class DocumentPagesBackground extends ChangeNotifier
    implements SurfaceBackground {
  DocumentPagesBackground(this.pages, this.placed, {this.gap = 0}) {
    pages.addListener(notifyListeners);
  }

  final PdfPageImages pages;

  /// The pages near [visible] (page units), each with where it lies.
  final Iterable<(int, Rect)> Function(Rect visible) placed;

  /// How far around what is visible pages are drawn.
  final double gap;

  /// Between and around the pages the eyedropper finds white, as on a page.
  @override
  Color get paper => const Color(0xFFFFFFFF);

  /// Pages arrive and sharpen while the PDF moves: always drawn as they are.
  @override
  bool get pictureWhileMoving => false;

  @override
  void paint(
    Canvas canvas,
    Rect visible,
    double pixelsPerUnit,
    double devicePixelRatio,
  ) {
    final edge = Paint()
      ..color = const Color(0x22000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / pixelsPerUnit.clamp(0.1, 100);
    final white = Paint()..color = const Color(0xFFFFFFFF);
    final smooth = Paint()..filterQuality = FilterQuality.medium;
    pages.beginFrame();
    int? first, last;
    for (final (i, rect) in placed(visible.inflate(gap))) {
      first ??= i;
      last = i;
      canvas.drawRect(rect, white);
      final pixels = rect.width * pixelsPerUnit;
      final image = pages.imageFor(i, pixels);
      if (image != null) {
        canvas.drawImageRect(image, _all(image), rect, smooth);
      }
      if (pixels > pages.maxFullWidth && rect.overlaps(visible)) {
        // Zoomed in past a whole page's sharpness: the part on screen, sharp.
        final seen = rect.intersect(visible);
        final detail = pages.detailFor(
          i,
          pixels,
          Rect.fromLTRB(
            (seen.left - rect.left) / rect.width,
            (seen.top - rect.top) / rect.height,
            (seen.right - rect.left) / rect.width,
            (seen.bottom - rect.top) / rect.height,
          ),
        );
        if (detail != null) {
          final (picture, part) = detail;
          canvas.drawImageRect(
            picture,
            _all(picture),
            Rect.fromLTRB(
              rect.left + part.left * rect.width,
              rect.top + part.top * rect.height,
              rect.left + part.right * rect.width,
              rect.top + part.bottom * rect.height,
            ),
            smooth,
          );
        }
      }
      canvas.drawRect(rect, edge);
    }
    if (first != null) {
      pages
        ..prefetch(first - 1)
        ..prefetch(last! + 1);
    }
  }

  static Rect _all(ui.Image image) =>
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

  @override
  void dispose() {
    pages.removeListener(notifyListeners);
    super.dispose();
  }
}

/// A PDF's pages, one under the other.
class PdfBackground extends DocumentPagesBackground {
  PdfBackground(PdfSession session)
    : super(
        session.pages,
        (visible) => [
          for (final i in session.layout.visible(visible))
            (i, session.layout.pages[i]),
        ],
        gap: session.layout.gap,
      );
}
