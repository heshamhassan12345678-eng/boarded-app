import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../drawing/drawing_surface.dart';
import 'pdf_session.dart';

/// A PDF's pages under the notes: white pages with a soft edge, each drawn as
/// sharp as the zoom needs (a placeholder while it is drawn).
class PdfBackground extends ChangeNotifier implements SurfaceBackground {
  PdfBackground(this.session) {
    session.pages.addListener(notifyListeners);
  }

  final PdfSession session;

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
    final layout = session.layout, pages = session.pages;
    pages.beginFrame();
    int? first, last;
    for (final i in layout.visible(visible.inflate(layout.gap))) {
      first ??= i;
      last = i;
      final rect = layout.pages[i];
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
    session.pages.removeListener(notifyListeners);
    super.dispose();
  }
}
